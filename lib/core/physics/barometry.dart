import 'dart:math' as math;
import 'kinematics.dart';

/// Result of hypsometric barometric altitude difference.
class BarometricHeightResult {
  final double deltaHeightMeters;
  final double sigmaMeters;
  final double pressureRatio;
  final String equationLatex;

  const BarometricHeightResult({
    required this.deltaHeightMeters,
    required this.sigmaMeters,
    required this.pressureRatio,
    required this.equationLatex,
  });
}

/// Hypsometric pressure-altitude physics for Mode A4.
class BarometryPhysics {
  static const double gasConstantR = 8.31446; // J / (mol * K)
  static const double dryAirMolarMassM = 0.0289644; // kg / mol

  /// Computes vertical height difference between bottom pressure [p1Hpa]
  /// and top pressure [p2Hpa] using the hypsometric equation:
  /// deltaH = (R * T / (M * g)) * ln(P1 / P2)
  static BarometricHeightResult differentialHeight({
    required double p1Hpa,
    required double p2Hpa,
    double sigmaPressureHpa = 0.04,
    double temperatureCelsius = 20.0,
    double sigmaTempKelvin = 1.5,
    double latitudeDeg = 0.0,
    double baseAltitudeMeters = 0.0,
  }) {
    if (p1Hpa <= 0 || p2Hpa <= 0) {
      throw ArgumentError('Barometric pressures must be positive.');
    }
    final tempK = temperatureCelsius + 273.15;
    final g = KinematicsPhysics.localGravity(
      latitudeDeg: latitudeDeg,
      altitudeMeters: baseAltitudeMeters,
    );
    final scaleHeight = (gasConstantR * tempK) / (dryAirMolarMassM * g);
    final ratio = p1Hpa / p2Hpa;
    final deltaH = scaleHeight * math.log(ratio);

    // Partial derivatives for analytical error propagation
    final dHdp1 = scaleHeight / p1Hpa;
    final dHdp2 = -scaleHeight / p2Hpa;
    final dHdT = deltaH / tempK;

    final sigmaH = math.sqrt(
      math.pow(dHdp1 * sigmaPressureHpa, 2) +
          math.pow(dHdp2 * sigmaPressureHpa, 2) +
          math.pow(dHdT * sigmaTempKelvin, 2),
    );

    return BarometricHeightResult(
      deltaHeightMeters: deltaH,
      sigmaMeters: sigmaH,
      pressureRatio: ratio,
      equationLatex: r'\Delta H = \frac{RT}{Mg}\ln\left(\frac{P_1}{P_2}\right)',
    );
  }
}
