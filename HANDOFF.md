# HDB Carpark App: handoff brief

A Flutter app for Singapore carparks: HDB carparks from data.gov.sg, plus LTA mall/development and URA carparks from LTA DataMall through a small proxy (`proxy/`). **This phase covers live data only.** Historical analysis will come later from a separate history API service (out of scope here; see "Later" below).

Design canvas (private to Jerome): https://claude.ai/artifact/6XZkqgykXu1uVoEkVw3bj1
The screens are described in full below, so the build doesn't depend on opening it.

---

## Status (updated 2026-12-05)

**Phase 1 is done on Android, and mall and URA carparks have been added (see "Mall and URA carparks" below).** There are 204 tests and `flutter analyze` is clean. The app runs on the Android 15 emulator and, as a release build, on a physical phone (OPPO/OnePlus CPH2765). What remains is iOS, plus the items under "Still open".

### Done on 2026-12-05
- **Mall and URA carparks**: the DataMall proxy is deployed (Lambda, ap-southeast-1, reserved concurrency 2) and the app shows its carparks everywhere HDB ones appear. A trend was tried for them and dropped. Checked on the emulator against the real proxy: search `suntec` → Suntec City 1,469 free, the detail screen with "Mall" badge and no fill bar, Show on map with nearby malls, and Saved. The proxy is polled about every 75 s (`mall-api GET live → 200` in logcat).
- **Build settings** come from the git-ignored `app_defines.json` (`--dart-define-from-file`); see README.md. The Android Studio run configuration passes it.
- **Launcher icon**: generated from `assets/icon/app_icon.svg` (see "Running it").
- **Smoother location**: fixes every 2 m (at most once a second on Android), and the dot and camera glide between them over 1 s (`lib/features/find_map/user_glide.dart`).
- **Security review** (`SECURITY_REVIEW.md`): no Critical or High findings. The Medium (unthrottled public proxy) is mitigated by reserved concurrency.
- **Licence**: MIT (`LICENSE`); README credits the data, map and font sources.

### Checked on the emulator (`hdbcarpark_p8_api35`, Pixel 8, API 35)
- Find: the map shows right away (central Singapore), then moves to the user when location arrives. It has clustered pins, filter chips, and a sheet of the nearest carparks with distances. If there's no location, the sheet says why (off / not allowed / no fix yet). Tiles are **OneMap** (Default; Night in dark mode), with the OneMap logo and attribution in the sheet.
- Detail: live lots, fill bar, motorcycle lots, "Updated hh:mm" (SGT), 30-min trend with **15-minute bars over the past 3 hours** (twelve past 15-minute boundaries plus now), static info, Save / Directions, and Refresh in the app bar.
- Search: `bedok north` (street) and `BE1` (carpark number) both return live results. Street results are sorted by distance (60 m → 460 m when checked).
- Saved: live counts, trend, alert switch, and an edit sheet (nickname, alert level, remove). The notification permission prompt appears when the first alert is turned on.
- Carpark info: on first launch the app fetches the dataset (3 pages, 2,276 rows), saves it to `carparks_cache.json` in app support, and uses it from then on. It refreshes again after 7 days; if a refresh fails, it keeps what it has.
- Dark mode. Polling is one live call (plus its 30-min-ago call) every ~60–75 s in the foreground, and none in the background. The 15-minute bars add up to 12 past-snapshot calls, 2 s apart and newest first, only while a detail screen is open, each fetched once per process. Every request is logged as `carpark-api GET … → status in N ms` (see `adb logcat -s flutter`).
- Low-lots alert: **seen firing.** B42 had 80 free with an alert level of 90; the background check posted "B42 is filling up: 80 free car lots (alert below 90)" on the `low_lots` channel.

### Testing the low-lots alert on a device
Alerts fire on the *crossing* (above the level at the previous check, below it now; a carpark with no previous reading counts as above). Raising the level of a carpark that is already watched therefore never fires. To test, save a carpark that hasn't been watched before, set its level above its current free lots, turn its alert on, then wait for the job's window and force it:
```
adb shell dumpsys jobscheduler | grep "JobStatus.*hdb_carpark"     # job id after the "/", wait for READY
adb shell cmd jobscheduler run -f -n androidx.work.systemjobscheduler sg.hdbcarpark.hdb_carpark <id>
```
Without `-n androidx.work.systemjobscheduler` the job isn't found. Before the window opens, WorkManager refuses the run ("being executed before schedule").

