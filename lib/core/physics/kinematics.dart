import 'dart:math' as math;

/// Result of a physics-based height calculation with propagated uncertainty.
class KinematicsHeightResult {
  final double heightMeters;
  final double sigmaMeters;
  final double localGravityMs2;
  final double correctedDropTimeSeconds;
  final double soundTravelDelaySeconds;
  final bool airDragApplied;
  final String equationLatex;

  const KinematicsHeightResult({
    required this.heightMeters,
    required this.sigmaMeters,
    required this.localGravityMs2,
    required this.correctedDropTimeSeconds,
    required this.soundTravelDelaySeconds,
    required this.airDragApplied,
    required this.equationLatex,
  });
}

/// Result of projectile kinematics analysis.
class ProjectileResult {
  final double velocityMs;
  final double accelerationMs2;
  final double kineticEnergyJoules;
  final double sigmaVelocityMs;

  const ProjectileResult({
    required this.velocityMs,
    required this.accelerationMs2,
    required this.kineticEnergyJoules,
    required this.sigmaVelocityMs,
  });
}

/// Classical kinematics, WGS84 local gravity, free-fall with optional air drag,
/// iterative acoustic travel-time correction, projectile energy, and pendulum gravity.
class KinematicsPhysics {
  static const double standardGravity = 9.80665;

  /// WGS84 Somigliana normal gravity + free-air altitude correction:
  /// g(phi, z) = 9.780327 * (1 + 0.0053024*sin^2(phi) - 0.0000058*sin^2(2*phi)) - 3.086e-6 * z
  static double localGravity({
    double latitudeDeg = 0.0,
    double altitudeMeters = 0.0,
  }) {
    final phi = latitudeDeg * math.pi / 180.0;
    final sinPhi = math.sin(phi);
    final sin2Phi = math.sin(2.0 * phi);
    final g0 = 9.780327 *
        (1.0 + 0.0053024 * sinPhi * sinPhi - 0.0000058 * sin2Phi * sin2Phi);
    return g0 - 3.086e-6 * altitudeMeters;
  }

  /// Speed of sound in dry air c(T) = 331.3 + 0.606 * T_celsius (m/s).
  static double speedOfSound(double temperatureCelsius) {
    return 331.3 + 0.606 * temperatureCelsius;
  }

  /// Vacuum free-fall height H = 0.5 * g * t^2.
  static double freeFallVacuum(double timeSeconds, double g) {
    if (timeSeconds <= 0) return 0.0;
    return 0.5 * g * timeSeconds * timeSeconds;
  }

  /// Quadratic air-drag free-fall height:
  /// H = (m / k) * ln(cosh(t * sqrt(g * k / m))), where k = 0.5 * rho_air * Cd * A.
  static double freeFallWithDrag({
    required double timeSeconds,
    required double gravity,
    required double massKg,
    required double dragCoefficient,
    required double crossSectionAreaM2,
    double airDensityKgM3 = 1.225,
  }) {
    if (timeSeconds <= 0) return 0.0;
    final k = 0.5 * airDensityKgM3 * dragCoefficient * crossSectionAreaM2;
    if (k <= 1e-12 || massKg <= 0) {
      return freeFallVacuum(timeSeconds, gravity);
    }
    final x = timeSeconds * math.sqrt((gravity * k) / massKg);
    // Numerically stable ln(cosh(x)) for large x: x - ln(2) + ln(1 + exp(-2x))
    final lnCosh = x > 20.0
        ? x - math.ln2 + math.log(1.0 + math.exp(-2.0 * x))
        : math.log(0.5 * (math.exp(x) + math.exp(-x)));
    return (massKg / k) * lnCosh;
  }

