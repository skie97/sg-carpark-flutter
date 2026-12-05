/// App configuration from build-time `--dart-define`s, normally passed with
/// `--dart-define-from-file=app_defines.json` (see README.md). Nothing secret
/// is hardcoded or compiled in: the DataMall key stays on the proxy.
abstract final class AppConfig {
  static const liveAvailabilityUrl =
      'https://api.data.gov.sg/v1/transport/carpark-availability';

  /// Empty when not supplied; requests then go out keyless (the v1 endpoint
  /// answered keyless with no rate-limit headers when checked on 2026-12-02).
  static const dataGovSgApiKey = String.fromEnvironment('DATA_GOV_SG_API_KEY');

  /// The header data.gov.sg documents for API keys
  /// (guide.data.gov.sg → "How to use your API key", checked 2026-12-02).
  // DEBT: the docs only show it on v2 URLs; whether the v1 carpark endpoint
  // honours a key (and lifts the 6-per-10-s limit) is untested without one.
  // The docs also say not to ship a key in client code: a production key
  // belongs behind the planned history service, not in the app binary.
  static const apiKeyHeader = 'x-api-key';

  /// The DataMall proxy's Function URL (`proxy/`), which serves LTA mall and
  /// URA carparks. Empty when not supplied; the app then shows HDB carparks
  /// only.
  static const mallAvailabilityUrl = String.fromEnvironment('MALL_AVAILABILITY_URL');

  /// Gates the not-yet-built history features (see HistoryRepository).
  static const historyEnabled = bool.fromEnvironment('HISTORY_ENABLED');
}
