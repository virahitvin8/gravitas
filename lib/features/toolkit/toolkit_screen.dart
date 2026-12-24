import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/physics/acoustics.dart';
import '../../core/physics/kinematics.dart';
import '../../core/physics/mass_mechanics.dart';
import '../../core/physics/trigonometry.dart';
import '../../core/sensors/ekf_orientation.dart';
import '../../core/sensors/sensor_hub.dart';
import '../../core/state/app_state.dart';
import '../../core/theme/gravitas_theme.dart';
import '../../core/widgets/physics_result_card.dart';

class ToolkitScreen extends StatefulWidget {
  final GravitasAppState appState;
  final SensorHub sensorHub;

  const ToolkitScreen({
    super.key,
    required this.appState,
    required this.sensorHub,
  });

  @override
  State<ToolkitScreen> createState() => _ToolkitScreenState();
}

class _ToolkitScreenState extends State<ToolkitScreen> {
  OrientationState? _ori;
  StreamSubscription<OrientationState>? _oriSub;

  // Sonar
  SonarDistanceResult? _sonarResult;
  bool _sonarBusy = false;

  // BOM
  final _wallLenCtrl = TextEditingController(text: '4.0');
  final _wallHeightCtrl = TextEditingController(text: '3.0');
  final _wallThickCtrl = TextEditingController(text: '0.20');

  // Forestry
  final _treeHeightCtrl = TextEditingController(text: '18.5');
  final _dbhCtrl = TextEditingController(text: '0.42');

  // Calibration
  bool _calibratingGyro = false;

  @override
  void initState() {
    super.initState();
    _oriSub = widget.sensorHub.orientationStream.listen((s) {
      if (mounted) setState(() => _ori = s);
    });
  }

  @override
  void dispose() {
    _oriSub?.cancel();
    _wallLenCtrl.dispose();
    _wallHeightCtrl.dispose();
    _wallThickCtrl.dispose();
    _treeHeightCtrl.dispose();
    _dbhCtrl.dispose();
    super.dispose();
  }

  Future<void> _runSonar() async {
    setState(() => _sonarBusy = true);
    try {
      final chirp = AcousticsPhysics.generateLinearChirp(sampleRateHz: 48000);
      final rec = await widget.sensorHub.emitChirpAndRecord(chirpSamples: chirp);
      if (rec.length > chirp.length + 100) {
        final res = AcousticsPhysics.detectSonarEcho(
          recordedSignal: rec,
          referenceTemplate: chirp,
          sampleRateHz: 48000,
          temperatureCelsius: widget.appState.ambientTempCelsius,
        );
        setState(() => _sonarResult = res);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Acoustic duplex hardware unavailable on this host.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _sonarBusy = false);
    }
  }

  Future<void> _calibrateGyro() async {
    setState(() => _calibratingGyro = true);
    await widget.sensorHub.calibrateGyroBias();
    widget.appState.setCalibration(gyroCal: true);
    if (mounted) setState(() => _calibratingGyro = false);
  }

