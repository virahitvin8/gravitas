import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/physics/barometry.dart';
import '../../core/physics/trigonometry.dart';
import '../../core/sensors/ar_depth_bridge.dart';
import '../../core/sensors/ekf_orientation.dart';
import '../../core/sensors/sensor_hub.dart';
import '../../core/state/app_state.dart';
import '../../core/theme/gravitas_theme.dart';
import '../../core/widgets/physics_result_card.dart';

enum HeightMode { a1ArPin, a2Clinometer, a3Barometer, a4Solar }

class HeightScreen extends StatefulWidget {
  final GravitasAppState appState;
  final SensorHub sensorHub;
  final ArDepthBridge arBridge;

  const HeightScreen({
    super.key,
    required this.appState,
    required this.sensorHub,
    required this.arBridge,
  });

  @override
  State<HeightScreen> createState() => _HeightScreenState();
}

class _HeightScreenState extends State<HeightScreen> {
  HeightMode _mode = HeightMode.a1ArPin;
  OrientationState? _orientation;
  double? _pressureHpa;
  StreamSubscription<OrientationState>? _oriSub;
  StreamSubscription<double>? _baroSub;

  // Mode A1: AR Depth + Pin-to-Measure
  Offset _topPin = const Offset(0.5, 0.22);
  Offset _bottomPin = const Offset(0.5, 0.78);
  String? _arStatusMsg;
  double? _arHeightM;
  double? _arWidthM;
  double? _arSigmaM;
  double _arConfidence = 0.0;

  // Mode A2: Clinometer & Two-Station Theodolite
  double? _basePitchDeg;
  double? _topPitchDeg;
  double? _farAngleDeg;
  double? _nearAngleDeg;
  bool _twoStation = false;
  final _baselineCtrl = TextEditingController(text: '10.0');
  TrigHeightResult? _trigResult;

  // Mode A3: Barometer
  double? _p1Hpa;
  double? _p2Hpa;
  BarometricHeightResult? _baroResult;

  // Mode A4: Solar Shadow
  final _shadowCtrl = TextEditingController(text: '12.5');
  TrigHeightResult? _solarResult;

  @override
  void initState() {
    super.initState();
    _oriSub = widget.sensorHub.orientationStream.listen((s) {
      if (mounted) setState(() => _orientation = s);
    });
    _baroSub = widget.sensorHub.smoothedPressureHpaStream.listen((p) {
      if (mounted) setState(() => _pressureHpa = p);
    });
  }

  @override
  void dispose() {
    _oriSub?.cancel();
    _baroSub?.cancel();
    _baselineCtrl.dispose();
    _shadowCtrl.dispose();
    super.dispose();
  }

  Future<void> _captureArPinHeight() async {
    final caps = await widget.arBridge.checkCapabilities();
    if (!caps.arSupported) {
      setState(() {
        _arStatusMsg =
            'ARCore/ARKit unavailable on this device. Switch to Clinometer / Theodolite (100% IMU + Camera) or Barometer.';
        _arConfidence = 0.0;
      });
      return;
    }
    final frame = await widget.arBridge.captureDepthFrame();
    if (frame == null) {
      setState(() {
        _arStatusMsg =
            'Move phone 15 cm laterally to initialize AR depth parallax.';
        _arConfidence = 0.0;
      });
      return;
    }
    final ratio = frame.validConfidenceRatio(minConfidence: 190);
    if (ratio < 0.25) {
      setState(() {
        _arStatusMsg =
            'Low depth confidence (${(ratio * 100).round()}%). Improve lighting or avoid reflective glass.';
        _arConfidence = ratio;
      });
      return;
    }
    final topPt = frame.backProjectPixel(
      (_topPin.dx * frame.depthWidth).round().clamp(0, frame.depthWidth - 1),
      (_topPin.dy * frame.depthHeight).round().clamp(0, frame.depthHeight - 1),
    );
    final botPt = frame.backProjectPixel(
      (_bottomPin.dx * frame.depthWidth).round().clamp(0, frame.depthWidth - 1),
      (_bottomPin.dy * frame.depthHeight).round().clamp(0, frame.depthHeight - 1),
    );
    if (topPt == null || botPt == null) {
      setState(() {
        _arStatusMsg =
            'Pinned points failed confidence gate (<190/255). Drag pins onto solid surface.';
        _arConfidence = ratio;
      });
      return;
    }
    final gVec = _orientation?.gravityUnitVector ?? [0.0, 1.0, 0.0];
    final h = ArDepthFrame.gravityAlignedHeight(
      pTop: topPt,
      pBottom: botPt,
      gravityUnitVector: gVec,
    );
    final leftPt = frame.backProjectPixel(
      (frame.depthWidth * 0.35).round(),
      (frame.depthHeight * 0.5).round(),
    );
    final rightPt = frame.backProjectPixel(
      (frame.depthWidth * 0.65).round(),
      (frame.depthHeight * 0.5).round(),
    );
    setState(() {
      _arHeightM = h;
      _arWidthM = (leftPt != null && rightPt != null)
          ? ArDepthFrame.distance3D(leftPt, rightPt)
          : null;
      _arSigmaM = 0.015 + 0.01 * h;
      _arConfidence = ratio;
      _arStatusMsg = null;
    });
  }

