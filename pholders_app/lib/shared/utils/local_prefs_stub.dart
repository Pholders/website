final _values = <String, String>{};

/// The value kept under [key], or null.
String? readLocalPref(String key) => _values[key];

/// Keeps [value] under [key]; null forgets it.
void writeLocalPref(String key, String? value) {
  if (value == null) {
    _values.remove(key);
  } else {
    _values[key] = value;
  }
}
