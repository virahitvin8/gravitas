import 'package:flutter/foundation.dart';
import '../physics/material_db.dart';

enum UnitSystem { si, imperial }

class MeasurementRecord {
  final String id;
  final DateTime timestamp;
  final String category; // 'height', 'mass', 'toolkit'
  final String mode;
  final double valueSi;
  final double sigmaSi;
  final String siUnit;
  final double confidence; // 0..1
  final String equation;
  final Map<String, String> rawInputs;

  const MeasurementRecord({
    required this.id,
    required this.timestamp,
    required this.category,
    required this.mode,
    required this.valueSi,
    required this.sigmaSi,
    required this.siUnit,
    required this.confidence,
    required this.equation,
    required this.rawInputs,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'timestamp': timestamp.toIso8601String(),
        'category': category,
        'mode': mode,
        'value_si': valueSi,
        'sigma_si': sigmaSi,
        'si_unit': siUnit,
        'confidence': confidence,
        'equation': equation,
        'raw_inputs': rawInputs,
      };
}

/// Global application state: unit toggle (SI / Imperial), calibration status,
/// measurement history log, and offline materials database.
class GravitasAppState extends ChangeNotifier {
  UnitSystem unitSystem = UnitSystem.si;
  double eyeHeightMeters = 1.65;
  double ambientTempCelsius = 20.0;
  bool gyroCalibrated = false;
  bool barometerZeroed = false;
  double referenceScaleFactor = 1.0;

  MaterialDatabase? materialDb;
  final List<MeasurementRecord> history = [];

  void toggleUnitSystem() {
    unitSystem = unitSystem == UnitSystem.si ? UnitSystem.imperial : UnitSystem.si;
    notifyListeners();
  }

  void setCalibration({
    double? eyeHeightM,
    double? tempC,
    bool? gyroCal,
    bool? baroZero,
    double? scaleFactor,
  }) {
    if (eyeHeightM != null) eyeHeightMeters = eyeHeightM;
    if (tempC != null) ambientTempCelsius = tempC;
    if (gyroCal != null) gyroCalibrated = gyroCal;
    if (baroZero != null) barometerZeroed = baroZero;
    if (scaleFactor != null) referenceScaleFactor = scaleFactor;
    notifyListeners();
  }

  void addRecord(MeasurementRecord record) {
    history.insert(0, record);
    notifyListeners();
  }

  void clearHistory() {
    history.clear();
    notifyListeners();
  }

  String formatLength(double meters, double sigmaMeters) {
    if (unitSystem == UnitSystem.si) {
      return '${meters.toStringAsFixed(3)} m ± ${sigmaMeters.toStringAsFixed(3)} m';
    }
    final feet = meters * 3.280839895;
    final sigmaFt = sigmaMeters * 3.280839895;
    return '${feet.toStringAsFixed(2)} ft ± ${sigmaFt.toStringAsFixed(2)} ft';
  }

  String formatMass(double kg, double sigmaKg) {
    if (unitSystem == UnitSystem.si) {
      if (kg < 1.0) {
        return '${(kg * 1000).toStringAsFixed(1)} g ± ${(sigmaKg * 1000).toStringAsFixed(1)} g';
      }
      return '${kg.toStringAsFixed(2)} kg ± ${sigmaKg.toStringAsFixed(2)} kg';
    }
    final lbs = kg * 2.20462262;
    final sigmaLbs = sigmaKg * 2.20462262;
    return '${lbs.toStringAsFixed(2)} lb ± ${sigmaLbs.toStringAsFixed(2)} lb';
  }
}
