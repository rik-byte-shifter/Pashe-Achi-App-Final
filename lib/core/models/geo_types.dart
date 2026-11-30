/// Firebase-free replacements for GeoPoint and Timestamp so existing models,
/// tests, and UI widgets remain compatible without cloud_firestore.
class GeoPoint {
  const GeoPoint(this.latitude, this.longitude);

  final double latitude;
  final double longitude;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is GeoPoint && other.latitude == latitude && other.longitude == longitude;

  @override
  int get hashCode => Object.hash(latitude, longitude);
}

class Timestamp implements Comparable<Timestamp> {
  Timestamp(this._seconds, this._nanoseconds);

  factory Timestamp.fromDate(DateTime date) {
    final utc = date.toUtc();
    final ms = utc.millisecondsSinceEpoch;
    final secs = ms ~/ 1000;
    final nanos = (ms % 1000) * 1000000;
    return Timestamp(secs, nanos);
  }

  factory Timestamp.now() => Timestamp.fromDate(DateTime.now().toUtc());

  final int _seconds;
  final int _nanoseconds;

  DateTime toDate() => DateTime.fromMillisecondsSinceEpoch(
        _seconds * 1000 + _nanoseconds ~/ 1000000,
        isUtc: true,
      ).toLocal();

  int get millisecondsSinceEpoch => _seconds * 1000 + _nanoseconds ~/ 1000000;

  @override
  int compareTo(Timestamp other) =>
      millisecondsSinceEpoch.compareTo(other.millisecondsSinceEpoch);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Timestamp &&
          other._seconds == _seconds &&
          other._nanoseconds == _nanoseconds;

  @override
  int get hashCode => Object.hash(_seconds, _nanoseconds);
}
