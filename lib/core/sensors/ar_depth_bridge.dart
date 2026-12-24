import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/services.dart';

/// Camera intrinsics from ARCore / ARKit.
class CameraIntrinsics {
  final double fx;
  final double fy;
  final double cx;
  final double cy;
  final int width;
  final int height;

  const CameraIntrinsics({
    required this.fx,
    required this.fy,
    required this.cx,
    required this.cy,
    required this.width,
    required this.height,
  });

  factory CameraIntrinsics.fromMap(Map<dynamic, dynamic> map) =>
      CameraIntrinsics(
        fx: (map['fx'] as num).toDouble(),
        fy: (map['fy'] as num).toDouble(),
        cx: (map['cx'] as num).toDouble(),
        cy: (map['cy'] as num).toDouble(),
        width: (map['width'] as num).toInt(),
        height: (map['height'] as num).toInt(),
      );
}

/// Synchronized AR Depth + Confidence + Intrinsics frame from Kotlin/Swift.
class ArDepthFrame {
  final int depthWidth;
  final int depthHeight;
  final Uint16List depthMm; // 16-bit depth in millimeters
  final Uint8List confidence; // 8-bit confidence 0..255
  final CameraIntrinsics intrinsics;
  final bool hasHardwareDepth;

  const ArDepthFrame({
    required this.depthWidth,
    required this.depthHeight,
    required this.depthMm,
    required this.confidence,
    required this.intrinsics,
    required this.hasHardwareDepth,
  });

  /// Fraction of valid high-confidence depth pixels (>= [minConfidence]).
  double validConfidenceRatio({int minConfidence = 190}) {
    if (confidence.isEmpty) return 0.0;
    int good = 0;
    for (int i = 0; i < confidence.length; i++) {
      if (confidence[i] >= minConfidence && depthMm[i] > 0) good++;
    }
    return good / confidence.length;
  }

  /// Back-projects pixel (u, v) in depth image coordinates to 3D camera-space meters.
  List<double>? backProjectPixel(
    int u,
    int v, {
    int minConfidence = 190,
  }) {
    if (u < 0 || u >= depthWidth || v < 0 || v >= depthHeight) return null;
    final idx = v * depthWidth + u;
    if (confidence[idx] < minConfidence || depthMm[idx] == 0) return null;

    final z = depthMm[idx] / 1000.0;
    final scaleX = depthWidth / intrinsics.width;
    final scaleY = depthHeight / intrinsics.height;
    final fx = intrinsics.fx * scaleX;
    final fy = intrinsics.fy * scaleY;
    final cx = intrinsics.cx * scaleX;
    final cy = intrinsics.cy * scaleY;

    final x = (u - cx) * z / fx;
    final y = (v - cy) * z / fy;
    return [x, y, z];
  }

  /// Computes gravity-aligned vertical height:
  /// H = |(P_top - P_bottom) . g_hat|
  static double gravityAlignedHeight({
    required List<double> pTop,
    required List<double> pBottom,
    required List<double> gravityUnitVector,
  }) {
    final dx = pTop[0] - pBottom[0];
    final dy = pTop[1] - pBottom[1];
    final dz = pTop[2] - pBottom[2];
    final dot = dx * gravityUnitVector[0] +
        dy * gravityUnitVector[1] +
        dz * gravityUnitVector[2];
    return dot.abs();
  }

  /// Euclidean 3D distance between two back-projected points.
  static double distance3D(List<double> a, List<double> b) {
    final dx = a[0] - b[0];
    final dy = a[1] - b[1];
    final dz = a[2] - b[2];
    return math.sqrt(dx * dx + dy * dy + dz * dz);
  }
}

/// PlatformChannel bridge to native Kotlin `DepthARView` (ARCore) and Swift `ARKitDepthView` (ARKit).
class ArDepthBridge {
  static const MethodChannel _channel =
      MethodChannel('com.gravitas.measure/ar_depth');

  /// Checks whether device supports hardware ToF/LiDAR or ARCore Raw Depth.
  Future<({bool arSupported, bool hasHardwareDepth, String backend})>
      checkCapabilities() async {
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>('checkCapabilities');
      if (res == null) {
        return (arSupported: false, hasHardwareDepth: false, backend: 'unavailable');
      }
      return (
        arSupported: (res['arSupported'] as bool?) ?? false,
        hasHardwareDepth: (res['hasHardwareDepth'] as bool?) ?? false,
        backend: (res['backend'] as String?) ?? 'unknown',
      );
    } on MissingPluginException {
      return (arSupported: false, hasHardwareDepth: false, backend: 'unavailable');
    }
  }

  /// Captures a synchronized 16-bit depth + 8-bit confidence + intrinsics frame.
  Future<ArDepthFrame?> captureDepthFrame() async {
    try {
      final map = await _channel.invokeMapMethod<String, dynamic>('captureDepthFrame');
      if (map == null) return null;
      final depthBytes = map['depthMm'] as Uint8List;
      final depthShorts = Uint16List.view(
        depthBytes.buffer,
        depthBytes.offsetInBytes,
        depthBytes.lengthInBytes ~/ 2,
      );
      return ArDepthFrame(
        depthWidth: (map['depthWidth'] as num).toInt(),
        depthHeight: (map['depthHeight'] as num).toInt(),
        depthMm: depthShorts,
        confidence: map['confidence'] as Uint8List,
        intrinsics: CameraIntrinsics.fromMap(map['intrinsics'] as Map),
        hasHardwareDepth: (map['hasHardwareDepth'] as bool?) ?? false,
      );
    } on MissingPluginException {
      return null;
    }
  }
}
