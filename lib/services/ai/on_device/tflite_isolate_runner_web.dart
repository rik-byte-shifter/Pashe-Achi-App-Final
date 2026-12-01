class TfliteIsolateRunner {
  TfliteIsolateRunner._(this.assetPath);

  final String assetPath;

  static Future<TfliteIsolateRunner?> load(String assetPath) async => null;

  Future<List<double>?> runFlat({
    required List<double> input,
    required List<int> inputShape,
    required int outputLength,
  }) async =>
      null;

  Future<List<double>?> runNested({
    required Object input,
    required int outputLength,
  }) async =>
      null;
}

bool onDeviceMlForceHeuristics = false;
