/// OpenWeatherMap credentials and endpoints used across the app.
///
/// Prefer `--dart-define=OPENWEATHER_API_KEY=...` for builds.
/// The embedded default keeps local/dev runs working without extra flags.
class OpenWeatherConfig {
  static const String _embeddedKey = '017195149e45a98daa0de823c92027ba';
  static const String _keyFromEnvironment =
      String.fromEnvironment('OPENWEATHER_API_KEY');

  static String get apiKey =>
      _keyFromEnvironment.isNotEmpty ? _keyFromEnvironment : _embeddedKey;

  static const String baseUrl = 'https://api.openweathermap.org/data/2.5';
  static const String units = 'metric';
}