  /// Solves free-fall height from observed acoustic time t_obs = t_fall + H / c(T)
  /// via fixed-point iteration until |dH| < 1e-7 m.
  static KinematicsHeightResult solveAcousticDropHeight({
    required double observedTimeSeconds,
    required double sigmaTimeSeconds,
    double latitudeDeg = 0.0,
    double altitudeMeters = 0.0,
    double temperatureCelsius = 20.0,
    bool includeAcousticDelay = true,
    bool applyAirDrag = false,
    double objectMassKg = 0.025,
    double dragCoefficient = 0.47,
    double crossSectionAreaM2 = 0.0004,
  }) {
    if (observedTimeSeconds <= 0) {
      throw ArgumentError.value(
          observedTimeSeconds, 'observedTimeSeconds', 'Must be > 0');
    }

    final g = localGravity(
      latitudeDeg: latitudeDeg,
      altitudeMeters: altitudeMeters,
    );
    final c = speedOfSound(temperatureCelsius);

    double evalHeight(double tFall) {
      if (tFall <= 0) return 0.0;
      return applyAirDrag
          ? freeFallWithDrag(
              timeSeconds: tFall,
              gravity: g,
              massKg: objectMassKg,
              dragCoefficient: dragCoefficient,
              crossSectionAreaM2: crossSectionAreaM2,
            )
          : freeFallVacuum(tFall, g);
    }

    double tFall = observedTimeSeconds;
    double h = evalHeight(tFall);
    double tSound = 0.0;

    if (includeAcousticDelay) {
      for (int i = 0; i < 24; i++) {
        tSound = h / c;
        final nextTFall = math.max(1e-6, observedTimeSeconds - tSound);
        final nextH = evalHeight(nextTFall);
        if ((nextH - h).abs() < 1e-7) {
          h = nextH;
          tFall = nextTFall;
          break;
        }
        h = nextH;
        tFall = nextTFall;
      }
      tSound = h / c;
    }

    // Analytical sensitivity dH/dt = g * t (vacuum) or tanh approximation with drag
    const dt = 1e-5;
    final dhDt =
        (evalHeight(tFall + dt) - evalHeight(math.max(1e-6, tFall - dt))) /
            (2.0 * dt);
    const sigmaG = 0.005; // m/s^2 conservative uncalibrated GPS/local-g bound
    final dhDg = 0.5 * tFall * tFall;
    final sigmaH = math.sqrt(
      math.pow(dhDt * sigmaTimeSeconds, 2) + math.pow(dhDg * sigmaG, 2),
    );

    final eq = applyAirDrag
        ? r'H = \frac{m}{k}\ln\cosh\left(t\sqrt{\frac{gk}{m}}\right)'
        : r'H = \frac{1}{2}g(\phi,z)t_{\text{fall}}^2';

    return KinematicsHeightResult(
      heightMeters: h,
      sigmaMeters: sigmaH,
      localGravityMs2: g,
      correctedDropTimeSeconds: tFall,
      soundTravelDelaySeconds: tSound,
      airDragApplied: applyAirDrag,
      equationLatex: eq,
    );
  }

  /// Empirical local gravity from pendulum length L and period T: g = 4 * pi^2 * L / T^2.
  static ({double gravityMs2, double sigmaMs2}) pendulumGravity({
    required double lengthMeters,
    required double sigmaLengthMeters,
    required double periodSeconds,
    required double sigmaPeriodSeconds,
  }) {
    if (lengthMeters <= 0 || periodSeconds <= 0) {
      throw ArgumentError('Pendulum length and period must be positive.');
    }
    const fourPi2 = 4.0 * math.pi * math.pi;
    final g = fourPi2 * lengthMeters / (periodSeconds * periodSeconds);
    final dgDl = fourPi2 / (periodSeconds * periodSeconds);
    final dgDt = -2.0 * fourPi2 * lengthMeters / math.pow(periodSeconds, 3);
    final sigmaG = math.sqrt(
      math.pow(dgDl * sigmaLengthMeters, 2) +
          math.pow(dgDt * sigmaPeriodSeconds, 2),
    );
    return (gravityMs2: g, sigmaMs2: sigmaG);
  }

  /// Projectile velocity, acceleration, and kinetic energy from tracked 3D displacement.
  static ProjectileResult analyzeProjectile({
    required double dxMeters,
    required double dyMeters,
    required double dzMeters,
    required double dtSeconds,
    required double previousSpeedMs,
    required double massKg,
    double sigmaPositionMeters = 0.015,
  }) {
    if (dtSeconds <= 0) {
      throw ArgumentError.value(dtSeconds, 'dtSeconds', 'Must be > 0');
    }
    final dist = math.sqrt(
      dxMeters * dxMeters + dyMeters * dyMeters + dzMeters * dzMeters,
    );
    final v = dist / dtSeconds;
    final a = (v - previousSpeedMs) / dtSeconds;
    final ek = 0.5 * massKg * v * v;
    final sigmaV = (math.sqrt(2.0) * sigmaPositionMeters) / dtSeconds;
    return ProjectileResult(
      velocityMs: v,
      accelerationMs2: a,
      kineticEnergyJoules: ek,
      sigmaVelocityMs: sigmaV,
    );
  }
}
