# Security Review — sg-carpark-flutter (HDB Carparks)
Date: 2026-12-05
Scope: the whole repository at `b452404` — the Flutter app (`lib/`, `android/`, `ios/`, `pubspec.*`), the AWS Lambda proxy (`proxy/`), the build tool (`tool/`) and the full git history (21 commits). Local git-ignored files (`.env`, `app_defines.json`) were checked for being ignored, not reviewed for content.
Phases run: 1 Recon, 2 Dependency & secrets scan, 4 Manual OWASP review. Phase 3 (SAST) not run: no SAST tool installed. Phase 5 (DAST) not run: no target authorised.

## Disclaimer
This review is advisory. It is not a pentest, not a compliance attestation,
and not a substitute for human security engineering review. Findings are
based on automated tools and pattern-based code review and may include
false positives and miss real issues.

## Executive summary
The posture is good for what this is: a personal app that reads public, read-only open data, with no accounts, no server-side user data and no secrets in the app or the git history. The one secret, the LTA DataMall `AccountKey`, is correctly kept server-side in the Lambda proxy. No known-vulnerable dependencies were found. There are 0 Critical, 0 High, 1 Medium, 2 Low and 3 Info findings. The main risk is cost and abuse of the public, unauthenticated proxy URL, which is compiled into the APK and has no throttle (F-001). The other two risks are unlogged proxy failures (F-002) and release builds signed with the debug key (F-003).

## Findings
| # | Severity | CWE | Location | Summary |
|---|---|---|---|---|
| F-001 | Medium, mitigated 2026-12-05 | CWE-770 | `proxy/` deployment (Function URL, auth NONE) | Public proxy had no throttle: reserved concurrency now 2; spend alarm still recommended |
| F-002 | Low | CWE-778 | `proxy/mall_carparks.py:136-138` | DataMall failures are not logged |
| F-003 | Low | CWE-1188 | `android/app/build.gradle.kts:40` | Release builds are signed with the debug key |
| F-004 | Info | CWE-359 | `android/app/src/main/AndroidManifest.xml:6` | App data (saved carparks, nicknames) is included in device backups |
| F-005 | Info | CWE-532 | `lib/data/json_requests.dart:60` | Request log lines are written to logcat in release builds |
| F-006 | Info | CWE-359 | `lib/features/find_map/find_map_screen.dart`, `carpark_detail_screen.dart:606-615` | Viewed map area goes to OneMap, carpark coordinates to Google/Apple Maps |

## Detailed findings

### F-001 — Public proxy has no throttle, quota or spend alarm
- Severity: Medium
- Status: **Mitigated 2026-12-05.** Reserved concurrency is set to 2 on the deployed function, and `proxy/README.md` now makes it a required deployment step. Still open: the AWS Budgets alert (remediation 2), and optionally CloudFront (remediation 3).
- CWE: CWE-770 (Allocation of Resources Without Limits or Throttling)
- Location: the Lambda Function URL (auth type `NONE`, see `proxy/README.md` steps 3–5); the URL is compiled into the APK via `MALL_AVAILABILITY_URL` (`lib/core/config.dart`).
- Description: Anyone can call the proxy. Its URL is not secret, because it can be read from any installed APK. The 60 s cache is per warm instance, and reserved concurrency is optional and not set. A flood of requests therefore makes Lambda scale out, and each new instance reads about 6 DataMall pages with your `AccountKey`.
- Impact:
  - Lambda costs beyond the free tier.
  - DataMall traffic under your key at a rate that may breach LTA's API terms or get the key throttled or revoked, which would break the app's mall data.
  - No alarm would tell you either is happening.

  The data itself is public, and the key can't be extracted through the proxy, so confidentiality isn't at risk.
