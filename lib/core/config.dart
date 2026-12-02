/// App configuration from build-time `--dart-define`s. Nothing secret is
/// hardcoded: the data.gov.sg key is optional and supplied at build time, e.g.
/// `flutter run --dart-define=DATA_GOV_SG_API_KEY=...`.
abstract final class AppConfig {
  static const liveAvailabilityUrl =
      'https://api.data.gov.sg/v1/transport/carpark-availability';

  /// Empty when not supplied; requests then go out keyless (the v1 endpoint
  /// answered keyless with no rate-limit headers when checked on 2026-12-02).
  static const dataGovSgApiKey = String.fromEnvironment('DATA_GOV_SG_API_KEY');

  // DEBT: header name unverified (no key available when built); data.gov.sg
  // documents `x-api-key` for its newer APIs. Confirm once a key is issued.
  static const apiKeyHeader = 'x-api-key';

  /// Gates the not-yet-built history features (see HistoryRepository).
  static const historyEnabled = bool.fromEnvironment('HISTORY_ENABLED');
}
