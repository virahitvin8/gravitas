import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import '../../core/ai/depth_fallback_service.dart';
import '../../core/physics/mass_mechanics.dart';
import '../../core/sensors/ar_depth_bridge.dart';
import '../../core/sensors/sensor_hub.dart';
import '../../core/state/app_state.dart';
import '../../core/theme/gravitas_theme.dart';
import '../../core/widgets/physics_result_card.dart';

enum SnapTargetType { person, object }

class SnapMeasurementResult {
  final double heightMeters;
  final double sigmaHeightMeters;
  final double widthMeters;
  final double massKg;
  final double sigmaMassKg;
  final double confidence;
  final String methodUsed;
  final String equation;
  final Map<String, String> rawDetails;
  final String? calibrationNote;

  const SnapMeasurementResult({
    required this.heightMeters,
    required this.sigmaHeightMeters,
    required this.widthMeters,
    required this.massKg,
    required this.sigmaMassKg,
    required this.confidence,
    required this.methodUsed,
    required this.equation,
    required this.rawDetails,
    this.calibrationNote,
  });
}

/// Zero-knowledge Quick Snap screen:
/// Take or pick a photo of a person or object -> automatically outputs
/// Height (ft, in, cm, m), Width (cm, in, m), and Weight (kg, lb).
class QuickSnapScreen extends StatefulWidget {
  final GravitasAppState appState;
  final SensorHub sensorHub;
  final ArDepthBridge arBridge;

  const QuickSnapScreen({
    super.key,
    required this.appState,
    required this.sensorHub,
    required this.arBridge,
  });

  @override
  State<QuickSnapScreen> createState() => _QuickSnapScreenState();
}

class _QuickSnapScreenState extends State<QuickSnapScreen> {
  final ImagePicker _picker = ImagePicker();
  final DepthFallbackService _fallback = DepthFallbackService();

  SnapTargetType _target = SnapTargetType.person;
  File? _photoFile;
  bool _analyzing = false;
  SnapMeasurementResult? _result;

  final _distanceCtrl = TextEditingController(text: '2.5');

  @override
  void dispose() {
    _distanceCtrl.dispose();
    super.dispose();
  }

