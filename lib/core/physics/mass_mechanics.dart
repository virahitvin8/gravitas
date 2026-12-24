import 'dart:math' as math;

/// Result of any mass/weight estimation or direct mechanical measurement.
class MassResult {
  final double massKg;
  final double sigmaKg;
  final double minMassKg;
  final double maxMassKg;
  final String methodLabel;
  final String equationLatex;

  const MassResult({
    required this.massKg,
    required this.sigmaKg,
    required this.minMassKg,
    required this.maxMassKg,
    required this.methodLabel,
    required this.equationLatex,
  });
}

/// Mass & volume mechanics for Modes B1–B4:
/// - B1: 3D Volumetric + Material Density (solid, hollow shell, bulk porosity)
/// - B2: Harmonic Oscillation / Spring-Cantilever mass cancellation
/// - B3: Optical Lever / Seesaw torque balance
/// - B4: Anthropometric body weight estimator (1.01–1.07 g/cm^3 bounds)
class MassMechanicsPhysics {
  /// Primitive volume helpers (in cubic meters).
  static double cylinderVolume({required double radiusM, required double heightM}) =>
      math.pi * radiusM * radiusM * heightM;

  /// Smalian's / frustum formula for tapered trunks, columns, buckets.
  static double frustumVolume({
    required double radiusBottomM,
    required double radiusTopM,
    required double heightM,
  }) =>
      (math.pi * heightM / 3.0) *
      (radiusBottomM * radiusBottomM +
          radiusBottomM * radiusTopM +
          radiusTopM * radiusTopM);

  static double boxVolume({
    required double widthM,
    required double depthM,
    required double heightM,
  }) =>
      widthM * depthM * heightM;

  static double ellipsoidVolume({
    required double rxM,
    required double ryM,
    required double rzM,
  }) =>
      (4.0 / 3.0) * math.pi * rxM * ryM * rzM;

  /// Hollow shell volume for a box/cylinder approximated by wall thickness [wallThicknessM].
  static double hollowBoxShellVolume({
    required double widthM,
    required double depthM,
    required double heightM,
    required double wallThicknessM,
  }) {
    final outer = boxVolume(widthM: widthM, depthM: depthM, heightM: heightM);
    final iw = math.max(0.0, widthM - 2.0 * wallThicknessM);
    final id = math.max(0.0, depthM - 2.0 * wallThicknessM);
    final ih = math.max(0.0, heightM - 2.0 * wallThicknessM);
    return outer - (iw * id * ih);
  }

  /// Mode B1: m = rho * V * f_fill with explicit density bounds [rhoMin, rhoTyp, rhoMax].
  static MassResult volumetricMass({
    required double volumeM3,
    required double sigmaVolumeM3,
    required double rhoMinKgM3,
    required double rhoTypKgM3,
    required double rhoMaxKgM3,
    double fillFactor = 1.0,
    double sigmaFillFactor = 0.05,
  }) {
    if (volumeM3 <= 0) {
      throw ArgumentError('Volume must be positive.');
    }
    final f = fillFactor.clamp(0.01, 1.0);
    final mTyp = rhoTypKgM3 * volumeM3 * f;
    final mMin = rhoMinKgM3 * math.max(0.0, volumeM3 - sigmaVolumeM3) * f;
    final mMax = rhoMaxKgM3 * (volumeM3 + sigmaVolumeM3) * f;

    // Approximate rho sigma as half-range / 2 (approx 95% -> 1-sigma)
    final sigmaRho = (rhoMaxKgM3 - rhoMinKgM3) / 4.0;
    final sigmaM = math.sqrt(
      math.pow(volumeM3 * f * sigmaRho, 2) +
          math.pow(rhoTypKgM3 * f * sigmaVolumeM3, 2) +
          math.pow(rhoTypKgM3 * volumeM3 * sigmaFillFactor, 2),
    );

    return MassResult(
      massKg: mTyp,
      sigmaKg: sigmaM,
      minMassKg: mMin,
      maxMassKg: mMax,
      methodLabel: 'Volumetric + Material Density',
      equationLatex: r'm = \rho \cdot V \cdot f_{\text{fill}}',
    );
  }