- Remediation, cheapest first:
  1. **Set reserved concurrency** (e.g. 2–5) on the function. Excess calls then get HTTP 429 instead of new instances. If the account quota doesn't allow it, ask AWS to raise the account concurrency limit.
  2. **Add an AWS Budgets alert** at a small amount (e.g. US$1, actual and forecast), so abuse shows up in your inbox.
  3. Optional: put **CloudFront** in front, caching on the existing `Cache-Control: public, max-age=60`. Restrict the Function URL to CloudFront with `AWS_IAM` auth and origin access control. The origin is then read at most about once a minute per edge location, however much traffic arrives. CloudFront's free tier covers this scale.
- References: https://owasp.org/API-Security/editions/2023/en/0xa4-unrestricted-resource-consumption/ , https://cwe.mitre.org/data/definitions/770.html

### F-002 — DataMall failures are not logged
- Severity: Low
- CWE: CWE-778 (Insufficient Logging)
- Location: `proxy/mall_carparks.py:136-138` (already tagged `DEBT:`); `lambda_handler` returns 502 without logging.
- Description: When DataMall fails, the proxy serves its last good copy, or a 502, without writing anything to CloudWatch. A long outage, a revoked key (HTTP 401/403 from DataMall) or throttling would be invisible except through a stale `fetched_at`.
- Impact: Abuse (F-001) or key revocation goes unnoticed, and the app silently shows ageing mall data. The app's banner doesn't report proxy failures either: see the `DEBT:` in `lib/features/common/live_widgets.dart`.
- Remediation: log one line per failed load with the error class and HTTP status, never the key. For example, `print(f"datamall load failed: {error}")` in the `except DataMallUnavailable` branch, which goes to CloudWatch. Optionally add a CloudWatch metric filter and alarm on that line.
- References: https://cwe.mitre.org/data/definitions/778.html