  @override
  Widget build(BuildContext context) {
    final tiltDeg = (_ori?.rollDeg ?? 0.0).abs();
    final plumb = TrigonometryPhysics.plumbAndSlope(tiltDeg);

    final wl = double.tryParse(_wallLenCtrl.text) ?? 4.0;
    final wh = double.tryParse(_wallHeightCtrl.text) ?? 3.0;
    final wt = double.tryParse(_wallThickCtrl.text) ?? 0.20;
    final area = wl * wh;
    final vol = wl * wh * wt;
    final concreteMass = vol * 2400.0;

    final th = double.tryParse(_treeHeightCtrl.text) ?? 18.5;
    final dbh = double.tryParse(_dbhCtrl.text) ?? 0.42;
    final timberVol = MassMechanicsPhysics.frustumVolume(
      radiusBottomM: dbh / 2.0,
      radiusTopM: (dbh * 0.35) / 2.0,
      heightM: th,
    );
    final greenBiomassKg = timberVol * 850.0;
    final fallSafetyZoneM = th * 1.5;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        // 1. Live Plumb, Lean & Slope Gauge
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Text(
                      'Structural Plumb & Slope Gauge',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: (plumb.isPlumb
                                ? GravitasTheme.emerald
                                : GravitasTheme.cyan)
                            .withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Text(
                        plumb.isPlumb ? 'PLUMB' : 'LEANING',
                        style: TextStyle(
                          color: plumb.isPlumb
                              ? GravitasTheme.emerald
                              : GravitasTheme.cyan,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('${plumb.tiltDegrees.toStringAsFixed(2)}°',
                        style: GravitasTheme.monoReadout.copyWith(fontSize: 22)),
                    Text('${plumb.percentGrade.toStringAsFixed(1)} %',
                        style: GravitasTheme.monoReadout.copyWith(
                            fontSize: 18, color: GravitasTheme.amber)),
                    Text('${plumb.deviationMmPerMeter.toStringAsFixed(1)} mm/m',
                        style: GravitasTheme.monoReadout.copyWith(
                            fontSize: 16, color: GravitasTheme.textSecondary)),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // 2. Acoustic Echo / Sonar Rangefinder
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Acoustic Echo / Sonar Rangefinder',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Emits a 2–9 kHz chirp and runs 48 kHz matched-filter cross-correlation for wells, shafts, and walls.',
                  style: TextStyle(
                      color: GravitasTheme.textSecondary, fontSize: 12),
                ),
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  onPressed: _sonarBusy ? null : _runSonar,
                  icon: const Icon(Icons.radar_rounded),
                  label: Text(_sonarBusy ? 'Pinging...' : 'Emit Sonar Chirp'),
                ),
              ],
            ),
          ),
        ),
        if (_sonarResult != null) ...[
          const SizedBox(height: 10),
          PhysicsResultCard(
            title: 'Sonar Echo Range',
            modeBadge: 'SONAR · MATCHED FILTER',
            formattedValue: widget.appState.formatLength(
                _sonarResult!.distanceMeters, _sonarResult!.sigmaMeters),
            confidence: _sonarResult!.correlationPeak.clamp(0.0, 1.0),
            equationText: 'd = c(T) · Δt / 2',
            rawReadings: {
              'c(T)': '${_sonarResult!.speedOfSoundMs.toStringAsFixed(2)} m/s',
              'Δt': '${(_sonarResult!.echoDelaySeconds * 1000).toStringAsFixed(2)} ms',
            },
            appState: widget.appState,
          ),
        ],
        const SizedBox(height: 12),

        // 3. Construction BOM & Dead-Load Calculator
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Construction BOM & Dead-Load',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _wallLenCtrl,
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(labelText: 'Length (m)'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _wallHeightCtrl,
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(labelText: 'Height (m)'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _wallThickCtrl,
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(labelText: 'Thick (m)'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  'Area: ${area.toStringAsFixed(2)} m²  |  Concrete: ${vol.toStringAsFixed(2)} m³  |  Dead-Load: ${(concreteMass * KinematicsPhysics.standardGravity / 1000).toStringAsFixed(1)} kN',
                  style: GravitasTheme.monoReadout.copyWith(
                      fontSize: 12, color: GravitasTheme.cyan),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // 4. Tree Forestry Suite
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Tree Forestry & Fall Safety Zone',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _treeHeightCtrl,
                        onChanged: (_) => setState(() {}),
                        decoration:
                            const InputDecoration(labelText: 'Tree Height (m)'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _dbhCtrl,
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(labelText: 'DBH (m)'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  'Timber Vol: ${timberVol.toStringAsFixed(2)} m³  |  Green Biomass: ${greenBiomassKg.round()} kg\nSafety Drop Radius (1.5×H): ${fallSafetyZoneM.toStringAsFixed(1)} m',
                  style: GravitasTheme.monoReadout.copyWith(
                      fontSize: 12, color: GravitasTheme.emerald),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // 5. Interactive Calibration Wizard
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Calibration Wizard',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: _calibratingGyro ? null : _calibrateGyro,
                        icon: const Icon(Icons.explore_rounded),
                        label: Text(_calibratingGyro
                            ? 'Sampling Bias...'
                            : (widget.appState.gyroCalibrated
                                ? 'Gyro Bias Locked ✓'
                                : 'Zero Gyro Bias')),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  'Eye Height: ${widget.appState.eyeHeightMeters.toStringAsFixed(2)} m  |  Ambient Temp: ${widget.appState.ambientTempCelsius.toStringAsFixed(1)} °C',
                  style: const TextStyle(
                      color: GravitasTheme.textSecondary, fontSize: 12),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
