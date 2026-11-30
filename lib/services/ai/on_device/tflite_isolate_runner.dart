import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:tflite_flutter/tflite_flutter.dart';

import '../../../core/logger.dart';

/// Runs TFLite inference off the UI isolate when possible.
///
/// The interpreter is created inside [Isolate.run] from model bytes so native
/// FFI stays on the worker isolate. Missing assets return null — callers fall back.
class TfliteIsolateRunner {
  TfliteIsolateRunner._(this.assetPath, this._modelBytes);

  final String assetPath;
  final Uint8List _modelBytes;

  static Future<TfliteIsolateRunner?> load(String assetPath) async {
    try {
      final data = await rootBundle.load(assetPath);
      final bytes = data.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      );
      if (bytes.isEmpty) return null;
      return TfliteIsolateRunner._(assetPath, bytes);
    } catch (error, stack) {
      appLog('TFLite asset missing: $assetPath', error, stack);
      return null;
    }
  }

  /// Flattened float input → flattened float output (first tensor).
  Future<List<double>?> runFlat({
    required List<double> input,
    required List<int> inputShape,
    required int outputLength,
  }) async {
    final bytes = Uint8List.fromList(_modelBytes);
    final inputCopy = List<double>.from(input);
    final shapeCopy = List<int>.from(inputShape);
    try {
      return await Isolate.run(() {
        return _inferFlat(
          modelBytes: bytes,
          input: inputCopy,
          inputShape: shapeCopy,
          outputLength: outputLength,
        );
      });
    } catch (error, stack) {
      // Some platforms reject FFI inside Isolate.run — retry on current isolate.
      appLog('TFLite isolate failed, retrying inline: $assetPath', error, stack);
      try {
        return _inferFlat(
          modelBytes: bytes,
          input: inputCopy,
          inputShape: shapeCopy,
          outputLength: outputLength,
        );
      } catch (error2, stack2) {
        appLog('TFLite inline infer failed: $assetPath', error2, stack2);
        return null;
      }
    }
  }

  /// Nested list input matching the model signature (e.g. `[1][100][6]`).
  Future<List<double>?> runNested({
    required Object input,
    required int outputLength,
  }) async {
    final bytes = Uint8List.fromList(_modelBytes);
    try {
      return await Isolate.run(() {
        return _inferNested(
          modelBytes: bytes,
          input: input,
          outputLength: outputLength,
        );
      });
    } catch (error, stack) {
      appLog('TFLite nested isolate failed, retrying inline: $assetPath', error, stack);
      try {
        return _inferNested(
          modelBytes: bytes,
          input: input,
          outputLength: outputLength,
        );
      } catch (error2, stack2) {
        appLog('TFLite nested inline failed: $assetPath', error2, stack2);
        return null;
      }
    }
  }
}

List<double>? _inferFlat({
  required Uint8List modelBytes,
  required List<double> input,
  required List<int> inputShape,
  required int outputLength,
}) {
  Interpreter? interpreter;
  try {
    interpreter = Interpreter.fromBuffer(modelBytes);
    final reshaped = _reshape(input, inputShape);
    final output = List.filled(outputLength, 0.0);
    final outContainer = [output];
    interpreter.run(reshaped, outContainer);
    return List<double>.from(outContainer[0]);
  } catch (_) {
    // Some models expect a raw typed buffer — try Float32List.
    try {
      interpreter ??= Interpreter.fromBuffer(modelBytes);
      final typed = Float32List.fromList(input);
      final output = Float32List(outputLength);
      interpreter.run(typed, output);
      return output.toList();
    } catch (_) {
      return null;
    }
  } finally {
    interpreter?.close();
  }
}

List<double>? _inferNested({
  required Uint8List modelBytes,
  required Object input,
  required int outputLength,
}) {
  Interpreter? interpreter;
  try {
    interpreter = Interpreter.fromBuffer(modelBytes);
    final output = [List<double>.filled(outputLength, 0)];
    interpreter.run(input, output);
    return List<double>.from(output[0]);
  } catch (_) {
    return null;
  } finally {
    interpreter?.close();
  }
}

Object _reshape(List<double> flat, List<int> shape) {
  if (shape.isEmpty) return flat;
  if (shape.length == 1) {
    return flat.take(shape[0]).toList();
  }
  if (shape.length == 2) {
    final rows = shape[0];
    final cols = shape[1];
    return [
      for (var r = 0; r < rows; r++)
        flat.sublist(r * cols, (r + 1) * cols),
    ];
  }
  if (shape.length == 3) {
    final a = shape[0];
    final b = shape[1];
    final c = shape[2];
    var i = 0;
    return [
      for (var x = 0; x < a; x++)
        [
          for (var y = 0; y < b; y++)
            [
              for (var z = 0; z < c; z++) flat[i++],
            ],
        ],
    ];
  }
  if (shape.length == 4) {
    final a = shape[0];
    final b = shape[1];
    final c = shape[2];
    final d = shape[3];
    var i = 0;
    return [
      for (var w = 0; w < a; w++)
        [
          for (var x = 0; x < b; x++)
            [
              for (var y = 0; y < c; y++)
                [
                  for (var z = 0; z < d; z++) flat[i++],
                ],
            ],
        ],
    ];
  }
  return flat;
}

/// When true, classifiers skip TFLite asset load (unit tests / forced fallback).
bool onDeviceMlForceHeuristics = false;
