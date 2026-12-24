import 'dart:math' as math;

/// Gravity-aligned orientation estimate from fused 6-axis/9-axis IMU.
class OrientationState {
  final double pitchDeg; // Nose up/down relative to true horizontal
  final double rollDeg;
  final double gyroMagnitudeRadS;
  final List<double> gravityUnitVector; // [gx, gy, gz] in device frame
  final bool isGyroLocked; // |omega| < 0.02 rad/s

  const OrientationState({
    required this.pitchDeg,
    required this.rollDeg,
    required this.gyroMagnitudeRadS,
    required this.gravityUnitVector,
    required this.isGyroLocked,
  });
}

/// Madgwick complementary-EKF orientation filter for drift-free pitch, roll,
/// and gravity vector extraction.
class EkfOrientationFilter {
  // Quaternion [w, x, y, z] from earth frame to device frame
  double _q0 = 1.0;
  double _q1 = 0.0;
  double _q2 = 0.0;
  double _q3 = 0.0;

  double _gyroBiasX = 0.0;
  double _gyroBiasY = 0.0;
  double _gyroBiasZ = 0.0;

  final double beta; // Madgwick filter gain

  EkfOrientationFilter({this.beta = 0.045});

  /// Calibrates stationary gyroscope zero-rate bias from averaged samples.
  void setGyroBias(double bx, double by, double bz) {
    _gyroBiasX = bx;
    _gyroBiasY = by;
    _gyroBiasZ = bz;
  }

  void reset() {
    _q0 = 1.0;
    _q1 = 0.0;
    _q2 = 0.0;
    _q3 = 0.0;
  }

  /// Updates the filter with raw accelerometer (m/s^2) and gyroscope (rad/s)
  /// over elapsed [dtSeconds].
  OrientationState update({
    required double ax,
    required double ay,
    required double az,
    required double gx,
    required double gy,
    required double gz,
    required double dtSeconds,
  }) {
    final dt = dtSeconds.clamp(0.0005, 0.1);
    final wx = gx - _gyroBiasX;
    final wy = gy - _gyroBiasY;
    final wz = gz - _gyroBiasZ;
    final omegaMag = math.sqrt(wx * wx + wy * wy + wz * wz);

    // Rate of change of quaternion from gyroscope
    double qDot1 = 0.5 * (-_q1 * wx - _q2 * wy - _q3 * wz);
    double qDot2 = 0.5 * (_q0 * wx + _q2 * wz - _q3 * wy);
    double qDot3 = 0.5 * (_q0 * wy - _q1 * wz + _q3 * wx);
    double qDot4 = 0.5 * (_q0 * wz + _q1 * wy - _q2 * wx);

    final aNorm = math.sqrt(ax * ax + ay * ay + az * az);
    if (aNorm > 1e-3) {
      final invNorm = 1.0 / aNorm;
      final nax = ax * invNorm;
      final nay = ay * invNorm;
      final naz = az * invNorm;

      // Gradient descent step for accelerometer gravity alignment
      final q0x2 = 2.0 * _q0;
      final q1x2 = 2.0 * _q1;
      final q2x2 = 2.0 * _q2;
      final q3x2 = 2.0 * _q3;
      final q0x4 = 4.0 * _q0;
      final q1x4 = 4.0 * _q1;
      final q2x4 = 4.0 * _q2;
      final q1x8 = 8.0 * _q1;
      final q2x8 = 8.0 * _q2;
      final q0q0 = _q0 * _q0;
      final q1q1 = _q1 * _q1;
      final q2q2 = _q2 * _q2;
      final q3q3 = _q3 * _q3;

      double s0 = q0x4 * q2q2 + q2x2 * nax + q0x4 * q1q1 - q1x2 * nay;
      double s1 = q1x4 * q3q3 -
          q3x2 * nax +
          4.0 * q0q0 * _q1 -
          q0x2 * nay -
          q1x4 +
          q1x8 * q1q1 +
          q1x8 * q2q2 +
          q1x4 * naz;
      double s2 = 4.0 * q0q0 * _q2 +
          q0x2 * nax +
          q2x4 * q3q3 -
          q3x2 * nay -
          q2x4 +
          q2x8 * q1q1 +
          q2x8 * q2q2 +
          q2x4 * naz;
      double s3 = 4.0 * q1q1 * _q3 - q1x2 * nax + 4.0 * q2q2 * _q3 - q2x2 * nay;

      final sNorm = math.sqrt(s0 * s0 + s1 * s1 + s2 * s2 + s3 * s3);
      if (sNorm > 1e-9) {
        final invS = 1.0 / sNorm;
        s0 *= invS;
        s1 *= invS;
        s2 *= invS;
        s3 *= invS;

        qDot1 -= beta * s0;
        qDot2 -= beta * s1;
        qDot3 -= beta * s2;
        qDot4 -= beta * s3;
      }
    }

    _q0 += qDot1 * dt;
    _q1 += qDot2 * dt;
    _q2 += qDot3 * dt;
    _q3 += qDot4 * dt;

    final qNorm = math.sqrt(_q0 * _q0 + _q1 * _q1 + _q2 * _q2 + _q3 * _q3);
    final invQ = 1.0 / math.max(qNorm, 1e-9);
    _q0 *= invQ;
    _q1 *= invQ;
    _q2 *= invQ;
    _q3 *= invQ;

    // Estimated gravity direction in device frame
    final gvx = 2.0 * (_q1 * _q3 - _q0 * _q2);
    final gvy = 2.0 * (_q0 * _q1 + _q2 * _q3);
    final gvz = _q0 * _q0 - _q1 * _q1 - _q2 * _q2 + _q3 * _q3;

    // Pitch (elevation above horizon when holding phone upright in portrait)
    final pitchRad = math.atan2(-gvz, math.sqrt(gvx * gvx + gvy * gvy));
    final rollRad = math.atan2(gvx, gvy);

    return OrientationState(
      pitchDeg: pitchRad * 180.0 / math.pi,
      rollDeg: rollRad * 180.0 / math.pi,
      gyroMagnitudeRadS: omegaMag,
      gravityUnitVector: [gvx, gvy, gvz],
      isGyroLocked: omegaMag < 0.02,
    );
  }
}
