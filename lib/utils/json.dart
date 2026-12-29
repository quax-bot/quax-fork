typedef Json = Map<String, dynamic>;

Iterable<Json> jsonObjects(dynamic list) => (list is List ? list : const <dynamic>[]).whereType<Json>();

/// The entries of [json] that have a value.
Json withoutNulls(Json json) => {
  for (final MapEntry(:key, :value) in json.entries) key: ?value,
};

/// [text], or null when it is empty.
String? filledText(dynamic text) => text is String && text.isNotEmpty ? text : null;
