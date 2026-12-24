/// Scale calibration & multi-frame parallax fusion for non-LiDAR / non-ToF devices
/// using Depth-Anything-V2-Small (ONNX) / Depth Pro (Core ML).
class DepthFallbackService {
  double _calibratedScale = 1.0;
  bool _hasReferenceCalibration = false;

  bool get hasReferenceCalibration => _hasReferenceCalibration;
  double get calibratedScale => _calibratedScale;

  /// Calibrates monocular depth scale against a known physical reference
  /// (e.g., A4 sheet 0.297 m, credit card 0.0856 m, or user eye height).
  void calibrateWithReference({
    required double knownMeters,
    required double measuredRawMeters,
  }) {
    if (knownMeters <= 0 || measuredRawMeters <= 0) {
      throw ArgumentError('Calibration dimensions must be positive.');
    }
    _calibratedScale = knownMeters / measuredRawMeters;
    _hasReferenceCalibration = true;
  }

  /// Applies calibrated scale to monocular metric depth estimate.
  double applyScale(double rawMetricDepthMeters) =>
      rawMetricDepthMeters * _calibratedScale;
}
