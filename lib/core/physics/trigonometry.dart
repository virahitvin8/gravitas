import 'dart:math' as math;

/// Result of clinometer or two-station theodolite height calculation.
class TrigHeightResult {
  final double heightMeters;
  final double sigmaMeters;
  final double groundDistanceMeters;
  final String methodLabel;
  final String equationLatex;

  const TrigHeightResult({
    required this.heightMeters,
    required this.sigmaMeters,
    required this.groundDistanceMeters,
    required this.methodLabel,
    required this.equationLatex,
  });
}

/// Result of structural plumb, lean & slope check.
class PlumbSlopeResult {
  final double tiltDegrees;
  final double percentGrade;
  final double deviationMmPerMeter;
  final bool isPlumb;

  const PlumbSlopeResult({
    required this.tiltDegrees,
    required this.percentGrade,
    required this.deviationMmPerMeter,
    required this.isPlumb,
  });
}

/// Trigonometry, clinometer, two-station baseline theodolite, NOAA solar shadow ephemeris,
/// structural plumb/slope, and center-of-mass tipping stability.
class TrigonometryPhysics {
  static double _degToRad(double deg) => deg * math.pi / 180.0;
  static double _radToDeg(double rad) => rad * 180.0 / math.pi;

  /// Mode A3 Single-Station Clinometer:
  /// If [knownDistanceMeters] is null, computes flat-ground distance d = h_eye / tan(-theta_base).
  /// H = d * (tan(theta_top) - tan(theta_base))
  static TrigHeightResult singleStationClinometer({
    required double basePitchDeg,
    required double topPitchDeg,
    double? knownDistanceMeters,
    double sigmaDistanceMeters = 0.1,
    double eyeHeightMeters = 1.65,
    double sigmaAngleDeg = 0.25,
  }) {
    if (topPitchDeg <= basePitchDeg) {
      throw ArgumentError('Top pitch must be greater than base pitch.');
    }
    final thetaB = _degToRad(basePitchDeg);
    final thetaT = _degToRad(topPitchDeg);
    final sigmaRad = _degToRad(sigmaAngleDeg);

    late final double d;
    late final double sigmaD;
    if (knownDistanceMeters != null) {
      if (knownDistanceMeters <= 0) {
        throw ArgumentError('Known distance must be > 0.');
      }
      d = knownDistanceMeters;
      sigmaD = sigmaDistanceMeters;
    } else {
      if (basePitchDeg >= -0.5) {
        throw ArgumentError(
          'Base angle must look downward (< -0.5°) to infer ground distance from eye height.',
        );
      }
      final tanNegB = math.tan(-thetaB);
      d = eyeHeightMeters / tanNegB;
      final ddDthetaB = eyeHeightMeters / (math.sin(thetaB) * math.sin(thetaB));
      sigmaD = (ddDthetaB * sigmaRad).abs();
    }

    final tanT = math.tan(thetaT);
    final tanB = math.tan(thetaB);
    final h = d * (tanT - tanB);

    // Partial derivatives for analytical error propagation
    final dhDd = tanT - tanB;
    final dhDthetaT = d / (math.cos(thetaT) * math.cos(thetaT));
    final dhDthetaB = -d / (math.cos(thetaB) * math.cos(thetaB));

    final sigmaH = math.sqrt(
      math.pow(dhDd * sigmaD, 2) +
          math.pow(dhDthetaT * sigmaRad, 2) +
          math.pow(dhDthetaB * sigmaRad, 2),
    );

    return TrigHeightResult(
      heightMeters: h,
      sigmaMeters: sigmaH,
      groundDistanceMeters: d,
      methodLabel: 'Single-Station Clinometer',
      equationLatex: r'H = d(\tan\theta_t - \tan\theta_b)',
    );
  }

