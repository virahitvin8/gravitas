import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'ekf_orientation.dart';

/// Snapshot of current environmental and GPS state for physics corrections.
class EnvironmentSnapshot {
  final double latitudeDeg;
  final double longitudeDeg;
  final double altitudeMeters;
  final double? pressureHpa;
  final double temperatureCelsius;
  final bool hasBarometer;

  const EnvironmentSnapshot({
    this.latitudeDeg = 0.0,
    this.longitudeDeg = 0.0,
    this.altitudeMeters = 0.0,
    this.pressureHpa,
    this.temperatureCelsius = 20.0,
    this.hasBarometer = false,
  });
}

/// Unified manager for IMU (EKF fused), Barometer (2-second low-pass window),
/// GPS coordinates, and native 48 kHz PCM audio capture/playback.
class SensorHub {
  static const MethodChannel _audioChannel =
      MethodChannel('com.gravitas.measure/audio_dsp');

  final EkfOrientationFilter _ekf = EkfOrientationFilter();
  final StreamController<OrientationState> _orientationController =
      StreamController<OrientationState>.broadcast();
  final StreamController<double> _barometerController =
      StreamController<double>.broadcast();

  StreamSubscription<AccelerometerEvent>? _accelSub;
  StreamSubscription<GyroscopeEvent>? _gyroSub;
  StreamSubscription<BarometerEvent>? _baroSub;

  double _ax = 0, _ay = 9.81, _az = 0;
  double _gx = 0, _gy = 0, _gz = 0;
  DateTime? _lastImuTime;

  final List<({DateTime time, double hpa})> _baroWindow = [];
  double? _filteredPressureHpa;
  bool _hasBarometer = false;

  double _latitudeDeg = 0.0;
  double _longitudeDeg = 0.0;
  double _altitudeMeters = 0.0;
  double temperatureCelsius = 20.0;

  Stream<OrientationState> get orientationStream => _orientationController.stream;
  Stream<double> get smoothedPressureHpaStream => _barometerController.stream;
  double? get smoothedPressureHpa => _filteredPressureHpa;
  bool get hasBarometer => _hasBarometer;

  EnvironmentSnapshot get environment => EnvironmentSnapshot(
        latitudeDeg: _latitudeDeg,
        longitudeDeg: _longitudeDeg,
        altitudeMeters: _altitudeMeters,
        pressureHpa: _filteredPressureHpa,
        temperatureCelsius: temperatureCelsius,
        hasBarometer: _hasBarometer,
      );

  Future<void> startImuAndBarometer() async {
    await stopImuAndBarometer();

    _accelSub = accelerometerEventStream(
      samplingPeriod: SensorInterval.gameInterval,
    ).listen((e) {
      _ax = e.x;
      _ay = e.y;
      _az = e.z;
      _stepEkf(e.timestamp);
    });

    _gyroSub = gyroscopeEventStream(
      samplingPeriod: SensorInterval.gameInterval,
    ).listen((e) {
      _gx = e.x;
      _gy = e.y;
      _gz = e.z;
    });

    _baroSub = barometerEventStream(
      samplingPeriod: SensorInterval.normalInterval,
    ).listen(
      (e) {
        _hasBarometer = true;
        final now = DateTime.now();
        _baroWindow.add((time: now, hpa: e.pressure));
        _baroWindow.removeWhere(
          (item) => now.difference(item.time).inMilliseconds > 2000,
        );
        double sum = 0;
        for (final item in _baroWindow) {
          sum += item.hpa;
        }
        _filteredPressureHpa = sum / _baroWindow.length;
        _barometerController.add(_filteredPressureHpa!);
      },
      onError: (_) {
        _hasBarometer = false;
      },
    );
  }

  void _stepEkf(DateTime timestamp) {
    final dt = _lastImuTime == null
        ? 0.02
        : timestamp.difference(_lastImuTime!).inMicroseconds / 1e6;
    _lastImuTime = timestamp;
    final state = _ekf.update(
      ax: _ax,
      ay: _ay,
      az: _az,
      gx: _gx,
      gy: _gy,
      gz: _gz,
      dtSeconds: dt > 0 ? dt : 0.02,
    );
    _orientationController.add(state);
  }

  /// Calibrates gyro bias by averaging stationary readings over [duration].
  Future<List<double>> calibrateGyroBias({
    Duration duration = const Duration(milliseconds: 1200),
  }) async {
    final samples = <List<double>>[];
    final sub = gyroscopeEventStream().listen((e) {
      samples.add([e.x, e.y, e.z]);
    });
    await Future<void>.delayed(duration);
    await sub.cancel();
    if (samples.isEmpty) return [0, 0, 0];

    double sx = 0, sy = 0, sz = 0;
    for (final s in samples) {
      sx += s[0];
      sy += s[1];
      sz += s[2];
    }
    final bx = sx / samples.length;
    final by = sy / samples.length;
    final bz = sz / samples.length;
    _ekf.setGyroBias(bx, by, bz);
    return [bx, by, bz];
  }

  /// Refreshes GPS latitude/longitude/altitude for WGS84 gravity & solar ephemeris.
  Future<EnvironmentSnapshot> refreshLocation() async {
    try {
      final perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        await Geolocator.requestPermission();
      }
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 6),
        ),
      );
      _latitudeDeg = pos.latitude;
      _longitudeDeg = pos.longitude;
      _altitudeMeters = pos.altitude;
    } catch (_) {
      // Retain last known coordinates without fabricating fake readings
    }
    return environment;
  }

  /// Captures [durationSeconds] of raw 48 kHz mono PCM audio from native AudioRecord/AVAudioEngine.
  Future<List<double>> recordPcm48kHz({double durationSeconds = 3.0}) async {
    final raw = await _audioChannel.invokeMethod<List<dynamic>>(
      'recordPcm',
      {'durationMs': (durationSeconds * 1000).round(), 'sampleRate': 48000},
    );
    if (raw == null) return const [];
    return raw.map((e) => (e as num).toDouble()).toList(growable: false);
  }

  /// Emits a chirp and records echo simultaneously via native low-latency audio duplex.
  Future<List<double>> emitChirpAndRecord({
    required List<double> chirpSamples,
    int sampleRate = 48000,
    int recordMs = 400,
  }) async {
    final raw = await _audioChannel.invokeMethod<List<dynamic>>(
      'emitChirpAndRecord',
      {
        'chirp': chirpSamples,
        'sampleRate': sampleRate,
        'recordMs': recordMs,
      },
    );
    if (raw == null) return const [];
    return raw.map((e) => (e as num).toDouble()).toList(growable: false);
  }

  /// Computes raw accelerometer magnitude |a| for phone-assisted drop gate.
  double currentAccelMagnitude() => math.sqrt(_ax * _ax + _ay * _ay + _az * _az);

  Future<void> stopImuAndBarometer() async {
    await _accelSub?.cancel();
    await _gyroSub?.cancel();
    await _baroSub?.cancel();
    _accelSub = null;
    _gyroSub = null;
    _baroSub = null;
  }

  void dispose() {
    stopImuAndBarometer();
    _orientationController.close();
    _barometerController.close();
  }
}