  void _computeTrig() {
    try {
      final TrigHeightResult res;
      if (_twoStation) {
        final d = double.tryParse(_baselineCtrl.text.trim()) ?? 10.0;
        res = TrigonometryPhysics.twoStationTheodolite(
          farAngleDeg: _farAngleDeg ?? 0,
          nearAngleDeg: _nearAngleDeg ?? 0,
          baselineMeters: d,
          eyeHeightMeters: widget.appState.eyeHeightMeters,
        );
      } else {
        res = TrigonometryPhysics.singleStationClinometer(
          basePitchDeg: _basePitchDeg ?? -10,
          topPitchDeg: _topPitchDeg ?? 35,
          eyeHeightMeters: widget.appState.eyeHeightMeters,
        );
      }
      setState(() => _trigResult = res);
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    }
  }

  void _computeBaro() {
    if (_p1Hpa == null || _p2Hpa == null) return;
    final env = widget.sensorHub.environment;
    final res = BarometryPhysics.differentialHeight(
      p1Hpa: _p1Hpa!,
      p2Hpa: _p2Hpa!,
      temperatureCelsius: widget.appState.ambientTempCelsius,
      latitudeDeg: env.latitudeDeg,
      baseAltitudeMeters: env.altitudeMeters,
    );
    setState(() => _baroResult = res);
  }