  /// Mode A3 Two-Station Baseline Theodolite (no base distance needed):
  /// H = h_eye + delta_d * (tan(theta_1) * tan(theta_2)) / (tan(theta_2) - tan(theta_1))
  /// where station 2 is closer to the target (theta_2 > theta_1 > 0).
  static TrigHeightResult twoStationTheodolite({
    required double farAngleDeg,
    required double nearAngleDeg,
    required double baselineMeters,
    double sigmaBaselineMeters = 0.03,
    double eyeHeightMeters = 1.65,
    double sigmaEyeHeightMeters = 0.02,
    double sigmaAngleDeg = 0.2,
  }) {
    if (baselineMeters <= 0) {
      throw ArgumentError('Baseline distance delta_d must be > 0.');
    }
    if (farAngleDeg <= 0 || nearAngleDeg <= farAngleDeg || nearAngleDeg >= 89.0) {
      throw ArgumentError(
        'Requires 0° < farAngle < nearAngle < 89°.',
      );
    }

    final t1 = _degToRad(farAngleDeg);
    final t2 = _degToRad(nearAngleDeg);
    final tan1 = math.tan(t1);
    final tan2 = math.tan(t2);
    final denom = tan2 - tan1;
    if (denom.abs() < 1e-6) {
      throw ArgumentError('Stations too close; increase walking baseline.');
    }

    final h = eyeHeightMeters + baselineMeters * (tan1 * tan2) / denom;
    final dFromNear = (h - eyeHeightMeters) / tan2;

    // Analytical partial derivatives
    final dhDd = (tan1 * tan2) / denom;
    final dhDt1 = baselineMeters *
        (tan2 * tan2) /
        (denom * denom * math.cos(t1) * math.cos(t1));
    final dhDt2 = -baselineMeters *
        (tan1 * tan1) /
        (denom * denom * math.cos(t2) * math.cos(t2));
    final sigmaRad = _degToRad(sigmaAngleDeg);

    final sigmaH = math.sqrt(
      math.pow(sigmaEyeHeightMeters, 2) +
          math.pow(dhDd * sigmaBaselineMeters, 2) +
          math.pow(dhDt1 * sigmaRad, 2) +
          math.pow(dhDt2 * sigmaRad, 2),
    );

    return TrigHeightResult(
      heightMeters: h,
      sigmaMeters: sigmaH,
      groundDistanceMeters: dFromNear,
      methodLabel: 'Two-Station Theodolite',
      equationLatex:
          r'H = h_{\text{eye}} + \Delta d \cdot \frac{\tan\theta_1 \tan\theta_2}{\tan\theta_2 - \tan\theta_1}',
    );
  }

  /// NOAA Solar Position Ephemeris: computes solar elevation angle (degrees)
  /// from UTC timestamp and GPS coordinates (latitude, longitude).
  static double solarElevationDegrees({
    required DateTime utcTime,
    required double latitudeDeg,
    required double longitudeDeg,
  }) {
    final utc = utcTime.toUtc();
    // Julian Day calculation
    int y = utc.year;
    int m = utc.month;
    if (m <= 2) {
      y -= 1;
      m += 12;
    }
    final a = (y / 100).floor();
    final b = 2 - a + (a / 4).floor();
    final dayFraction =
        (utc.hour + utc.minute / 60.0 + utc.second / 3600.0) / 24.0;
    final jd = (365.25 * (y + 4716)).floor() +
        (30.6001 * (m + 1)).floor() +
        utc.day +
        dayFraction +
        b -
        1524.5;

    final jc = (jd - 2451545.0) / 36525.0;
    final geomMeanLongSunDeg =
        (280.46646 + jc * (36000.76983 + jc * 0.0003032)) % 360.0;
    final geomMeanAnomSunDeg =
        357.52911 + jc * (35999.05029 - 0.0001537 * jc);
    final eccentEarthOrbit =
        0.016708634 - jc * (0.000042037 + 0.0000001267 * jc);

    final mRad = _degToRad(geomMeanAnomSunDeg);
    final sunEqOfCtr = math.sin(mRad) *
            (1.914602 - jc * (0.004817 + 0.000014 * jc)) +
        math.sin(2 * mRad) * (0.019993 - 0.000101 * jc) +
        math.sin(3 * mRad) * 0.000289;

    final sunTrueLong = geomMeanLongSunDeg + sunEqOfCtr;
    final sunAppLong =
        sunTrueLong - 0.00569 - 0.00478 * math.sin(_degToRad(125.04 - 1934.136 * jc));

    final meanObliqEcliptic = 23.0 +
        (26.0 +
                ((21.448 - jc * (46.815 + jc * (0.00059 - jc * 0.001813)))) /
                    60.0) /
            60.0;
    final obliqCorr = meanObliqEcliptic +
        0.00256 * math.cos(_degToRad(125.04 - 1934.136 * jc));

    final sunDeclinRad = math.asin(
      math.sin(_degToRad(obliqCorr)) * math.sin(_degToRad(sunAppLong)),
    );

    final varY = math.pow(math.tan(_degToRad(obliqCorr / 2.0)), 2).toDouble();
    final l0Rad = _degToRad(geomMeanLongSunDeg);
    final eqOfTimeMin = 4.0 *
        _radToDeg(
          varY * math.sin(2.0 * l0Rad) -
              2.0 * eccentEarthOrbit * math.sin(mRad) +
              4.0 * eccentEarthOrbit * varY * math.sin(mRad) * math.cos(2.0 * l0Rad) -
              0.5 * varY * varY * math.sin(4.0 * l0Rad) -
              1.25 * eccentEarthOrbit * eccentEarthOrbit * math.sin(2.0 * mRad),
        );

    final timeOffsetMin = eqOfTimeMin + 4.0 * longitudeDeg;
    final trueSolarTimeMin =
        (utc.hour * 60.0 + utc.minute + utc.second / 60.0 + timeOffsetMin) %
            1440.0;
    final hourAngleDeg =
        trueSolarTimeMin / 4.0 < 0 ? trueSolarTimeMin / 4.0 + 180.0 : trueSolarTimeMin / 4.0 - 180.0;

    final latRad = _degToRad(latitudeDeg);
    final cosZenith = (math.sin(latRad) * math.sin(sunDeclinRad) +
            math.cos(latRad) *
                math.cos(sunDeclinRad) *
                math.cos(_degToRad(hourAngleDeg)))
        .clamp(-1.0, 1.0);
    final zenithDeg = _radToDeg(math.acos(cosZenith));
    return 90.0 - zenithDeg;
  }

