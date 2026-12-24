import 'dart:math' as math;
import 'dart:typed_data';
import 'kinematics.dart';

/// Result of an acoustic echo / sonar rangefinder measurement.
class SonarDistanceResult {
  final double distanceMeters;
  final double sigmaMeters;
  final double echoDelaySeconds;
  final double correlationPeak;
  final double speedOfSoundMs;

  const SonarDistanceResult({
    required this.distanceMeters,
    required this.sigmaMeters,
    required this.echoDelaySeconds,
    required this.correlationPeak,
    required this.speedOfSoundMs,
  });
}

/// Result of dual-trigger acoustic drop onset & impact detection.
class AcousticDropDetection {
  final int releaseSampleIndex;
  final int impactSampleIndex;
  final double elapsedSeconds;
  final double confidence;

  const AcousticDropDetection({
    required this.releaseSampleIndex,
    required this.impactSampleIndex,
    required this.elapsedSeconds,
    required this.confidence,
  });
}

/// Result of Doppler shift speed measurement.
class DopplerSpeedResult {
  final double speedMs;
  final double sigmaSpeedMs;
  final double approachFreqHz;
  final double recedeFreqHz;

  const DopplerSpeedResult({
    required this.speedMs,
    required this.sigmaSpeedMs,
    required this.approachFreqHz,
    required this.recedeFreqHz,
  });
}

/// Acoustic DSP & physics: matched-filter sonar echo, dual-trigger free-fall
/// transient detector, Doppler shift FFT speed, and Radix-2 Cooley-Tukey FFT.
class AcousticsPhysics {
  /// Generates a linear frequency-swept chirp signal in [-1.0, 1.0].
  static Float64List generateLinearChirp({
    required int sampleRateHz,
    double durationSeconds = 0.025,
    double startFreqHz = 2000.0,
    double endFreqHz = 9000.0,
  }) {
    final n = (sampleRateHz * durationSeconds).round();
    final out = Float64List(n);
    final k = (endFreqHz - startFreqHz) / durationSeconds;
    for (int i = 0; i < n; i++) {
      final t = i / sampleRateHz;
      // Hann taper at edges to suppress speaker click
      final win = 0.5 * (1.0 - math.cos(2.0 * math.pi * i / (n - 1)));
      final phase = 2.0 * math.pi * (startFreqHz * t + 0.5 * k * t * t);
      out[i] = win * math.sin(phase);
    }
    return out;
  }

  /// Normalized cross-correlation matched filter to find echo delay after [minDelaySamples].
  static SonarDistanceResult detectSonarEcho({
    required List<double> recordedSignal,
    required List<double> referenceTemplate,
    required int sampleRateHz,
    double temperatureCelsius = 20.0,
    double minRangeMeters = 0.4,
    double maxRangeMeters = 60.0,
  }) {
    if (recordedSignal.length <= referenceTemplate.length) {
      throw ArgumentError('Recorded signal must be longer than template.');
    }
    final c = KinematicsPhysics.speedOfSound(temperatureCelsius);
    final minLag =
        ((2.0 * minRangeMeters / c) * sampleRateHz).round().clamp(1, recordedSignal.length - referenceTemplate.length);
    final maxLag = ((2.0 * maxRangeMeters / c) * sampleRateHz)
        .round()
        .clamp(minLag + 1, recordedSignal.length - referenceTemplate.length);

    double templateEnergy = 0.0;
    for (final v in referenceTemplate) {
      templateEnergy += v * v;
    }
    final templateNorm = math.sqrt(math.max(templateEnergy, 1e-12));

    int bestLag = minLag;
    double bestScore = -1.0;

    for (int lag = minLag; lag < maxLag; lag++) {
      double dot = 0.0;
      double sigEnergy = 0.0;
      for (int j = 0; j < referenceTemplate.length; j++) {
        final s = recordedSignal[lag + j];
        dot += s * referenceTemplate[j];
        sigEnergy += s * s;
      }
      final denom = templateNorm * math.sqrt(math.max(sigEnergy, 1e-12));
      final score = dot.abs() / denom;
      if (score > bestScore) {
        bestScore = score;
        bestLag = lag;
      }
    }

    final dt = bestLag / sampleRateHz;
    final distance = 0.5 * c * dt;
    // Timing uncertainty +- 2 samples + temperature uncertainty (~0.5 m/s)
    final sigmaDt = 2.0 / sampleRateHz;
    final sigmaD = math.sqrt(
      math.pow(0.5 * c * sigmaDt, 2) + math.pow(0.5 * dt * 0.6, 2),
    );

    return SonarDistanceResult(
      distanceMeters: distance,
      sigmaMeters: sigmaD,
      echoDelaySeconds: dt,
      correlationPeak: bestScore,
      speedOfSoundMs: c,
    );
  }