### Still open
1. **iOS has never been built** (no Mac). `ios/Runner/AppDelegate.swift` was checked against workmanager_apple 0.9.11's Swift source and matches its API and the UIScene requirement, but it has never been compiled.
2. **API key:** the header is `x-api-key` (data.gov.sg docs). The docs only show it on v2 URLs, so whether v1 honours a key is untested. The docs also say not to put keys in client code, so a production key belongs behind the history service.
3. **OneMap terms:** tiles need no key, but the terms of use mention registration for developers building apps "using the API". Confirm with SLA (onemap@sla.gov.sg) whether plain tile use in a published app needs it.

4. **Show on map** (detail → Find map centred on that carpark, sheet "Near BE12" listing its neighbours) is covered by widget tests but **not yet checked on a device**: both emulators were stuck when it was built.
5. **Following the user's position**, including the new glide, is untested while actually moving (it's installed on the phone; walk or drive with the map open). Location is now a stream (high accuracy, a fix after every 2 m moved and on Android at most once a second, stopped while the app is hidden). The dot and the following camera glide to each fix over 1 s, and jump to fixes over 300 m away (`lib/features/find_map/user_glide.dart`). The map follows the user until they pan or zoom it by hand; My location or the sheet's ✕ turns following back on. Before this, location was read once, from Android's cached last-known fix, so it never updated.
6. **The frozen-count flag** is untested on a device; the rule was checked against live data (it flags TB23, BM28 and BM30, not BE12 or B27).
7. **Proxy failures are silent in the app**: the status banner only reports data.gov.sg failures (tagged `DEBT:` in `live_widgets.dart`). The proxy also doesn't log DataMall failures to CloudWatch (`DEBT:` in `proxy/mall_carparks.py`; security review F-002).
8. **AWS spend alarm** not set up yet: Budgets → Zero spend budget (security review F-001, `proxy/README.md` step 6).
9. **Notification icon**: low-lots alerts use the launcher icon as the status-bar icon, which Android shows as a white square. It needs a white-on-transparent icon.
10. **App name** is still "HDB Carparks" (`android:label`), which no longer covers malls and URA.
11. **Release signing** uses the debug key (`android/app/build.gradle.kts`; security review F-003). It needs a release keystore before distributing beyond your own phone.
12. **README attribution wording** for data.gov.sg was written from memory; check it against data.gov.sg's licence page before publishing.

All known debt is tagged `DEBT:` in the code (`grep -rn "DEBT:" lib android ios proxy pubspec.yaml`).

### What checking the API found (answers to §7)
- **v1 works** with and without `date_time`, including past times. **The v2 endpoint (`api-open.data.gov.sg/v2/real-time/api/carpark-availability`) returns 404**, so the app uses v1. Responses carry no rate-limit headers.
- **§2's merge rule ("keep the latest `update_datetime`") would lose data.** A carpark number can appear twice, with car lots in one entry and motorcycle/heavy lots in the other (seen: C14M). The app merges per carpark *and lot type*, keeping the latest of each.
- `lots_available` can exceed `total_lots` (seen: A88 motorcycles, 64 of 46), so ratios are capped at 100%. Unknown lot types (`S`) are ignored.
- `update_datetime` has no timezone; it is Singapore time.
- **About 12% of carparks report frozen counts** (checked 2026-12-03: 248 of 2,010). Their numbers stay identical for days while `update_datetime` keeps moving, so the 30-minute stale rule never catches them. Examples: TB23 at 27/50 car lots, BM30 at 16/41, BM28 at 0 for every lot type, all unchanged since at least 26 Nov (all three are around Bukit Merah Central / Depot Road). The app now flags a carpark whose every lot type is identical now, 30 min ago, a day ago and a week ago: "Count unchanged for days, may not be live" on Detail and Saved, "may not be live" in lists, and a dimmed pin. The day/week-ago pair costs 2 calls a day, made on the poll tick after the first live snapshot. The history service can replace this with an exact "unchanged since" time.
- Metadata: 2,276 rows, with the field names as listed in §2. 2,000 of the ~2,010 live carparks join to it; the other ~10 have no location.
- **§6's examples assume `BE` = Bedok, but BE carparks are in Bishan.** `BE1` still matches by prefix (BE10–BE19). The Bedok North carparks are B27, B28, B40 and so on.

