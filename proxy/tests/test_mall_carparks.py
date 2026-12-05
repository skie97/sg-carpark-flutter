"""Tests for the DataMall mall-carpark proxy. No network: HTTP and the clock are faked.

Run from proxy/:  python -m unittest discover -s tests
"""
import io
import json
import sys
import unittest
import urllib.error
from datetime import datetime, timedelta, timezone
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import mall_carparks  # noqa: E402
from mall_carparks import (  # noqa: E402
    PAGE_SIZE,
    DataMallUnavailable,
    SnapshotCache,
    fetch_page,
    mall_snapshot,
    read_all_rows,
)

SGT = timezone(timedelta(hours=8))
NOON = datetime(2026, 12, 4, 12, 0, tzinfo=SGT)


def row(carpark_id, agency, lots=10, lot_type="C", development="Somewhere", area="", location="1.3 103.8"):
    return {
        "CarParkID": carpark_id,
        "Area": area,
        "Development": development,
        "Location": location,
        "AvailableLots": lots,
        "LotType": lot_type,
        "Agency": agency,
    }


class ReadAllRowsTest(unittest.TestCase):
    def test_should_request_next_page_until_a_short_page_arrives(self):
        pages = {0: [row("1", "LTA")] * PAGE_SIZE, PAGE_SIZE: [row("2", "LTA")] * 3}
        requested = []

        def fetch(skip):
            requested.append(skip)
            return pages[skip]

        rows = read_all_rows(fetch)

        self.assertEqual(requested, [0, PAGE_SIZE])
        self.assertEqual(len(rows), PAGE_SIZE + 3)

    def test_should_stop_after_an_empty_page_when_total_is_a_multiple_of_page_size(self):
        pages = {0: [row("1", "LTA")] * PAGE_SIZE, PAGE_SIZE: []}

        self.assertEqual(len(read_all_rows(lambda skip: pages[skip])), PAGE_SIZE)

    def test_should_give_up_when_pages_never_end(self):
        with self.assertRaises(DataMallUnavailable):
            read_all_rows(lambda skip: [row("1", "LTA")] * PAGE_SIZE)


class MallSnapshotTest(unittest.TestCase):
    def test_should_keep_only_lta_and_ura_carparks(self):
        rows = [row("1", "LTA"), row("A0007", "URA"), row("B7", "HDB")]

        ids = [carpark["id"] for carpark in mall_snapshot(rows, NOON)["carparks"]]

        self.assertEqual(sorted(ids), ["1", "A0007"])

    def test_should_merge_lot_types_of_one_carpark_into_a_single_entry(self):
        rows = [row("T0129", "URA", lots=94, lot_type="C"), row("T0129", "URA", lots=6, lot_type="H")]

        [carpark] = mall_snapshot(rows, NOON)["carparks"]

        self.assertEqual(carpark["lots"], {"C": 94, "H": 6})

    def test_should_describe_a_carpark_by_name_area_and_position(self):
        rows = [row("65", "LTA", lots=68, development="Bedok Mall", area="", location="1.32483 103.92975")]

        [carpark] = mall_snapshot(rows, NOON)["carparks"]

        self.assertEqual(
            carpark,
            {
                "id": "65",
                "agency": "LTA",
                "name": "Bedok Mall",
                "area": "",
                "lat": 1.32483,
                "lng": 103.92975,
                "lots": {"C": 68},
            },
        )

    def test_should_leave_position_empty_when_location_is_blank_or_malformed(self):
        rows = [row("1", "LTA", location=""), row("2", "LTA", location="not a place")]

        positions = [(c["lat"], c["lng"]) for c in mall_snapshot(rows, NOON)["carparks"]]

        self.assertEqual(positions, [(None, None), (None, None)])

    def test_should_skip_a_lot_count_that_is_not_a_whole_number(self):
        rows = [row("1", "LTA", lots="lots", lot_type="C"), row("1", "LTA", lots=4, lot_type="Y")]

        [carpark] = mall_snapshot(rows, NOON)["carparks"]

        self.assertEqual(carpark["lots"], {"Y": 4})

    def test_should_pass_unknown_lot_types_through_for_the_app_to_ignore(self):
        [carpark] = mall_snapshot([row("1", "LTA", lot_type="S")], NOON)["carparks"]

        self.assertEqual(carpark["lots"], {"S": 10})

    def test_should_list_carparks_in_a_stable_order(self):
        rows = [row("A0007", "URA"), row("10", "LTA"), row("2", "LTA")]

        ids = [(c["agency"], c["id"]) for c in mall_snapshot(rows, NOON)["carparks"]]

        self.assertEqual(ids, [("LTA", "10"), ("LTA", "2"), ("URA", "A0007")])

    def test_should_stamp_the_snapshot_with_its_fetch_time(self):
        self.assertEqual(mall_snapshot([], NOON)["fetched_at"], "2026-12-04T12:00:00+08:00")