  /// Detects two sharp acoustic transients (release snap/click t0 and impact thud t1)
  /// from a 48 kHz PCM buffer using short-time energy envelope + refractory dead-time.
  static AcousticDropDetection? detectDualDropTransients({
    required List<double> samples,
    required int sampleRateHz,
    double thresholdMultiplier = 6.0,
    double minDropSeconds = 0.12,
    double maxDropSeconds = 6.0,
  }) {
    if (samples.length < sampleRateHz ~/ 4) return null;

    // Estimate noise floor from median absolute deviation of first 50 ms
    final noiseLen = math.min((sampleRateHz * 0.05).round(), samples.length);
    final absNoise = List<double>.generate(noiseLen, (i) => samples[i].abs())
      ..sort();
    final noiseFloor = math.max(absNoise[noiseLen ~/ 2], 1e-4);
    final threshold = noiseFloor * thresholdMultiplier;

    final windowSamples = math.max(1, (sampleRateHz * 0.002).round());
    final minGapSamples = (minDropSeconds * sampleRateHz).round();
    final maxGapSamples = (maxDropSeconds * sampleRateHz).round();

    int? t0;
    int? t1;
    double peak0 = 0.0;
    double peak1 = 0.0;

    for (int i = 0; i <= samples.length - windowSamples; i += windowSamples ~/ 2) {
      double rms = 0.0;
      for (int j = 0; j < windowSamples; j++) {
        final v = samples[i + j];
        rms += v * v;
      }
      rms = math.sqrt(rms / windowSamples);

      if (t0 == null) {
        if (rms > threshold) {
          t0 = i;
          peak0 = rms;
        }
      } else if (i - t0 >= minGapSamples) {
        if (i - t0 > maxGapSamples) break;
        if (rms > threshold && rms > peak1) {
          t1 = i;
          peak1 = rms;
          break;
        }
      }
    }

    if (t0 == null || t1 == null) return null;
    final elapsed = (t1 - t0) / sampleRateHz;
    final snr = math.min(peak0, peak1) / noiseFloor;
    final confidence = (snr / 20.0).clamp(0.0, 1.0);
    return AcousticDropDetection(
      releaseSampleIndex: t0,
      impactSampleIndex: t1,
      elapsedSeconds: elapsed,
      confidence: confidence,
    );
  }

  /// Acoustic Doppler speed: v = c(T) * (f_approach - f_recede) / (f_approach + f_recede).
  static DopplerSpeedResult dopplerSpeed({
    required double approachFreqHz,
    required double recedeFreqHz,
    double temperatureCelsius = 20.0,
    double sigmaFreqHz = 2.0,
  }) {
    if (approachFreqHz <= 0 || recedeFreqHz <= 0 || approachFreqHz < recedeFreqHz) {
      throw ArgumentError('Requires approachFreqHz >= recedeFreqHz > 0.');
    }
    final c = KinematicsPhysics.speedOfSound(temperatureCelsius);
    final sum = approachFreqHz + recedeFreqHz;
    final diff = approachFreqHz - recedeFreqHz;
    final v = c * diff / sum;

    final dvDfa = c * (2.0 * recedeFreqHz) / (sum * sum);
    final dvDfr = -c * (2.0 * approachFreqHz) / (sum * sum);
    final sigmaV = math.sqrt(
      math.pow(dvDfa * sigmaFreqHz, 2) + math.pow(dvDfr * sigmaFreqHz, 2),
    );
    return DopplerSpeedResult(
      speedMs: v,
      sigmaSpeedMs: sigmaV,
      approachFreqHz: approachFreqHz,
      recedeFreqHz: recedeFreqHz,
    );
  }

