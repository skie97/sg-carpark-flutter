# HDB Carpark

A Flutter app (Android first) that shows live free parking lots at Singapore carparks: HDB carparks, plus malls, developments and URA carparks.

- **Find:** a map of carpark pins coloured by free car lots, with filter chips and a sheet listing the nearest carparks. It follows your location.
- **Search:** by carpark number (`BE1` → BE12, BE14…), by street and address (`bedok north`), or by mall or area (`suntec`, `orchard`). Each result shows live lots and distance.
- **Carpark detail:** free and total lots, motorcycle lots, the update time, and a trend over the past 3 hours in 15-minute bars, tagged "Filling fast", "Steady" or "Emptying". It also shows static info (free and night parking, gantry height, type) and has Directions.
- **Saved:** your carparks with nicknames, live counts, trends and a low-lots alert that a background check posts as a notification.

Counts that have stayed frozen for days (about 12% of HDB carparks) are flagged "may not be live".

## Data sources

| Carparks | Source | Key needed | How the app gets it |
|---|---|---|---|
| HDB (~2,000) | [data.gov.sg](https://data.gov.sg) carpark availability + HDB Carpark Information | No (optional) | Calls data.gov.sg directly |
| Malls and developments (LTA, ~40) and URA (~92) | [LTA DataMall](https://datamall.lta.gov.sg) `CarParkAvailabilityv2` | **Yes, an `AccountKey`** | Through the proxy below |

Map tiles come from [OneMap](https://www.onemap.gov.sg) and need no key.

DataMall gives free lots only, with no totals and no past data. So mall and URA carparks have no fill bar or %, and no trend. Their pins are blue at 30 or more free lots, orange-red at 1–29, and grey "Full" at 0. Without `MALL_AVAILABILITY_URL` the app shows HDB carparks only.

## Why there is a proxy (AWS Lambda, free tier)

LTA DataMall needs an `AccountKey` on every request. A key compiled into the app can be extracted from the APK and abused, so the app never holds it. Instead, a small proxy holds the key and the app calls the proxy:

```
app ──▶ Lambda Function URL (proxy/) ──AccountKey──▶ LTA DataMall
```

The proxy is in [`proxy/`](proxy/). It's a single Python file that uses only the standard library, so it has no dependencies. It runs as an AWS Lambda in `ap-southeast-1` (Singapore) behind a public Function URL. It:

- reads all of DataMall's carparks and keeps only the LTA and URA ones (HDB comes from data.gov.sg instead),
- caches the result for 60 s, the interval at which DataMall updates, so each warm instance calls DataMall at most once a minute however many requests the app sends,
- serves the last good copy if DataMall is down.

**Cost:** it fits in AWS Lambda's free tier (1M requests and 400,000 GB-seconds a month, with no expiry). One phone polling once a minute for an hour a day makes about 1,500 requests a month.

**To deploy your own:**

1. Get a DataMall `AccountKey`: see "Get a DataMall AccountKey" in [`proxy/README.md`](proxy/README.md).
2. Follow [`proxy/README.md`](proxy/README.md). In short:
   - Create a Python 3.13 Lambda from `mall_carparks.py`.
   - Set the handler to `mall_carparks.lambda_handler` (in the console: Code → Runtime settings).
   - Set the timeout to 30 s.
   - Add the `LTA_DATAMALL_ACCOUNT_KEY` environment variable.
   - Create a Function URL with auth type NONE.
   - Reserve concurrency of 2, so a flood of requests can't run up costs or overuse your DataMall key.
3. Open the Function URL in a browser. It should return JSON with about 130 carparks.
4. Put the URL in `app_defines.json` (next section).

For local testing, keep the key in `.env` (copy [`.env.example`](.env.example)). It's git-ignored, and the app never reads it.

## Setup: `app_defines.json`

The app needs a file named `app_defines.json` in the project root. It holds build-time values that are passed to the app with `--dart-define-from-file`. The file is git-ignored, so each machine needs its own copy. Copy [`app_defines.example.json`](app_defines.example.json) to `app_defines.json` and fill in the values:

```json
{
  "MALL_AVAILABILITY_URL": "https://<function-url-id>.lambda-url.ap-southeast-1.on.aws/"
}
```

- `MALL_AVAILABILITY_URL` is your proxy's Function URL.
- Optionally, add `DATA_GOV_SG_API_KEY` if you have a data.gov.sg key. Without one, the app calls data.gov.sg without a key.

Android Studio's `main.dart` run configuration already passes the file. Its settings are kept in `.idea/`, which is git-ignored, so on a new machine add `--dart-define-from-file=app_defines.json` under Run → Edit Configurations → Additional run args.

Only put values in this file that are safe to ship: everything in it is compiled into the app and can be extracted from the APK. Never use `.env` for this, because it holds the DataMall `AccountKey`, and that key must stay on the proxy.

## Run, build and test

```sh
flutter run --dart-define-from-file=app_defines.json
flutter build apk --dart-define-from-file=app_defines.json

flutter analyze
flutter test

cd proxy && python -m unittest discover -s tests   # proxy tests
```

To rebuild the bundled HDB carpark metadata (`assets/carparks.json`), run `dart run tool/build_carparks_json.dart`.

The app has been built and checked only on Android. iOS has never been built.

## License and attribution

The code is under the [MIT License](LICENSE).

These parts are under their own terms, not the MIT License:

- **Fonts:** Barlow and Barlow Semi Condensed in `assets/fonts/` are under the SIL Open Font License ([`assets/fonts/OFL.txt`](assets/fonts/OFL.txt)).
- **HDB carpark data:** contains information from Carpark Availability and HDB Carpark Information, accessed from [data.gov.sg](https://data.gov.sg), which is made available under the terms of the [Singapore Open Data Licence version 1.0](https://data.gov.sg/open-data-licence).
- **Mall and URA carpark data:** from [LTA DataMall](https://datamall.lta.gov.sg), under the Singapore Open Data Licence and DataMall's Terms of Service for API and SDK.
- **Map tiles:** © [OneMap](https://www.onemap.gov.sg), Singapore Land Authority, under OneMap's terms of use. The app shows the OneMap logo and attribution on the map.

## More detail

[`HANDOFF.md`](HANDOFF.md) has the full design brief, the current status, what testing the APIs found, and open questions.