  /// Mode A5 Solar Shadow Height: H = L * tan(alpha).
  static TrigHeightResult solarShadowHeight({
    required double shadowLengthMeters,
    required double sigmaShadowMeters,
    required double solarElevationDeg,
    double sigmaElevationDeg = 0.2,
  }) {
    if (shadowLengthMeters <= 0) {
      throw ArgumentError('Shadow length must be > 0.');
    }
    if (solarElevationDeg <= 2.0 || solarElevationDeg >= 88.0) {
      throw ArgumentError(
        'Solar elevation must be between 2° and 88° for reliable shadow measurement.',
      );
    }
    final alpha = _degToRad(solarElevationDeg);
    final h = shadowLengthMeters * math.tan(alpha);
    final dhDl = math.tan(alpha);
    final dhDalpha = shadowLengthMeters / (math.cos(alpha) * math.cos(alpha));
    final sigmaH = math.sqrt(
      math.pow(dhDl * sigmaShadowMeters, 2) +
          math.pow(dhDalpha * _degToRad(sigmaElevationDeg), 2),
    );
    return TrigHeightResult(
      heightMeters: h,
      sigmaMeters: sigmaH,
      groundDistanceMeters: shadowLengthMeters,
      methodLabel: 'Solar Shadow Ephemeris',
      equationLatex: r'H = L \tan(\alpha)',
    );
  }

  /// Structural Plumb, Lean & Slope Gauge.
  static PlumbSlopeResult plumbAndSlope(double tiltFromVerticalDeg) {
    final absTilt = tiltFromVerticalDeg.abs().clamp(0.0, 89.9);
    final rad = _degToRad(absTilt);
    final grade = math.tan(rad) * 100.0;
    final mmPerM = math.tan(rad) * 1000.0;
    return PlumbSlopeResult(
      tiltDegrees: absTilt,
      percentGrade: grade,
      deviationMmPerMeter: mmPerM,
      isPlumb: absTilt <= 0.3,
    );
  }

  /// Center of Mass critical tipping angle: theta_crit = atan(baseWidth / (2 * comHeight)).
  static double criticalTippingAngleDeg({
    required double baseWidthMeters,
    required double comHeightMeters,
  }) {
    if (baseWidthMeters <= 0 || comHeightMeters <= 0) {
      throw ArgumentError('Base width and CoM height must be positive.');
    }
    return _radToDeg(math.atan(baseWidthMeters / (2.0 * comHeightMeters)));
  }
}