  /// Mode B2: Direct Physics Mass via Harmonic Oscillation / Spring-Cantilever:
  /// m_x = m_ref * (T_x^2 - T_0^2) / (T_ref^2 - T_0^2)
  /// Spring constant k and effective cantilever mass cancel algebraically.
  static MassResult oscillationMass({
    required double referenceMassKg,
    required double sigmaReferenceMassKg,
    required double unloadedPeriodS,
    required double referencePeriodS,
    required double unknownPeriodS,
    double sigmaPeriodS = 0.002,
  }) {
    if (referenceMassKg <= 0) {
      throw ArgumentError('Reference mass must be positive.');
    }
    if (referencePeriodS <= unloadedPeriodS) {
      throw ArgumentError('Reference period T_ref must exceed unloaded T_0.');
    }
    if (unknownPeriodS < unloadedPeriodS) {
      throw ArgumentError('Unknown period T_x must be >= unloaded T_0.');
    }

    final t0Sq = unloadedPeriodS * unloadedPeriodS;
    final tRefSq = referencePeriodS * referencePeriodS;
    final txSq = unknownPeriodS * unknownPeriodS;
    final denom = tRefSq - t0Sq;
    final num = txSq - t0Sq;
    final mx = referenceMassKg * (num / denom);

    // Partial derivatives
    final dmDmRef = num / denom;
    final dmDtx = referenceMassKg * (2.0 * unknownPeriodS) / denom;
    final dmDtRef = -referenceMassKg * num * (2.0 * referencePeriodS) / (denom * denom);
    final dmDt0 = referenceMassKg *
        (2.0 * unloadedPeriodS * (num - denom)) /
        (denom * denom);

    final sigmaM = math.sqrt(
      math.pow(dmDmRef * sigmaReferenceMassKg, 2) +
          math.pow(dmDtx * sigmaPeriodS, 2) +
          math.pow(dmDtRef * sigmaPeriodS, 2) +
          math.pow(dmDt0 * sigmaPeriodS, 2),
    );

    return MassResult(
      massKg: mx,
      sigmaKg: sigmaM,
      minMassKg: math.max(0.0, mx - 2.0 * sigmaM),
      maxMassKg: mx + 2.0 * sigmaM,
      methodLabel: 'Harmonic Oscillation (Direct Mass)',
      equationLatex: r'm_x = m_{\text{ref}}\cdot\frac{T_x^2 - T_0^2}{T_{\text{ref}}^2 - T_0^2}',
    );
  }

  /// Mode B3: Direct Physics Mass via Optical Lever / Seesaw Torque Balance:
  /// m_x = m_ref * (L_ref / L_x)
  static MassResult leverTorqueMass({
    required double referenceMassKg,
    required double sigmaReferenceMassKg,
    required double referenceArmMeters,
    required double unknownArmMeters,
    double sigmaArmMeters = 0.002,
  }) {
    if (referenceMassKg <= 0 || referenceArmMeters <= 0 || unknownArmMeters <= 0) {
      throw ArgumentError('Mass and lever arm lengths must be positive.');
    }
    final mx = referenceMassKg * (referenceArmMeters / unknownArmMeters);
    final dmDmRef = referenceArmMeters / unknownArmMeters;
    final dmDlRef = referenceMassKg / unknownArmMeters;
    final dmDlx = -referenceMassKg * referenceArmMeters / (unknownArmMeters * unknownArmMeters);

    final sigmaM = math.sqrt(
      math.pow(dmDmRef * sigmaReferenceMassKg, 2) +
          math.pow(dmDlRef * sigmaArmMeters, 2) +
          math.pow(dmDlx * sigmaArmMeters, 2),
    );

    return MassResult(
      massKg: mx,
      sigmaKg: sigmaM,
      minMassKg: math.max(0.0, mx - 2.0 * sigmaM),
      maxMassKg: mx + 2.0 * sigmaM,
      methodLabel: 'Optical Lever Torque Balance',
      equationLatex: r'm_x = m_{\text{ref}}\cdot\frac{L_{\text{ref}}}{L_x}',
    );
  }

  /// Mode B4: Anthropometric Body Weight Estimator (optical estimate, non-clinical).
  /// Uses elliptical-frustum torso/limb volume model + validated density bounds 1010–1070 kg/m^3.
  static MassResult anthropometricBodyMass({
    required double heightMeters,
    required double shoulderWidthMeters,
    required double waistWidthMeters,
    required double hipWidthMeters,
    double torsoDepthRatio = 0.68,
  }) {
    if (heightMeters <= 0.4 || shoulderWidthMeters <= 0.1) {
      throw ArgumentError('Invalid anthropometric dimensions.');
    }
    // Approximate human body volume as weighted elliptical cross-section cylinder
    // calibrated to standard anthropometric volume-to-stature scaling.
    final avgBreadth = (shoulderWidthMeters + waistWidthMeters + hipWidthMeters) / 3.0;
    final avgDepth = avgBreadth * torsoDepthRatio;
    final torsoArea = math.pi * (avgBreadth / 2.0) * (avgDepth / 2.0);
    final bodyVolumeM3 = torsoArea * heightMeters * 0.78; // 0.78 human form factor

    const rhoMin = 1010.0; // kg/m^3
    const rhoTyp = 1040.0;
    const rhoMax = 1070.0;
    final sigmaVol = bodyVolumeM3 * 0.06;

    return volumetricMass(
      volumeM3: bodyVolumeM3,
      sigmaVolumeM3: sigmaVol,
      rhoMinKgM3: rhoMin,
      rhoTypKgM3: rhoTyp,
      rhoMaxKgM3: rhoMax,
      fillFactor: 1.0,
      sigmaFillFactor: 0.0,
    );
  }
}