  /// Computes dominant frequency (Hz) of a real-valued signal using Hann-windowed
  /// Radix-2 Cooley-Tukey FFT with parabolic peak interpolation.
  static double dominantFrequencyHz({
    required List<double> samples,
    required int sampleRateHz,
    double minFreqHz = 1.0,
    double maxFreqHz = 20000.0,
  }) {
    // Next power of 2 <= samples.length (or pad up to next power of 2)
    int n = 1;
    while (n * 2 <= samples.length) {
      n *= 2;
    }
    if (n < 16) return 0.0;

    final re = Float64List(n);
    final im = Float64List(n);
    for (int i = 0; i < n; i++) {
      final win = 0.5 * (1.0 - math.cos(2.0 * math.pi * i / (n - 1)));
      re[i] = samples[i] * win;
    }

    _fftInPlace(re, im);

    final minBin = ((minFreqHz * n) / sampleRateHz).ceil().clamp(1, n ~/ 2 - 2);
    final maxBin = ((maxFreqHz * n) / sampleRateHz).floor().clamp(minBin + 1, n ~/ 2 - 1);

    int bestBin = minBin;
    double bestMag = -1.0;
    final mags = Float64List(n ~/ 2);
    for (int k = 0; k < n ~/ 2; k++) {
      mags[k] = math.sqrt(re[k] * re[k] + im[k] * im[k]);
      if (k >= minBin && k <= maxBin && mags[k] > bestMag) {
        bestMag = mags[k];
        bestBin = k;
      }
    }

    // Parabolic interpolation around bestBin
    double delta = 0.0;
    if (bestBin > 1 && bestBin < n ~/ 2 - 1) {
      final alpha = mags[bestBin - 1];
      final beta = mags[bestBin];
      final gamma = mags[bestBin + 1];
      final denom = alpha - 2.0 * beta + gamma;
      if (denom.abs() > 1e-12) {
        delta = 0.5 * (alpha - gamma) / denom;
      }
    }
    return ((bestBin + delta) * sampleRateHz) / n;
  }

  static void _fftInPlace(Float64List re, Float64List im) {
    final n = re.length;
    int j = 0;
    for (int i = 1; i < n; i++) {
      int bit = n >> 1;
      while ((j & bit) != 0) {
        j ^= bit;
        bit >>= 1;
      }
      j ^= bit;
      if (i < j) {
        final tr = re[i];
        re[i] = re[j];
        re[j] = tr;
        final ti = im[i];
        im[i] = im[j];
        im[j] = ti;
      }
    }

    for (int len = 2; len <= n; len <<= 1) {
      final ang = -2.0 * math.pi / len;
      final wLenRe = math.cos(ang);
      final wLenIm = math.sin(ang);
      for (int i = 0; i < n; i += len) {
        double wRe = 1.0;
        double wIm = 0.0;
        for (int k = 0; k < len ~/ 2; k++) {
          final uRe = re[i + k];
          final uIm = im[i + k];
          final vRe = re[i + k + len ~/ 2] * wRe - im[i + k + len ~/ 2] * wIm;
          final vIm = re[i + k + len ~/ 2] * wIm + im[i + k + len ~/ 2] * wRe;
          re[i + k] = uRe + vRe;
          im[i + k] = uIm + vIm;
          re[i + k + len ~/ 2] = uRe - vRe;
          im[i + k + len ~/ 2] = uIm - vIm;
          final nextWRe = wRe * wLenRe - wIm * wLenIm;
          wIm = wRe * wLenIm + wIm * wLenRe;
          wRe = nextWRe;
        }
      }
    }
  }
}