class FakeClock:
    def __init__(self, start):
        self.time = start

    def __call__(self):
        return self.time

    def advance(self, seconds):
        self.time += timedelta(seconds=seconds)


class SnapshotCacheTest(unittest.TestCase):
    def setUp(self):
        self.clock = FakeClock(NOON)
        self.loads = 0
        self.failing = False

    def load(self):
        self.loads += 1
        if self.failing:
            raise DataMallUnavailable("down")
        return {"load": self.loads}

    def test_should_reuse_a_snapshot_younger_than_a_minute(self):
        cache = SnapshotCache(self.load, self.clock)
        cache.current()
        self.clock.advance(59)

        self.assertEqual(cache.current(), {"load": 1})

    def test_should_reload_once_the_snapshot_is_a_minute_old(self):
        cache = SnapshotCache(self.load, self.clock)
        cache.current()
        self.clock.advance(60)

        self.assertEqual(cache.current(), {"load": 2})

    def test_should_serve_the_last_good_snapshot_when_reloading_fails(self):
        cache = SnapshotCache(self.load, self.clock)
        cache.current()
        self.clock.advance(120)
        self.failing = True

        self.assertEqual(cache.current(), {"load": 1})

    def test_should_wait_a_minute_before_retrying_after_a_failed_reload(self):
        cache = SnapshotCache(self.load, self.clock)
        cache.current()
        self.clock.advance(60)
        self.failing = True
        cache.current()
        self.clock.advance(30)

        cache.current()

        self.assertEqual(self.loads, 2)

    def test_should_raise_when_there_is_nothing_to_fall_back_on(self):
        self.failing = True

        with self.assertRaises(DataMallUnavailable):
            SnapshotCache(self.load, self.clock).current()


class FetchPageTest(unittest.TestCase):
    def test_should_send_the_account_key_and_page_offset(self):
        body = io.BytesIO(json.dumps({"value": [row("1", "LTA")]}).encode())
        with mock.patch.dict("os.environ", {"LTA_DATAMALL_ACCOUNT_KEY": "secret"}), \
                mock.patch("urllib.request.urlopen", return_value=body) as urlopen:
            rows = fetch_page(500)

        request = urlopen.call_args.args[0]
        self.assertEqual(request.get_header("Accountkey"), "secret")
        self.assertTrue(request.full_url.endswith("CarParkAvailabilityv2?$skip=500"))
        self.assertEqual(rows, [row("1", "LTA")])

    def test_should_report_datamall_unavailable_on_a_network_error(self):
        with mock.patch.dict("os.environ", {"LTA_DATAMALL_ACCOUNT_KEY": "secret"}), \
                mock.patch("urllib.request.urlopen", side_effect=urllib.error.URLError("no route")):
            with self.assertRaises(DataMallUnavailable):
                fetch_page(0)

    def test_should_report_datamall_unavailable_on_an_unexpected_body(self):
        with mock.patch.dict("os.environ", {"LTA_DATAMALL_ACCOUNT_KEY": "secret"}), \
                mock.patch("urllib.request.urlopen", return_value=io.BytesIO(b"<html>")):
            with self.assertRaises(DataMallUnavailable):
                fetch_page(0)


class LambdaHandlerTest(unittest.TestCase):
    def test_should_return_the_cached_snapshot_as_cacheable_json(self):
        cache = SnapshotCache(lambda: {"fetched_at": "t", "carparks": []}, FakeClock(NOON))
        with mock.patch.object(mall_carparks, "CACHE", cache):
            response = mall_carparks.lambda_handler({}, None)

        self.assertEqual(response["statusCode"], 200)
        self.assertEqual(response["headers"]["Content-Type"], "application/json")
        self.assertEqual(response["headers"]["Cache-Control"], "public, max-age=60")
        self.assertEqual(json.loads(response["body"]), {"fetched_at": "t", "carparks": []})

    def test_should_answer_502_when_datamall_is_down_and_nothing_is_cached(self):
        def load():
            raise DataMallUnavailable("down")

        with mock.patch.object(mall_carparks, "CACHE", SnapshotCache(load, FakeClock(NOON))):
            response = mall_carparks.lambda_handler({}, None)

        self.assertEqual(response["statusCode"], 502)
        self.assertEqual(json.loads(response["body"]), {"error": "DataMall unavailable"})


if __name__ == "__main__":
    unittest.main()
