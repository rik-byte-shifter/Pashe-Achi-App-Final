/// Fair booth builds. Defaults ON so a normal `flutter run` still demos proxy data.
/// Disable with `--dart-define=FAIR_DEMO=false`.
class FairDemo {
  FairDemo._();

  static const bool enabled = bool.fromEnvironment('FAIR_DEMO', defaultValue: true);

  /// Extra seed toggle; samples already follow [enabled] via SyntheticDataService.
  static const bool useSeedAlerts = bool.fromEnvironment('USE_SEED_ALERTS', defaultValue: true);
}
