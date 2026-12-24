import 'dart:math' as math;

/// Analytical and Monte Carlo error propagation utilities.
/// Implements: sigma_f = sqrt( sum_i ( (df / dx_i) * sigma_{x_i} )^2 )
class UncertaintyPropagation {
  /// Propagates independent 1-sigma uncertainties [sigmas] of inputs [inputs]
  /// through an arbitrary scalar physics function [fn] using central finite differences.
  static double propagateAnalytical({
    required List<double> inputs,
    required List<double> sigmas,
    required double Function(List<double> x) fn,
    double relStep = 1e-5,
  }) {
    if (inputs.length != sigmas.length) {
      throw ArgumentError('inputs and sigmas must have equal length.');
    }
    double variance = 0.0;
    final xPlus = List<double>.from(inputs);
    final xMinus = List<double>.from(inputs);

    for (int i = 0; i < inputs.length; i++) {
      if (sigmas[i] <= 0) continue;
      final h = math.max(1e-7, inputs[i].abs() * relStep);
      xPlus[i] = inputs[i] + h;
      xMinus[i] = inputs[i] - h;
      final dfDx = (fn(xPlus) - fn(xMinus)) / (2.0 * h);
      xPlus[i] = inputs[i];
      xMinus[i] = inputs[i];
      variance += dfDx * dfDx * sigmas[i] * sigmas[i];
    }
    return math.sqrt(variance);
  }

  /// Runs a deterministic-seed Monte Carlo uncertainty check (Box-Muller Gaussian)
  /// to validate non-linear regimes.
  static ({double mean, double sigma}) propagateMonteCarlo({
    required List<double> inputs,
    required List<double> sigmas,
    required double Function(List<double> x) fn,
    int samples = 2000,
    int seed = 42,
  }) {
    final rng = math.Random(seed);
    final results = List<double>.filled(samples, 0.0);
    final draw = List<double>.filled(inputs.length, 0.0);

    for (int s = 0; s < samples; s++) {
      for (int i = 0; i < inputs.length; i++) {
        final u1 = math.max(1e-12, rng.nextDouble());
        final u2 = rng.nextDouble();
        final z = math.sqrt(-2.0 * math.log(u1)) * math.cos(2.0 * math.pi * u2);
        draw[i] = inputs[i] + z * sigmas[i];
      }
      results[s] = fn(draw);
    }

    double sum = 0.0;
    for (final v in results) {
      sum += v;
    }
    final mean = sum / samples;

    double sq = 0.0;
    for (final v in results) {
      final d = v - mean;
      sq += d * d;
    }
    return (mean: mean, sigma: math.sqrt(sq / (samples - 1)));
  }
}