### Choices that differ from §4
- JSON is parsed by hand instead of with `freezed`/`json_serializable`: the shapes are tiny and need defensive parsing.
- Barlow fonts are bundled instead of using `google_fonts`: they work offline and keep tests off the network.
- `flutter_map` is held below 8.3 (`flutter_map_marker_cluster` 8.2.2 doesn't compile against 8.3+). `compileSdk` is 37 (`flutter_local_notifications` 23 needs it). Kotlin incremental builds are off (the project and the pub cache are on different drives).
- Refresh never bypasses the one-call-a-minute limit; when there's nothing new it says "Up to date".
- Map tiles come from OneMap (Default / Night) instead of OpenStreetMap: OSM's public tiles are for light use only, and OneMap is free, needs no key and covers exactly Singapore (zoom 11–19).
- The 15-minute bars use fixed 15-minute boundaries (e.g. 23:00, 23:15) rather than now − 15 min steps, so each past snapshot is fetched once and reused from minute to minute.
- The location glide is our own ~60 lines rather than `flutter_map_animations`: only the dot and camera animate, so pins and lists don't rebuild per frame.

### Running it
- `flutter run -d <device> --dart-define-from-file=app_defines.json` (see README.md); `app_defines.json` holds `MALL_AVAILABILITY_URL` and, optionally, `DATA_GOV_SG_API_KEY`.
- Rebuild the bundled carpark metadata: `dart run tool/build_carparks_json.dart` (writes `assets/carparks.json`; the app uses the same fetch code for its weekly refresh).
- Emulator GPS: `adb emu geo fix` doesn't always reach a freshly booted image. Use Extended controls → Location → Set location if the map stays on central Singapore.
- Release build onto a phone: `flutter build apk --release --dart-define-from-file=app_defines.json`, then `adb -s <device> install -r build/app/outputs/flutter-apk/app-release.apk`. OPPO/OnePlus phones ask on screen before a USB install; the command waits until you accept.
- Launcher icon: edit `assets/icon/app_icon.svg`, then:
  - Regenerate `app_icon_ios.svg` (full-bleed square, because iOS rejects transparency) and `app_icon_foreground.svg` (no tile, viewBox `-27 -27 174 174` to fit Android's adaptive safe zone).
  - Render all three to 1024 px PNGs (resvg was used), then run `dart run flutter_launcher_icons`.
  - Afterwards, revert `ios/Runner.xcodeproj/project.pbxproj`: the tool wrongly sets `ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS = AppIcon`.
  - The OPPO/OnePlus launcher kept showing the old icon after an update. Restarting the phone or reinstalling the app clears its cache.

---

## 1. Scope for this phase

Build:
1. **Find (map).** Carpark pins on a map, coloured by free car lots. Shows a filter chip row and a bottom sheet listing the nearest carparks.
2. **Search.** One search box that matches **carpark number** (prefix match, e.g. `BE1` → BE12, BE14) and **street name / address** (substring match). A segmented control switches between All / Street / Carpark no. Each result shows live free lots and distance. Keep recent searches.
3. **Carpark detail (live).** Shows free/total car lots, a fill bar, motorcycle lots, and "updated hh:mm". Has a **Last 30 minutes** trend card (change in free lots, plus a "Filling fast" / "Steady" / "Emptying" tag). Suggests a nearby alternative when the carpark is filling, and shows static info (free parking, night parking, gantry height, type, short-term parking). Buttons: Save, Directions (hand off to the Google/Apple Maps URL scheme), Refresh.
4. **Saved.** The user's saved carparks with optional nicknames, live counts, the 30-min trend, and a **low-lots alert** toggle (threshold default 20).

Bottom navigation: **Find · Saved**. Do not add a Study/History tab yet.

Do not build history screens, "usual for this time" comparisons, or anything that needs more than ~30 minutes of past data.

## 2. Data sources

### Live availability
```
GET https://api.data.gov.sg/v1/transport/carpark-availability
GET https://api.data.gov.sg/v1/transport/carpark-availability?date_time=YYYY-MM-DDTHH:mm:ss   # SGT, snapshot nearest that time
```
- **One response contains every HDB carpark** (~2,000). Never call this per carpark or per screen.
- Expected shape (check it against a real response):
```json
{ "items": [ { "timestamp": "…",
  "carpark_data": [ { "carpark_number": "HE12", "update_datetime": "…",
    "carpark_info": [ { "total_lots": "105", "lot_type": "C", "lots_available": "30" } ] } ] } ] }
```
- `total_lots` / `lots_available` are **strings**. Parse them defensively.
- `lot_type`: `C` car, `Y` motorcycle, `H` heavy vehicle. Some carparks have several entries per type or duplicate carpark numbers. Merge by carpark number and keep the latest `update_datetime`.
- Treat a carpark as **stale** if `update_datetime` is more than about 30 min old, and show that in the UI.

### Carpark metadata (static)
HDB Carpark Information dataset, `d_23f946fa557947f93a8043bbef41dd09`:
```
GET https://data.gov.sg/api/action/datastore_search?resource_id=d_23f946fa557947f93a8043bbef41dd09&limit=…
```
Expected fields (verify): `car_park_no, address, x_coord, y_coord, car_park_type, type_of_parking_system, short_term_parking, free_parking, night_parking, car_park_decks, gantry_height, car_park_basement`. Join it to live data on `car_park_no` = `carpark_number`.

- Coordinates are **SVY21** and must be converted to WGS84. Do this **in a build-time script** (Dart or Python) that writes `assets/carparks.json` with lat/lng. Bundle that file with the app, and refresh it weekly at runtime if possible. SVY21 parameters: WGS84 ellipsoid, origin 1°22′N 103°50′E, false northing 38744.572, false easting 28001.642, scale factor 1.0.

### Rate limits / keys
- data.gov.sg enforces rate limits per 10-second window. Real-time APIs allow 6 calls keyless, 12 with a dev key and 30 with a prod key. Going over returns a 429.
- API keys come from signing in at data.gov.sg. **Verify the header name** (believed to be `x-api-key`) and whether the v1 endpoint is rate-limited at all. Make the key optional config and never hardcode it.
- Handle 429 with backoff and keep showing the last good snapshot.

## 3. Fetch strategy (important)

- One `LiveSnapshotRepository` fetches the full snapshot **at most once a minute** while the app is in the foreground. All screens read from it.
- **30-min trend:** make one extra call with `date_time = now − 30 min`, cached until the next minute tick. Optional 5-minute bars on the detail screen need up to 7 calls. Fetch them lazily, only when the detail screen is open, and cache them in memory keyed by timestamp.
- Trend tag: Δ ≤ −10% of total lots → "Filling fast"; |Δ| small → "Steady"; Δ ≥ +10% → "Emptying". Tune later.
- Pin/number colour: free/total ≥ 15% → blue `#0B4EA2`; < 15% → orange-red `#C2410C`; 0 → grey `#5B6573` labelled "Full". Use car lots unless a filter says otherwise.

## 4. Suggested stack

- Flutter stable, Dart 3, null-safe. State management: **Riverpod**.
- HTTP: `dio` (or `http`), with JSON models via `freezed` + `json_serializable`.
- Map: **`flutter_map`** with OpenStreetMap tiles (no API key), plus `flutter_map_marker_cluster` for ~2,000 pins. OneMap tiles are an option for a Singapore look; check its terms.
- Location: `geolocator`. Distance: haversine on the bundled lat/lng.
- Persistence (saved carparks, recent searches, alert settings): `shared_preferences` or `drift`.
- Alerts: `flutter_local_notifications` plus `workmanager` for periodic background checks. iOS background fetch is best-effort only, so state that limit in the UI. True push alerts can come from the history service later.

Suggested structure:
```
lib/
  data/        api client, models, carpark metadata loader, live snapshot repo
  domain/      Carpark (metadata + live), trend calc, search matcher
  features/    find_map/, search/, carpark_detail/, saved/
  core/        theme, colours, formatting, config (API key, base URLs)
tool/          build_carparks_json.(dart|py)  → assets/carparks.json
```

## 5. Look and feel

- Based on HDB's blue parking signage. Primary `#0B4EA2`, ink `#0F1B2D`, muted `#5B6573`, surface `#F5F7F9`, filling accent `#C2410C`, light fills `#E3EEFB` / `#FDE8DC`.
- Fonts: **Barlow** (body) and **Barlow Semi Condensed** 700 (numbers, headings, carpark codes) via `google_fonts`.
- Big condensed numerals for free lots. Carpark codes sit in blue rounded squares. Touch targets are at least 44 px. Respect system dark mode.

## 6. Acceptance checks

- App opens on the map centred on the user's location (falls back to Singapore centre if location is denied). Pins appear within ~2 s of the first snapshot.
- Searching `bedok north` and `BE1` both return correct carparks, with live lots.
- Detail shows lots, updated time, trend, and stale state when applicable.
- Saving and unsaving persists across restarts; the alert toggle persists.
- No more than 1 live call per minute in steady state (check with a logging interceptor). A 429 is handled without crashing or blanking data.
- Unit tests cover SVY21 conversion (a known point), snapshot parsing (string numbers, duplicates, missing types), trend calc, and the search matcher.

## 7. Check before building on assumptions

1. Run the live endpoint with and without `date_time` to confirm the response shape and that past timestamps still work.
2. Confirm the API-key header name and whether v1 is rate-limited. Also check whether a v2 real-time carpark endpoint (`api-open.data.gov.sg/v2/real-time/api/carpark-availability`) is now the recommended one.
3. Confirm the metadata dataset's field names and total row count.

## Mall and URA carparks (LTA DataMall), decided 2026-12-04

- **What:** add DataMall's LTA carparks (about 40 malls and developments: Orchard, Marina, HarbourFront, Jurong Lake District and others) and URA carparks (about 92) to the app. HDB data stays on data.gov.sg: a 20-minute comparison on 2026-12-04 found DataMall's HDB rows show the same frozen counts and add nothing.
- **No totals:** DataMall gives free lots only. Mall/URA pins are blue at 30 or more free, orange-red at 1–29, grey "Full" at 0. Detail shows the count with no fill bar or %, and search matches mall names.
- **Proxy, not a service:** the DataMall `AccountKey` can't ship in the app, so `proxy/` holds a stdlib-only Python AWS Lambda behind a Function URL (ap-southeast-1), within the free tier. It filters to LTA and URA and caches for 60 s (DataMall updates once a minute). If DataMall fails, it serves the last good copy. See `proxy/README.md` for the response format and deployment.
- **No history:** the history service is shelved for cost. DataMall has no past data, so mall history is lost. HDB history can still be backfilled from data.gov.sg later.
- **No trend (decided 2026-12-05):** mall and URA carparks show live free lots only, with no trend card, trend line or 15-minute bars. A trend from readings the app takes while open was built, tried on a device, and dropped as not useful for now. If one is wanted later, the proxy could save snapshots on a schedule (EventBridge → DynamoDB, free tier) and answer past times like data.gov.sg. `Trend.between` would then also need a rule for counts without a total (it returns null for them now).
- **Built (2026-12-05):** mall and URA carparks appear on the map, in search (name and area), in detail, in Saved, and as "Nearby with space" suggestions. Low-lots alerts check them through the proxy; if the proxy fails, HDB alerts still run, and the last reading is kept so nothing re-alerts. Ids are `LTA-<id>` / `URA-<id>` (HDB numbers are letters and digits only, so they can't clash). Badges say "Mall" or "URA". The free and night parking filters hide them, since DataMall doesn't say. The app reads the proxy URL from `MALL_AVAILABILITY_URL` (`app_defines.json`, see README.md); without it, the app is HDB-only. The status banner only reports data.gov.sg failures: when the proxy is down, mall pins keep the last answer and dim once it is 30 min old.

## Later (not this phase)

A separate history API service (Jerome is building it) will backfill snapshots and collect them by cron. It will expose per-carpark weekday × hour profiles. When it exists, add back:
- the History study screen (weekday × hour grid with "how full", worst/easiest times, times it hit zero), and
- "usual for this time" comparisons on the detail and Saved screens.

Keep the data layer ready for this: put a `HistoryRepository` interface behind a feature flag, with no implementation yet.
