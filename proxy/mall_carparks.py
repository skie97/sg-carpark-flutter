"""Live LTA mall and URA carpark availability, served from LTA DataMall.

An AWS Lambda behind a Function URL. It exists so the DataMall AccountKey
stays on the server: the app calls this instead of DataMall.

Response (200):
    {"fetched_at": "2026-12-04T20:07:56+08:00",
     "carparks": [{"id": "65", "agency": "LTA", "name": "Bedok Mall", "area": "",
                   "lat": 1.32483, "lng": 103.92975, "lots": {"C": 68}}]}

- Only LTA (malls and developments) and URA carparks. HDB comes to the app
  from data.gov.sg, which also has total lots; DataMall has free lots only.
- `lots` maps a lot type (C car, Y motorcycle, H heavy; others may appear)
  to free lots. `lat`/`lng` are null when DataMall has no usable location.
- `fetched_at` is when the proxy read DataMall. DataMall gives no
  per-carpark update time.
- If DataMall fails, the last good snapshot is served (its `fetched_at`
  shows its age). With nothing to fall back on, the answer is 502.

Configuration: LTA_DATAMALL_ACCOUNT_KEY (environment variable).
"""
import json
import os
import urllib.error
import urllib.request
from datetime import datetime, timedelta, timezone
from typing import Callable

DATAMALL_URL = "https://datamall2.mytransport.sg/ltaodataservice/CarParkAvailabilityv2"

# DataMall returns at most this many rows per call; ask for more with $skip.
PAGE_SIZE = 500

# A full snapshot is about 6 pages. Far more means DataMall is misbehaving,
# and stopping beats looping until the Lambda times out.
MAX_PAGES = 20

# DataMall refreshes once a minute, so reading it more often gains nothing.
CACHE_LIFETIME = timedelta(seconds=60)

SERVED_AGENCIES = {"LTA", "URA"}

SGT = timezone(timedelta(hours=8))


class DataMallUnavailable(Exception):
    """DataMall could not be read: network error, bad status, or a body we can't parse."""


def fetch_page(skip: int) -> list[dict]:
    """One page of DataMall rows, starting at row `skip`."""
    request = urllib.request.Request(
        f"{DATAMALL_URL}?$skip={skip}",
        headers={"AccountKey": os.environ["LTA_DATAMALL_ACCOUNT_KEY"], "accept": "application/json"},
    )
    try:
        with urllib.request.urlopen(request, timeout=10) as response:
            return json.load(response)["value"]
    except (urllib.error.URLError, TimeoutError, ValueError, KeyError, TypeError) as error:
        raise DataMallUnavailable(f"page at {skip}: {error}") from error


def read_all_rows(fetch: Callable[[int], list[dict]]) -> list[dict]:
    """Every DataMall row, paging until a page comes back short."""
    rows: list[dict] = []
    for page in range(MAX_PAGES):
        batch = fetch(page * PAGE_SIZE)
        rows += batch
        if len(batch) < PAGE_SIZE:
            return rows
    raise DataMallUnavailable(f"more than {MAX_PAGES} pages")


def mall_snapshot(rows: list[dict], fetched_at: datetime) -> dict:
    """The response body: LTA and URA carparks with their lot types merged into one entry each."""
    carparks: dict[tuple[str, str], dict] = {}
    for row in rows:
        agency, carpark_id = row.get("Agency"), row.get("CarParkID")
        if agency not in SERVED_AGENCIES or not carpark_id:
            continue
        carpark = carparks.get((agency, carpark_id))
        if carpark is None:
            lat, lng = _position(row.get("Location"))
            carpark = carparks[(agency, carpark_id)] = {
                "id": carpark_id,
                "agency": agency,
                "name": row.get("Development") or "",
                "area": row.get("Area") or "",
                "lat": lat,
                "lng": lng,
                "lots": {},
            }
        lots = row.get("AvailableLots")
        # bool is an int subclass; a true/false count would be a feed bug.
        if isinstance(lots, int) and not isinstance(lots, bool) and row.get("LotType"):
            carpark["lots"][row["LotType"]] = lots
    return {
        "fetched_at": fetched_at.isoformat(),
        "carparks": [carparks[key] for key in sorted(carparks)],
    }


def _position(location: str | None) -> tuple[float | None, float | None]:
    """DataMall's "lat lng" string as numbers, or (None, None) if blank or malformed."""
    try:
        lat, lng = (float(part) for part in (location or "").split())
        return lat, lng
    except ValueError:
        return None, None


class SnapshotCache:
    """Holds the latest snapshot for CACHE_LIFETIME, and falls back to it when reloading fails.

    Lives at module level, so it lasts as long as a warm Lambda instance.
    Each instance keeps its own copy; at hobby scale that's a handful of
    DataMall reads a minute at most.
    """

    def __init__(self, load: Callable[[], dict], now: Callable[[], datetime]):
        self._load = load
        self._now = now
        self._snapshot: dict | None = None
        self._loaded_at: datetime | None = None

    def current(self) -> dict:
        """The snapshot to serve. Raises DataMallUnavailable only when there is nothing to fall back on."""
        now = self._now()
        if self._snapshot is not None and now - self._loaded_at < CACHE_LIFETIME:
            return self._snapshot
        try:
            self._snapshot = self._load()
        except DataMallUnavailable:
            if self._snapshot is None:
                raise
            # Fall through: the failed attempt counts as a load, so an outage
            # costs one slow retry a minute rather than one on every request.
            # DEBT: a long outage is only visible through the stale fetched_at; nothing is logged.
        self._loaded_at = now
        return self._snapshot


def _now() -> datetime:
    return datetime.now(SGT).replace(microsecond=0)


CACHE = SnapshotCache(lambda: mall_snapshot(read_all_rows(fetch_page), _now()), _now)


def lambda_handler(event, context):
    """Function URL entry point. Every path and method gets the same snapshot."""
    try:
        return _json_response(200, CACHE.current(), cache_control="public, max-age=60")
    except DataMallUnavailable:
        return _json_response(502, {"error": "DataMall unavailable"}, cache_control="no-store")


def _json_response(status: int, body: dict, cache_control: str) -> dict:
    return {
        "statusCode": status,
        "headers": {"Content-Type": "application/json", "Cache-Control": cache_control},
        "body": json.dumps(body, separators=(",", ":")),
    }
