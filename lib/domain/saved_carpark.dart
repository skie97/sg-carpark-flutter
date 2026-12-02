/// A carpark the user has saved, with an optional nickname and low-lots alert.
library;

import 'dart:convert';

class SavedCarpark {
  const SavedCarpark({
    required this.number,
    this.nickname,
    this.alertEnabled = false,
    this.alertThreshold = defaultAlertThreshold,
  });

  static const defaultAlertThreshold = 20;

  final String number;
  final String? nickname;
  final bool alertEnabled;

  /// Alert when free car lots drop below this.
  final int alertThreshold;

  SavedCarpark copyWith({
    String? Function()? nickname,
    bool? alertEnabled,
    int? alertThreshold,
  }) => SavedCarpark(
    number: number,
    nickname: nickname == null ? this.nickname : nickname(),
    alertEnabled: alertEnabled ?? this.alertEnabled,
    alertThreshold: alertThreshold ?? this.alertThreshold,
  );

  Map<String, dynamic> toJson() => {
    'number': number,
    if (nickname != null) 'nickname': nickname,
    'alertEnabled': alertEnabled,
    'alertThreshold': alertThreshold,
  };

  /// Missing optional fields fall back to defaults. Throws [FormatException]
  /// when `number` is missing.
  factory SavedCarpark.fromJson(Map<String, dynamic> json) {
    final number = json['number'];
    if (number is! String) {
      throw FormatException('saved carpark without number', json);
    }
    final nickname = json['nickname'];
    final alertEnabled = json['alertEnabled'];
    final alertThreshold = json['alertThreshold'];
    return SavedCarpark(
      number: number,
      nickname: nickname is String ? nickname : null,
      alertEnabled: alertEnabled is bool ? alertEnabled : false,
      alertThreshold: alertThreshold is int
          ? alertThreshold
          : defaultAlertThreshold,
    );
  }

  static String encodeList(List<SavedCarpark> saved) =>
      jsonEncode([for (final s in saved) s.toJson()]);

  /// Decodes stored text. Malformed entries are dropped, and unreadable text
  /// decodes as an empty list, so a corrupt store never blocks the app.
  static List<SavedCarpark> decodeList(String? text) {
    if (text == null) return const [];
    final Object? decoded;
    try {
      decoded = jsonDecode(text);
    } on FormatException {
      return const [];
    }
    if (decoded is! List) return const [];
    return [
      for (final entry in decoded)
        if (entry is Map<String, dynamic> && entry['number'] is String)
          SavedCarpark.fromJson(entry),
    ];
  }

  @override
  bool operator ==(Object other) =>
      other is SavedCarpark &&
      other.number == number &&
      other.nickname == nickname &&
      other.alertEnabled == alertEnabled &&
      other.alertThreshold == alertThreshold;

  @override
  int get hashCode =>
      Object.hash(number, nickname, alertEnabled, alertThreshold);

  @override
  String toString() =>
      'SavedCarpark($number, $nickname, $alertEnabled, $alertThreshold)';
}
