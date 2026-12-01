import 'dart:typed_data';

/// Web stub for `package:tflite_flutter` so Web builds compile without `dart:ffi`.
class Interpreter {
  Interpreter._();

  static Future<Interpreter> fromAsset(String assetName) async {
    throw UnsupportedError('TFLite is not supported on Web');
  }

  static Interpreter fromBuffer(Uint8List buffer) {
    throw UnsupportedError('TFLite is not supported on Web');
  }

  void run(Object input, Object output) {}

  void close() {}
}