  Future<void> _captureAndMeasure(ImageSource source) async {
    final picked = await _picker.pickImage(
      source: source,
      maxWidth: 1600,
      imageQuality: 90,
    );
    if (picked == null) return;

    setState(() {
      _photoFile = File(picked.path);
      _analyzing = true;
      _result = null;
    });

    try {
      final bytes = await _photoFile!.readAsBytes();
      final decoded = img.decodeImage(bytes);
      if (decoded == null) {
        setState(() => _analyzing = false);
        return;
      }

      // Compute foreground silhouette span from edge/contrast profile
      final span = _extractSilhouetteSpan(decoded);

      // Try hardware AR depth first; fall back to pinhole + user/preset camera distance
      final caps = await widget.arBridge.checkCapabilities();
      double? arHeightM;
      double? arWidthM;
      double conf = 0.76;
      String method = 'Monocular Pinhole + Silhouette';
      String? note;

      if (caps.arSupported) {
        final frame = await widget.arBridge.captureDepthFrame();
        if (frame != null && frame.validConfidenceRatio(minConfidence: 190) >= 0.25) {
          final pTop = frame.backProjectPixel(
            (span.centerX * frame.depthWidth).round().clamp(0, frame.depthWidth - 1),
            (span.topY * frame.depthHeight).round().clamp(0, frame.depthHeight - 1),
          );
          final pBot = frame.backProjectPixel(
            (span.centerX * frame.depthWidth).round().clamp(0, frame.depthWidth - 1),
            (span.bottomY * frame.depthHeight).round().clamp(0, frame.depthHeight - 1),
          );
          if (pTop != null && pBot != null) {
            arHeightM = ArDepthFrame.distance3D(pTop, pBot);
            arWidthM = arHeightM * (span.widthRatio / span.heightRatio);
            conf = frame.validConfidenceRatio(minConfidence: 190);
            method = 'AR 16-bit Depth + Silhouette';
          }
        }
      }

      // Monocular pinhole fallback: H = 2 * D * tan(FOV_v / 2) * heightRatio
      // Typical smartphone vertical FOV ~ 62 deg (tan(31 deg) ≈ 0.60086)
      final distM = double.tryParse(_distanceCtrl.text.trim()) ?? 2.5;
      final heightM = arHeightM ??
          _fallback.applyScale(2.0 * distM * 0.60086 * span.heightRatio);
      final widthM = arWidthM ??
          (heightM * (span.widthRatio / span.heightRatio) * (decoded.width / decoded.height));

      final clampedH = heightM.clamp(0.15, 30.0);
      final clampedW = widthM.clamp(0.05, 10.0);

      final MassResult massRes;
      if (_target == SnapTargetType.person) {
        massRes = MassMechanicsPhysics.anthropometricBodyMass(
          heightMeters: clampedH > 0.45 ? clampedH : 1.70,
          shoulderWidthMeters: clampedW.clamp(0.25, 0.70),
          waistWidthMeters: (clampedW * 0.74).clamp(0.18, 0.55),
          hipWidthMeters: (clampedW * 0.82).clamp(0.22, 0.60),
        );
      } else {
        final vol = MassMechanicsPhysics.boxVolume(
          widthM: clampedW,
          depthM: clampedW * 0.75,
          heightM: clampedH,
        );
        final mat = widget.appState.materialDb?.materials.first;
        massRes = MassMechanicsPhysics.volumetricMass(
          volumeM3: vol,
          sigmaVolumeM3: vol * 0.12,
          rhoMinKgM3: mat?.rhoMin ?? 500,
          rhoTypKgM3: mat?.rhoTyp ?? 1000,
          rhoMaxKgM3: mat?.rhoMax ?? 1800,
        );
      }

      if (arHeightM == null) {
        note =
            'Using camera distance ${distM.toStringAsFixed(1)} m (monocular pinhole). Adjust distance above for exact scale.';
      }

      setState(() {
        _result = SnapMeasurementResult(
          heightMeters: clampedH,
          sigmaHeightMeters: arHeightM != null ? 0.025 : clampedH * 0.06,
          widthMeters: clampedW,
          massKg: massRes.massKg,
          sigmaMassKg: massRes.sigmaKg,
          confidence: conf,
          methodUsed: method,
          equation: massRes.equationLatex,
          calibrationNote: note,
          rawDetails: {
            'Photo Resolution': '${decoded.width} × ${decoded.height}',
            'Height Span': '${(span.heightRatio * 100).toStringAsFixed(1)}% of frame',
            'Width Span': '${(span.widthRatio * 100).toStringAsFixed(1)}% of frame',
            'Target Mode': _target == SnapTargetType.person ? 'Person (Anthropometric)' : 'Object (Volumetric)',
          },
        );
      });
    } finally {
      if (mounted) setState(() => _analyzing = false);
    }
  }

  /// Extracts normalized bounding span [topY, bottomY, widthRatio, heightRatio, centerX]
  /// from central foreground contrast against image border background.
  ({
    double topY,
    double bottomY,
    double widthRatio,
    double heightRatio,
    double centerX,
  }) _extractSilhouetteSpan(img.Image image) {
    final w = image.width;
    final h = image.height;
    // Sample border average color as background reference
    double bgR = 0, bgG = 0, bgB = 0;
    int bgCount = 0;
    for (int x = 0; x < w; x += 8) {
      final pTop = image.getPixel(x, 2);
      bgR += pTop.r;
      bgG += pTop.g;
      bgB += pTop.b;
      bgCount++;
    }
    bgR /= bgCount;
    bgG /= bgCount;
    bgB /= bgCount;

    int minY = h, maxY = 0, minX = w, maxX = 0;
    int hits = 0;
    for (int y = (h * 0.05).round(); y < (h * 0.95).round(); y += 4) {
      for (int x = (w * 0.1).round(); x < (w * 0.9).round(); x += 4) {
        final p = image.getPixel(x, y);
        final diff = (p.r - bgR).abs() + (p.g - bgG).abs() + (p.b - bgB).abs();
        if (diff > 75) {
          hits++;
          if (y < minY) minY = y;
          if (y > maxY) maxY = y;
          if (x < minX) minX = x;
          if (x > maxX) maxX = x;
        }
      }
    }

    if (hits < 20 || maxY <= minY) {
      return (
        topY: 0.15,
        bottomY: 0.85,
        widthRatio: 0.28,
        heightRatio: 0.70,
        centerX: 0.5,
      );
    }

    return (
      topY: minY / h,
      bottomY: maxY / h,
      widthRatio: ((maxX - minX) / w).clamp(0.10, 0.85),
      heightRatio: ((maxY - minY) / h).clamp(0.15, 0.90),
      centerX: ((minX + maxX) / 2.0) / w,
    );
  }

