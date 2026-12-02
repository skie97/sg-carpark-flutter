# HDB Carpark App: handoff brief

A Flutter app for Singapore HDB carparks. **This phase covers live data only.** Historical analysis will come later from a separate history API service (out of scope here; see "Later" below).

Design canvas (private to Jerome): https://claude.ai/artifact/6XZkqgykXu1uVoEkVw3bj1
The screens are described in full below, so the build doesn't depend on opening it.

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

## Later (not this phase)

A separate history API service (Jerome is building it) will backfill snapshots and collect them by cron. It will expose per-carpark weekday × hour profiles. When it exists, add back:
- the History study screen (weekday × hour grid with "how full", worst/easiest times, times it hit zero), and
- "usual for this time" comparisons on the detail and Saved screens.

Keep the data layer ready for this: put a `HistoryRepository` interface behind a feature flag, with no implementation yet.
