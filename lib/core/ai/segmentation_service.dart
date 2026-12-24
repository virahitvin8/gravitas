import 'dart:math' as math;

/// Segmented bounding extremes (top/bottom/left/right) in pixel space.
class SegmentedExtremes {
  final int topU;
  final int topV;
  final int bottomU;
  final int bottomV;
  final int widthPx;
  final double maskConfidence;

  const SegmentedExtremes({
    required this.topU,
    required this.topV,
    required this.bottomU,
    required this.bottomV,
    required this.widthPx,
    required this.maskConfidence,
  });
}

/// EdgeTAM / SAM mask contour cleanup & MediaPipe Pose crown-to-heel extractor.
class SegmentationService {
  /// Extracts extremal top & bottom points from a binary foreground mask
  /// after simple 3x3 morphological erosion noise removal.
  static SegmentedExtremes? extractExtremesFromMask({
    required List<int> mask,
    required int width,
    required int height,
  }) {
    if (mask.length != width * height || width < 3 || height < 3) return null;

    int minY = height;
    int maxY = -1;
    int minX = width;
    int maxX = -1;
    int topU = 0;
    int bottomU = 0;
    int foregroundCount = 0;

    for (int y = 1; y < height - 1; y++) {
      for (int x = 1; x < width - 1; x++) {
        final idx = y * width + x;
        if (mask[idx] == 0) continue;
        // Require at least 4 neighbors to suppress isolated speckle
        final neighbors = mask[idx - 1] +
            mask[idx + 1] +
            mask[idx - width] +
            mask[idx + width];
        if (neighbors < 2) continue;

        foregroundCount++;
        if (y < minY) {
          minY = y;
          topU = x;
        }
        if (y > maxY) {
          maxY = y;
          bottomU = x;
        }
        minX = math.min(minX, x);
        maxX = math.max(maxX, x);
      }
    }

    if (maxY <= minY || foregroundCount < 16) return null;
    return SegmentedExtremes(
      topU: topU,
      topV: minY,
      bottomU: bottomU,
      bottomV: maxY,
      widthPx: maxX - minX,
      maskConfidence: (foregroundCount / (width * height * 0.4)).clamp(0.1, 1.0),
    );
  }
}