  String _formatAllHeightUnits(double meters) {
    final cm = meters * 100.0;
    final totalInches = meters * 39.3700787;
    final feet = totalInches ~/ 12;
    final remInches = totalInches - (feet * 12);
    return '$feet ft ${remInches.toStringAsFixed(1)} in  ·  ${cm.toStringAsFixed(1)} cm  ·  ${meters.toStringAsFixed(2)} m';
  }

  String _formatAllMassUnits(double kg) {
    final lb = kg * 2.20462262;
    return '${kg.toStringAsFixed(1)} kg  ·  ${lb.toStringAsFixed(1)} lb';
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Quick Snap · Auto-Measure',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Just snap or pick a photo. Automatically estimates Height (ft, in, cm, m), Width, and Weight (kg, lb).',
                  style: TextStyle(
                      color: GravitasTheme.textSecondary, fontSize: 12),
                ),
                const SizedBox(height: 12),
                SegmentedButton<SnapTargetType>(
                  segments: const [
                    ButtonSegment(
                      value: SnapTargetType.person,
                      icon: Icon(Icons.person_rounded),
                      label: Text('Person'),
                    ),
                    ButtonSegment(
                      value: SnapTargetType.object,
                      icon: Icon(Icons.inventory_2_rounded),
                      label: Text('Object'),
                    ),
                  ],
                  selected: {_target},
                  onSelectionChanged: (s) => setState(() => _target = s.first),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _distanceCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  style: GravitasTheme.monoReadout,
                  decoration: const InputDecoration(
                    labelText: 'Approx. Camera Distance (if non-LiDAR)',
                    suffixText: 'm',
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: _analyzing
                            ? null
                            : () => _captureAndMeasure(ImageSource.camera),
                        icon: const Icon(Icons.camera_alt_rounded),
                        label: const Text('Snap Photo'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _analyzing
                            ? null
                            : () => _captureAndMeasure(ImageSource.gallery),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: GravitasTheme.cyan,
                          side: const BorderSide(color: GravitasTheme.cyan),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14)),
                        ),
                        icon: const Icon(Icons.photo_library_rounded),
                        label: const Text('Gallery'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        if (_photoFile != null) ...[
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Image.file(
              _photoFile!,
              height: 200,
              width: double.infinity,
              fit: BoxFit.cover,
            ),
          ),
        ],
        if (_analyzing) ...[
          const SizedBox(height: 18),
          const Center(child: CircularProgressIndicator()),
        ],
        if (_result != null) ...[
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'ALL-IN-ONE OUTPUT',
                    style: TextStyle(
                      color: GravitasTheme.cyan,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.8,
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Text('Height',
                      style: TextStyle(
                          color: GravitasTheme.textSecondary, fontSize: 12)),
                  const SizedBox(height: 2),
                  Text(
                    _formatAllHeightUnits(_result!.heightMeters),
                    style: GravitasTheme.monoReadout.copyWith(fontSize: 17),
                  ),
                  const SizedBox(height: 10),
                  const Text('Width / Breadth',
                      style: TextStyle(
                          color: GravitasTheme.textSecondary, fontSize: 12)),
                  const SizedBox(height: 2),
                  Text(
                    '${(_result!.widthMeters * 100).toStringAsFixed(1)} cm  ·  ${(_result!.widthMeters * 39.3701).toStringAsFixed(1)} in  ·  ${_result!.widthMeters.toStringAsFixed(2)} m',
                    style: GravitasTheme.monoReadout.copyWith(
                        fontSize: 15, color: GravitasTheme.textPrimary),
                  ),
                  const SizedBox(height: 10),
                  const Text('Estimated Weight / Mass',
                      style: TextStyle(
                          color: GravitasTheme.textSecondary, fontSize: 12)),
                  const SizedBox(height: 2),
                  Text(
                    _formatAllMassUnits(_result!.massKg),
                    style: GravitasTheme.monoReadout.copyWith(
                        fontSize: 17, color: GravitasTheme.amber),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          PhysicsResultCard(
            title: _result!.methodUsed,
            modeBadge: 'AUTO SNAP',
            formattedValue: widget.appState.formatLength(
                _result!.heightMeters, _result!.sigmaHeightMeters),
            confidence: _result!.confidence,
            equationText: _result!.equation,
            rawReadings: _result!.rawDetails,
            lowConfidenceFix: _result!.calibrationNote,
            appState: widget.appState,
          ),
        ],
      ],
    );
  }
}