  Future<void> _computeSolar() async {
    final len = double.tryParse(_shadowCtrl.text.trim());
    if (len == null || len <= 0) return;
    final env = await widget.sensorHub.refreshLocation();
    final elev = TrigonometryPhysics.solarElevationDegrees(
      utcTime: DateTime.now().toUtc(),
      latitudeDeg: env.latitudeDeg,
      longitudeDeg: env.longitudeDeg,
    );
    if (elev <= 2.0) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Solar elevation is ${elev.toStringAsFixed(1)}°. Sun must be > 2° above horizon.',
            ),
          ),
        );
      }
      return;
    }
    final res = TrigonometryPhysics.solarShadowHeight(
      shadowLengthMeters: len,
      sigmaShadowMeters: 0.05,
      solarElevationDeg: elev,
    );
    setState(() => _solarResult = res);
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        _buildModeSelector(),
        const SizedBox(height: 16),
        if (_mode == HeightMode.a1ArPin) _buildArPinPanel(),
        if (_mode == HeightMode.a2Clinometer) _buildClinometerPanel(),
        if (_mode == HeightMode.a3Barometer) _buildBarometerPanel(),
        if (_mode == HeightMode.a4Solar) _buildSolarPanel(),
      ],
    );
  }

  Widget _buildModeSelector() {
    const items = [
      (HeightMode.a1ArPin, 'AR Pin & Depth', Icons.push_pin_rounded),
      (HeightMode.a2Clinometer, 'Theodolite', Icons.architecture_rounded),
      (HeightMode.a3Barometer, 'Barometer', Icons.speed_rounded),
      (HeightMode.a4Solar, 'Solar Shadow', Icons.wb_sunny_rounded),
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: items.map((item) {
          final selected = _mode == item.$1;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              selected: selected,
              label: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(item.$3,
                      size: 16,
                      color: selected
                          ? GravitasTheme.voidBg
                          : GravitasTheme.textSecondary),
                  const SizedBox(width: 6),
                  Text(item.$2),
                ],
              ),
              selectedColor: GravitasTheme.cyan,
              backgroundColor: GravitasTheme.card,
              labelStyle: TextStyle(
                color: selected
                    ? GravitasTheme.voidBg
                    : GravitasTheme.textPrimary,
                fontWeight: FontWeight.w700,
                fontSize: 12,
              ),
              side: BorderSide(
                color: selected ? GravitasTheme.cyan : GravitasTheme.border,
              ),
              onSelected: (_) => setState(() => _mode = item.$1),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildArPinPanel() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'AR Pin-to-Measure (Height & Width)',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Drag the top & bottom pins onto any person, object, or wall. Uses 16-bit ARCore/LiDAR depth + IMU gravity vector ĝ — zero physical props.',
                  style: TextStyle(
                      color: GravitasTheme.textSecondary, fontSize: 12),
                ),
                const SizedBox(height: 12),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final w = constraints.maxWidth;
                    const h = 210.0;
                    return GestureDetector(
                      onPanUpdate: (d) {
                        final nx = (d.localPosition.dx / w).clamp(0.08, 0.92);
                        final ny = (d.localPosition.dy / h).clamp(0.08, 0.92);
                        setState(() {
                          if ((ny - _topPin.dy).abs() <
                              (ny - _bottomPin.dy).abs()) {
                            _topPin = Offset(nx, ny);
                          } else {
                            _bottomPin = Offset(nx, ny);
                          }
                        });
                      },
                      child: Container(
                        width: w,
                        height: h,
                        decoration: BoxDecoration(
                          color: GravitasTheme.voidBg,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: GravitasTheme.border),
                        ),
                        child: CustomPaint(
                          painter: _PinOverlayPainter(
                            topPin: _topPin,
                            bottomPin: _bottomPin,
                          ),
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  onPressed: _captureArPinHeight,
                  icon: const Icon(Icons.camera_rounded),
                  label: const Text('Measure Pinned Span'),
                ),
              ],
            ),
          ),
        ),
        if (_arHeightM != null || _arStatusMsg != null) ...[
          const SizedBox(height: 12),
          PhysicsResultCard(
            title: 'AR Gravity-Aligned Height',
            modeBadge: 'AR DEPTH + AI PIN',
            formattedValue: _arHeightM != null
                ? widget.appState.formatLength(_arHeightM!, _arSigmaM ?? 0.02)
                : 'Needs AR / Fallback',
            confidence: _arConfidence,
            equationText: r'H = |(P_top - P_bottom) · g_hat|',
            rawReadings: {
              'Top Pin':
                  '(${_topPin.dx.toStringAsFixed(2)}, ${_topPin.dy.toStringAsFixed(2)})',
              'Bottom Pin':
                  '(${_bottomPin.dx.toStringAsFixed(2)}, ${_bottomPin.dy.toStringAsFixed(2)})',
              if (_arWidthM != null)
                'Span Width': '${_arWidthM!.toStringAsFixed(3)} m',
              'Confidence Gate': '>= 190 / 255',
            },
            lowConfidenceFix: _arStatusMsg,
            appState: widget.appState,
          ),
        ],
      ],
    );
  }

  Widget _buildClinometerPanel() {
    final pitch = _orientation?.pitchDeg ?? 0.0;
    final locked = _orientation?.isGyroLocked ?? false;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Clinometer & 2-Station Theodolite',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w700),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: (locked
                                ? GravitasTheme.emerald
                                : GravitasTheme.amber)
                            .withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        locked ? 'GYRO LOCKED' : 'HOLD STEADY',
                        style: TextStyle(
                          color: locked
                              ? GravitasTheme.emerald
                              : GravitasTheme.amber,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Center(
                  child: Text(
                    '${pitch.toStringAsFixed(2)}°',
                    style: GravitasTheme.monoReadout.copyWith(
                      fontSize: 34,
                      color: GravitasTheme.cyan,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Two-Station Baseline Mode',
                      style: TextStyle(fontSize: 13)),
                  subtitle: const Text(
                      'Measure tall trees/buildings from 2 points without reaching base',
                      style: TextStyle(
                          fontSize: 11, color: GravitasTheme.textSecondary)),
                  value: _twoStation,
                  activeThumbColor: GravitasTheme.cyan,
                  onChanged: (v) => setState(() => _twoStation = v),
                ),
                if (_twoStation) ...[
                  TextField(
                    controller: _baselineCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    style: GravitasTheme.monoReadout,
                    decoration: const InputDecoration(
                      labelText: 'Walking Baseline Δd (meters)',
                      suffixText: 'm',
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () =>
                              setState(() => _farAngleDeg = pitch),
                          child: Text(_farAngleDeg == null
                              ? 'Pin Far θ₁'
                              : 'θ₁: ${_farAngleDeg!.toStringAsFixed(1)}°'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () =>
                              setState(() => _nearAngleDeg = pitch),
                          child: Text(_nearAngleDeg == null
                              ? 'Pin Near θ₂'
                              : 'θ₂: ${_nearAngleDeg!.toStringAsFixed(1)}°'),
                        ),
                      ),
                    ],
                  ),
                ] else ...[
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () =>
                              setState(() => _basePitchDeg = pitch),
                          child: Text(_basePitchDeg == null
                              ? 'Pin Base θb'
                              : 'Base: ${_basePitchDeg!.toStringAsFixed(1)}°'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () =>
                              setState(() => _topPitchDeg = pitch),
                          child: Text(_topPitchDeg == null
                              ? 'Pin Top θt'
                              : 'Top: ${_topPitchDeg!.toStringAsFixed(1)}°'),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                ElevatedButton(
                  onPressed: _computeTrig,
                  child: const Text('Compute Height'),
                ),
              ],
            ),
          ),
        ),
        if (_trigResult != null) ...[
          const SizedBox(height: 12),
          PhysicsResultCard(
            title: _trigResult!.methodLabel,
            modeBadge: 'EKF TRIGONOMETRY',
            formattedValue: widget.appState.formatLength(
                _trigResult!.heightMeters, _trigResult!.sigmaMeters),
            confidence: locked ? 0.94 : 0.78,
            equationText: _trigResult!.equationLatex,
            rawReadings: {
              'Ground Distance d':
                  '${_trigResult!.groundDistanceMeters.toStringAsFixed(2)} m',
              'Eye Height':
                  '${widget.appState.eyeHeightMeters.toStringAsFixed(2)} m',
            },
            appState: widget.appState,
            onSave: () => widget.appState.addRecord(
              MeasurementRecord(
                id: DateTime.now().microsecondsSinceEpoch.toString(),
                timestamp: DateTime.now(),
                category: 'height',
                mode: _trigResult!.methodLabel,
                valueSi: _trigResult!.heightMeters,
                sigmaSi: _trigResult!.sigmaMeters,
                siUnit: 'm',
                confidence: locked ? 0.94 : 0.78,
                equation: _trigResult!.equationLatex,
                rawInputs: {
                  'd': _trigResult!.groundDistanceMeters.toStringAsFixed(2),
                },
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildBarometerPanel() {
    final hasBaro = widget.sensorHub.hasBarometer && _pressureHpa != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Barometric Differential Altimeter',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Text(
                  hasBaro
                      ? '2s Low-Pass Pressure: ${_pressureHpa!.toStringAsFixed(3)} hPa'
                      : 'Hardware barometer stream unavailable on this device.',
                  style: GravitasTheme.monoReadout.copyWith(
                    fontSize: 14,
                    color: hasBaro ? GravitasTheme.cyan : GravitasTheme.coral,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: hasBaro
                            ? () => setState(() => _p1Hpa = _pressureHpa)
                            : null,
                        child: Text(_p1Hpa == null
                            ? 'Pin Base P₁'
                            : 'P₁: ${_p1Hpa!.toStringAsFixed(2)}'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: hasBaro
                            ? () => setState(() => _p2Hpa = _pressureHpa)
                            : null,
                        child: Text(_p2Hpa == null
                            ? 'Pin Top P₂'
                            : 'P₂: ${_p2Hpa!.toStringAsFixed(2)}'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ElevatedButton(
                  onPressed: (_p1Hpa != null && _p2Hpa != null)
                      ? _computeBaro
                      : null,
                  child: const Text('Compute Hypsometric ΔH'),
                ),
              ],
            ),
          ),
        ),
        if (_baroResult != null) ...[
          const SizedBox(height: 12),
          PhysicsResultCard(
            title: 'Barometric Elevation Gain',
            modeBadge: 'HYPSOMETRIC',
            formattedValue: widget.appState.formatLength(
                _baroResult!.deltaHeightMeters, _baroResult!.sigmaMeters),
            confidence: 0.89,
            equationText: _baroResult!.equationLatex,
            rawReadings: {
              'P₁ (Base)': '${_p1Hpa!.toStringAsFixed(3)} hPa',
              'P₂ (Top)': '${_p2Hpa!.toStringAsFixed(3)} hPa',
              'Temp T': '${widget.appState.ambientTempCelsius} °C',
            },
            appState: widget.appState,
          ),
        ],
      ],
    );
  }

  Widget _buildSolarPanel() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Solar Shadow Ephemeris',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Computes exact NOAA solar elevation α from GPS + UTC time, then solves H = L · tan(α).',
                  style: TextStyle(
                      color: GravitasTheme.textSecondary, fontSize: 12),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _shadowCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  style: GravitasTheme.monoReadout,
                  decoration: const InputDecoration(
                    labelText: 'Shadow Length L (meters)',
                    suffixText: 'm',
                  ),
                ),
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  onPressed: _computeSolar,
                  icon: const Icon(Icons.wb_sunny_outlined),
                  label: const Text('Solve via NOAA Ephemeris'),
                ),
              ],
            ),
          ),
        ),
        if (_solarResult != null) ...[
          const SizedBox(height: 12),
          PhysicsResultCard(
            title: 'Solar Shadow Height',
            modeBadge: 'NOAA EPHEMERIS',
            formattedValue: widget.appState.formatLength(
                _solarResult!.heightMeters, _solarResult!.sigmaMeters),
            confidence: 0.90,
            equationText: _solarResult!.equationLatex,
            rawReadings: {
              'Shadow Length L':
                  '${_solarResult!.groundDistanceMeters.toStringAsFixed(2)} m',
            },
            appState: widget.appState,
          ),
        ],
      ],
    );
  }
}

class _PinOverlayPainter extends CustomPainter {
  final Offset topPin;
  final Offset bottomPin;

  _PinOverlayPainter({required this.topPin, required this.bottomPin});

  @override
  void paint(Canvas canvas, Size size) {
    final p1 = Offset(topPin.dx * size.width, topPin.dy * size.height);
    final p2 = Offset(bottomPin.dx * size.width, bottomPin.dy * size.height);

    final gridPaint = Paint()
      ..color = GravitasTheme.border.withValues(alpha: 0.4)
      ..strokeWidth = 1;
    for (int i = 1; i < 4; i++) {
      final y = size.height * i / 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
      final x = size.width * i / 4;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }

    final linePaint = Paint()
      ..color = GravitasTheme.cyan
      ..strokeWidth = 2.5;
    canvas.drawLine(p1, p2, linePaint);

    final pinPaint = Paint()..color = GravitasTheme.amber;
    canvas.drawCircle(p1, 9, pinPaint);
    canvas.drawCircle(p2, 9, Paint()..color = GravitasTheme.emerald);
  }

  @override
  bool shouldRepaint(covariant _PinOverlayPainter oldDelegate) =>
      oldDelegate.topPin != topPin || oldDelegate.bottomPin != bottomPin;
}
