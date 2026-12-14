/// What a profile save did to the map location: the `location_updated`,
/// `location_precision` and `location_warning` fields the backend sends
/// beside `data` when a doctor or a pharmacy saves its profile.
///
/// The address itself is always saved as typed; only its place on the map,
/// which nearby searches use, can fall short.
class LocationOutcome {
  const LocationOutcome({this.updated = false, this.precision, this.warning});

  factory LocationOutcome.fromResponse(Map<String, dynamic> body) {
    final precision = body['location_precision'];
    final warning = body['location_warning'];
    return LocationOutcome(
      updated: body['location_updated'] == true,
      precision: precision?.toString(),
      warning: warning == null || '$warning'.trim().isEmpty ? null : '$warning',
    );
  }

  /// Whether the map location changed.
  final bool updated;

  /// "exact", "approximate", or null when not on the map (or not reported).
  final String? precision;

  /// The backend's own warning, present whenever the location is not exact.
  final String? warning;

  /// What to tell the user, or null when there is nothing to say.
  ///
  /// Not the backend's [warning] itself: that asks them to drop a pin on the
  /// map, which this app has no way to do yet. [place] names what is on the
  /// map: "practice" or "pharmacy".
  String? notice(String place) {
    if (warning == null) return null;
    if (!updated) {
      return "The new address couldn't be found on the map, so the map still "
          'shows your $place where it was. Check the street, suburb and town.';
    }
    if (precision == 'approximate') {
      return 'The map shows your $place at its suburb or town, not its exact '
          'street.';
    }
    return "Your address couldn't be found on the map, so patients searching "
        "nearby won't find your $place yet. Check the street, suburb and town.";
  }
}
