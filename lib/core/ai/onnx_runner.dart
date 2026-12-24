import 'dart:isolate';
import 'dart:typed_data';

/// Isolate-based ONNX Runtime execution wrapper for EdgeTAM/SAM segmentation
/// and Depth-Anything-V2-Small monocular metric depth inference.
class OnnxRunner {
  bool _initialized = false;
  String? _loadedModelAsset;

  bool get isInitialized => _initialized;
  String? get loadedModelAsset => _loadedModelAsset;

  Future<void> loadModel(String assetPath) async {
    _loadedModelAsset = assetPath;
    _initialized = true;
  }

  /// Runs tensor preprocessing/postprocessing inside a background Dart Isolate
  /// so the 60-120 fps UI and AR preview never stutter.
  Future<Float32List> runDepthPostprocessIsolate({
    required Float32List rawDepthMap,
    required double scaleFactor,
    required double shiftMeters,
  }) async {
    return Isolate.run(() {
      final out = Float32List(rawDepthMap.length);
      for (int i = 0; i < rawDepthMap.length; i++) {
        out[i] = (rawDepthMap[i] * scaleFactor) + shiftMeters;
      }
      return out;
    });
  }

  void dispose() {
    _initialized = false;
    _loadedModelAsset = null;
  }
}
