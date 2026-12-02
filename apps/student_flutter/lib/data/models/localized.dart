/// Language-keyed text (`{"hi": "...", "en": "..."}`) as stored on the server.
class LocalizedText {
  const LocalizedText(this.values);

  final Map<String, String> values;

  factory LocalizedText.fromJson(Object? json) {
    if (json is Map) {
      return LocalizedText({
        for (final e in json.entries)
          if (e.value is String && (e.value as String).trim().isNotEmpty) '${e.key}': e.value as String,
      });
    }
    return const LocalizedText({});
  }

  bool get isEmpty => values.isEmpty;
  Set<String> get languages => values.keys.toSet();

  /// Preferred language first, then Hindi, then English, then anything.
  String resolve(String lang) => values[lang] ?? values['hi'] ?? values['en'] ?? (values.isEmpty ? '' : values.values.first);
}