### F-003 — Release builds are signed with the debug key
- Severity: Low
- CWE: CWE-1188 (Initialization of a Resource with an Insecure Default)
- Location: `android/app/build.gradle.kts:40` (`signingConfig = signingConfigs.getByName("debug")`, Flutter's template default).
- Description: The release APK is signed with the local debug keystore, which uses the well-known password `android` and isn't treated as a secret.
- Impact: The Play Store won't accept it. On sideloaded installs, anyone who obtains that keystore file could sign an APK that installs as an update over yours, with access to its stored data. This is low-risk while you only sideload onto your own phone.
- Remediation: before distributing, create a release keystore. Keep it and a `key.properties` with its passwords outside git (add both to `.gitignore`), and point a `release` signing config at them, as in Flutter's "Build and release an Android app" guide. Back the keystore up: losing it means you can't update the app.
- References: https://docs.flutter.dev/deployment/android#sign-the-app

### F-004 — App data is included in device backups
- Severity: Info
- CWE: CWE-359 (Exposure of Private Personal Information)
- Location: `android/app/src/main/AndroidManifest.xml:6` (no `android:allowBackup`, so it defaults to `true`).
- Description: Shared preferences go into Android backups: saved carparks, nicknames such as "Home", alert levels and recent searches. A carpark nicknamed "Home" reveals roughly where you live.
- Impact: Small. Google's cloud backups are end-to-end encrypted when the phone has a screen lock, and `adb backup` is restricted on current targets. Restoring onto a new phone is arguably useful.
- Remediation (optional): leave it as is if restore-on-new-phone is wanted. Otherwise set `android:allowBackup="false"`, or exclude shared preferences with `android:dataExtractionRules`.

### F-005 — Request log lines go to logcat in release builds
- Severity: Info
- CWE: CWE-532 (Insertion of Sensitive Information into Log File)
- Location: `lib/data/json_requests.dart:60`, `lib/data/carpark_directory.dart:110,137,148`, `lib/data/low_lot_alerts_background.dart:181`.
- Description: `debugPrint` also prints in release builds. The lines contain an API label, `live` or a past timestamp, the HTTP status and timing. They contain no location, no keys and no URLs with secrets.
- Impact: Negligible. On Android, only the app itself and adb can read its logcat.
- Remediation (optional): keep the logs, since they're how the one-call-a-minute rule is checked on a device, or gate them behind `kDebugMode`/`kProfileMode`.

### F-006 — Third parties see the map area and chosen carparks
- Severity: Info
- CWE: CWE-359
- Location: OneMap tile layer (`find_map_screen.dart`); Directions (`carpark_detail_screen.dart:606-615`).
- Description: Map tiles are fetched from OneMap for whatever area is on screen, which is usually around you. Directions hand the carpark's coordinates to Google Maps or Apple Maps. Your GPS position itself is never sent anywhere by the app: it is used on the device only, for the dot and distances.
- Impact: Inherent to showing a map, and over HTTPS. Worth a sentence in a privacy notice if the app is published.
- Remediation: none needed. Mention it in a privacy policy if you publish.

## Positive observations
- **Secrets:**
  - The DataMall key exists only in the Lambda environment and a git-ignored `.env`.
  - The app ships no secrets, and `app_defines.json` holds only the public proxy URL.
  - gitleaks found nothing in all 21 commits.
- **Proxy:**
  - A fixed upstream URL and no user input reach outbound requests, so there's no SSRF.
  - No `eval`, `pickle`, `subprocess` or file access.
  - Generic 502 errors, with no stack traces returned to callers.
  - Documented resource-policy conditions limit direct invocation to calls through the Function URL.
- **App:**
  - All endpoints are HTTPS, and no cleartext traffic is enabled.
  - No WebView and no HTML rendering, so no XSS sink.
  - External input (data.gov.sg, the proxy) is parsed defensively, with malformed rows dropped.
  - No deep-link intent filters: the only exported activity is the launcher.
  - `url_launcher` only opens `Uri.https` links built with encoded query parameters.
- **Location:**
  - Requested "while in use" only.
  - GPS stops whenever the app is hidden.
  - The background alert check doesn't use location.
- **Dependencies:** committed lockfile (`pubspec.lock`); no known CVEs. The proxy has no third-party Python dependencies.

## Tools run
| Tool | Version | Result |
|---|---|---|
| osv-scanner | 2.3.5 | Exit 0. 135 packages from `pubspec.lock`, 0 vulnerabilities |
| trivy fs (vuln, secret, misconfig) | 0.69.3 | Exit 0. 0 HIGH/CRITICAL. Some newer misconfig policies were skipped because they need trivy ≥ 0.72; update with `scoop update trivy` |
| gitleaks (git history, redacted) | 8.30.1 | 21 commits, ~1.2 MB scanned, 0 leaks |
| semgrep | — | Not installed (`pipx install semgrep`). Its Dart support is experimental; the Python proxy (163 lines) was reviewed by hand instead |
| CodeQL | — | Not installed; it doesn't support Dart in any case |
| nuclei, ZAP baseline | — | Not run: needs a target URL and your written authorisation |

Raw output is in `./security-review/`.

## Out of scope / not tested
- The deployed AWS configuration itself: IAM role, resource policy, concurrency and account settings. This review covered only what `proxy/README.md` documents.
- Live testing of the Function URL (DAST).
- The iOS build, which has never been compiled.
- Third-party services' own security (data.gov.sg, LTA DataMall, OneMap).
- On-device storage encryption and rooted-device scenarios.
- Business-logic abuse beyond the proxy's resource use.

## Recommended next steps
1. **F-001:** reserved concurrency is done. Add the AWS Budgets zero-spend alert, about 2 minutes in the console.
2. **F-002:** log DataMall failures in the proxy. A small change, and it also makes F-001 abuse visible.
3. **F-003:** create a release keystore before distributing the app beyond your own phone.
4. Optionally decide on F-004 and F-005. F-006 needs a privacy-policy line if published.
5. A human pentest isn't warranted at this scale: no accounts, no PII stored server-side, no payments. Revisit if the app is published widely or starts handling user data.
