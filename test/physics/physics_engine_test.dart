import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:gravitas/core/physics/kinematics.dart';
import 'package:gravitas/core/physics/trigonometry.dart';
import 'package:gravitas/core/physics/barometry.dart';
import 'package:gravitas/core/physics/acoustics.dart';
import 'package:gravitas/core/physics/mass_mechanics.dart';
import 'package:gravitas/core/physics/uncertainty.dart';
import 'package:gravitas/core/physics/material_db.dart';

void main() {
  group('Kinematics & WGS84 Gravity', () {
    test('WGS84 gravity increases from equator to poles and decreases with altitude', () {
      final gEquator = KinematicsPhysics.localGravity(latitudeDeg: 0, altitudeMeters: 0);
      final gMid = KinematicsPhysics.localGravity(latitudeDeg: 45, altitudeMeters: 0);
      final gPole = KinematicsPhysics.localGravity(latitudeDeg: 90, altitudeMeters: 0);
      final gHigh = KinematicsPhysics.localGravity(latitudeDeg: 45, altitudeMeters: 2000);

      expect(gEquator, closeTo(9.7803, 1e-4));
      expect(gPole, closeTo(9.8322, 1e-4));
      expect(gMid, greaterThan(gEquator));
      expect(gPole, greaterThan(gMid));
      expect(gHigh, lessThan(gMid));
    });

    test('Free-fall vacuum vs air drag: drag reduces fallen distance for same time', () {
      const t = 2.5;
      const g = 9.80665;
      final hVac = KinematicsPhysics.freeFallVacuum(t, g);
      final hDrag = KinematicsPhysics.freeFallWithDrag(
        timeSeconds: t,
        gravity: g,
        massKg: 0.02,
        dragCoefficient: 0.47,
        crossSectionAreaM2: 0.001,
      );
      expect(hVac, closeTo(30.6458, 1e-3));
      expect(hDrag, lessThan(hVac));
      expect(hDrag, greaterThan(15.0));
    });

    test('Acoustic drop height iterative sound-travel delay correction', () {
      // Suppose true H = 20.0 m at T = 20C (c = 343.42 m/s), g = 9.80665
      const trueH = 20.0;
      const g = 9.80665;
      final c = KinematicsPhysics.speedOfSound(20.0);
      final tFall = math.sqrt(2.0 * trueH / g);
      final tObs = tFall + trueH / c;

      final res = KinematicsPhysics.solveAcousticDropHeight(
        observedTimeSeconds: tObs,
        sigmaTimeSeconds: 0.002,
        latitudeDeg: 45.0,
        altitudeMeters: 0.0,
        temperatureCelsius: 20.0,
        includeAcousticDelay: true,
      );
      expect(res.heightMeters, closeTo(trueH, 0.03));
      expect(res.soundTravelDelaySeconds, closeTo(trueH / c, 0.001));
      expect(res.sigmaMeters, greaterThan(0.0));
    });

    test('Pendulum local gravity recovery', () {
      const trueG = 9.81;
      const l = 1.0;
      final t = 2.0 * math.pi * math.sqrt(l / trueG);
      final res = KinematicsPhysics.pendulumGravity(
        lengthMeters: l,
        sigmaLengthMeters: 0.002,
        periodSeconds: t,
        sigmaPeriodSeconds: 0.003,
      );
      expect(res.gravityMs2, closeTo(trueG, 1e-4));
      expect(res.sigmaMs2, greaterThan(0.0));
    });
  });

  group('Trigonometry, Theodolite & Solar Ephemeris', () {
    test('Two-station theodolite invariance across eye heights and baselines', () {
      const trueH = 42.0;
      for (final hEye in [1.50, 1.75]) {
        for (final deltaD in [10.0, 20.0]) {
          const dNear = 25.0;
          final dFar = dNear + deltaD;
          final theta1 = math.atan((trueH - hEye) / dFar) * 180.0 / math.pi;
          final theta2 = math.atan((trueH - hEye) / dNear) * 180.0 / math.pi;

          final res = TrigonometryPhysics.twoStationTheodolite(
            farAngleDeg: theta1,
            nearAngleDeg: theta2,
            baselineMeters: deltaD,
            eyeHeightMeters: hEye,
          );
          expect(res.heightMeters, closeTo(trueH, 1e-6));
          expect(res.groundDistanceMeters, closeTo(dNear, 1e-6));
        }
      }
    });

    test('Single-station clinometer recovers height from eye-height ground angle', () {
      const hEye = 1.65;
      const d = 18.0;
      const trueH = 14.5;
      final baseDeg = -math.atan(hEye / d) * 180.0 / math.pi;
      final topDeg = math.atan((trueH - hEye) / d) * 180.0 / math.pi;

      final res = TrigonometryPhysics.singleStationClinometer(
        basePitchDeg: baseDeg,
        topPitchDeg: topDeg,
        eyeHeightMeters: hEye,
      );
      expect(res.groundDistanceMeters, closeTo(d, 1e-6));
      expect(res.heightMeters, closeTo(trueH, 1e-6));
    });

    test('Solar ephemeris & shadow height calculation', () {
      // Equinox solar noon at equator -> high solar elevation
      final elev = TrigonometryPhysics.solarElevationDegrees(
        utcTime: DateTime.utc(2026, 3, 20, 12, 0, 0),
        latitudeDeg: 0.0,
        longitudeDeg: 0.0,
      );
      expect(elev, greaterThan(80.0));

      final shadowRes = TrigonometryPhysics.solarShadowHeight(
        shadowLengthMeters: 10.0,
        sigmaShadowMeters: 0.05,
        solarElevationDeg: 45.0,
      );
      expect(shadowRes.heightMeters, closeTo(10.0, 1e-6));
    });

    test('Plumb/slope and critical tipping angle', () {
      final plumb = TrigonometryPhysics.plumbAndSlope(0.0);
      expect(plumb.isPlumb, isTrue);
      expect(plumb.percentGrade, closeTo(0.0, 1e-6));

      final slope45 = TrigonometryPhysics.plumbAndSlope(45.0);
      expect(slope45.percentGrade, closeTo(100.0, 1e-4));
      expect(slope45.deviationMmPerMeter, closeTo(1000.0, 1e-3));

      final crit = TrigonometryPhysics.criticalTippingAngleDeg(
        baseWidthMeters: 1.0,
        comHeightMeters: 0.5,
      );
      expect(crit, closeTo(45.0, 1e-6));
    });
  });

  group('Barometry', () {
    test('Hypsometric barometer height across standard atmospheric pressures', () {
      // Standard ISA: P1 = 1013.25 hPa at sea level, P2 = 954.61 hPa at ~500 m (15C)
      final res = BarometryPhysics.differentialHeight(
        p1Hpa: 1013.25,
        p2Hpa: 954.61,
        temperatureCelsius: 15.0,
        latitudeDeg: 45.0,
      );
      expect(res.deltaHeightMeters, closeTo(500.0, 4.0));
      expect(res.sigmaMeters, greaterThan(0.1));
    });
  });

  group('Acoustics DSP & Sonar', () {
    test('Matched-filter sonar echo detects exact round-trip delay', () {
      const fs = 48000;
      const tempC = 20.0;
      final c = KinematicsPhysics.speedOfSound(tempC);
      const trueDist = 6.5;
      final delaySamples = ((2.0 * trueDist / c) * fs).round();

      final chirp = AcousticsPhysics.generateLinearChirp(sampleRateHz: fs);
      final buffer = List<double>.filled(fs, 0.0);
      for (int i = 0; i < chirp.length; i++) {
        buffer[delaySamples + i] += chirp[i] * 0.6;
      }

      final res = AcousticsPhysics.detectSonarEcho(
        recordedSignal: buffer,
        referenceTemplate: chirp,
        sampleRateHz: fs,
        temperatureCelsius: tempC,
      );
      expect(res.distanceMeters, closeTo(trueDist, 0.02));
      expect(res.correlationPeak, greaterThan(0.9));
    });

    test('FFT dominant frequency & Doppler shift speed', () {
      const fs = 48000;
      const targetFreq = 1250.0;
      final samples = List<double>.generate(
        4096,
        (i) => math.sin(2.0 * math.pi * targetFreq * i / fs),
      );
      final detected = AcousticsPhysics.dominantFrequencyHz(
        samples: samples,
        sampleRateHz: fs,
      );
      expect(detected, closeTo(targetFreq, 1.5));

      final doppler = AcousticsPhysics.dopplerSpeed(
        approachFreqHz: 520.0,
        recedeFreqHz: 480.0,
        temperatureCelsius: 20.0,
      );
      // v = 343.42 * (40 / 1000) = 13.7368 m/s
      expect(doppler.speedMs, closeTo(13.7368, 0.02));
    });
  });

  group('Mass Mechanics & Uncertainty Propagation', () {
    test('Oscillation mass cancellation is independent of spring constant k', () {
      const mEff = 0.040;
      const mRef = 0.200;
      const mTrue = 0.350;

      for (final k in [25.0, 120.0, 480.0]) {
        final t0 = 2.0 * math.pi * math.sqrt(mEff / k);
        final tRef = 2.0 * math.pi * math.sqrt((mEff + mRef) / k);
        final tx = 2.0 * math.pi * math.sqrt((mEff + mTrue) / k);

        final res = MassMechanicsPhysics.oscillationMass(
          referenceMassKg: mRef,
          sigmaReferenceMassKg: 0.002,
          unloadedPeriodS: t0,
          referencePeriodS: tRef,
          unknownPeriodS: tx,
        );
        expect(res.massKg, closeTo(mTrue, 1e-6));
      }
    });

    test('Optical lever torque balance', () {
      final res = MassMechanicsPhysics.leverTorqueMass(
        referenceMassKg: 0.200,
        sigmaReferenceMassKg: 0.002,
        referenceArmMeters: 0.24,
        unknownArmMeters: 0.08,
      );
      expect(res.massKg, closeTo(0.600, 1e-6));
    });

    test('Analytical uncertainty matches Monte Carlo for non-linear drop height', () {
      double fn(List<double> x) => 0.5 * x[0] * x[1] * x[1];
      final inputs = [9.80665, 1.2];
      final sigmas = [0.005, 0.01];
      final analytical = UncertaintyPropagation.propagateAnalytical(
        inputs: inputs,
        sigmas: sigmas,
        fn: fn,
      );
      final mc = UncertaintyPropagation.propagateMonteCarlo(
        inputs: inputs,
        sigmas: sigmas,
        fn: fn,
        samples: 5000,
      );
      expect(analytical, closeTo(mc.sigma, 0.01));
    });

    test('Material database JSON parses cleanly', () {
      const sample = '''
      {
        "materials": [
          {"id": "steel", "name": "Steel", "category": "metal", "rho_min": 7750, "rho_typ": 7850, "rho_max": 7950, "default_fill": 1.0, "notes": "test"}
        ],
        "reference_masses_kg": [
          {"id": "q", "name": "Quarter", "mass_kg": 0.00567, "sigma_kg": 0.0001}
        ]
      }
      ''';
      final db = MaterialDatabase.fromJsonString(sample);
      expect(db.materials.length, 1);
      expect(db.referenceMasses.first.massKg, closeTo(0.00567, 1e-6));
    });
  });
}
