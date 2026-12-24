import 'dart:convert';
import 'package:flutter/services.dart' show rootBundle;

class MaterialEntry {
  final String id;
  final String name;
  final String category;
  final double rhoMin;
  final double rhoTyp;
  final double rhoMax;
  final double defaultFill;
  final String notes;

  const MaterialEntry({
    required this.id,
    required this.name,
    required this.category,
    required this.rhoMin,
    required this.rhoTyp,
    required this.rhoMax,
    required this.defaultFill,
    required this.notes,
  });

  factory MaterialEntry.fromJson(Map<String, dynamic> json) => MaterialEntry(
        id: json['id'] as String,
        name: json['name'] as String,
        category: json['category'] as String,
        rhoMin: (json['rho_min'] as num).toDouble(),
        rhoTyp: (json['rho_typ'] as num).toDouble(),
        rhoMax: (json['rho_max'] as num).toDouble(),
        defaultFill: (json['default_fill'] as num).toDouble(),
        notes: json['notes'] as String,
      );
}

class ReferenceMassEntry {
  final String id;
  final String name;
  final double massKg;
  final double sigmaKg;

  const ReferenceMassEntry({
    required this.id,
    required this.name,
    required this.massKg,
    required this.sigmaKg,
  });

  factory ReferenceMassEntry.fromJson(Map<String, dynamic> json) =>
      ReferenceMassEntry(
        id: json['id'] as String,
        name: json['name'] as String,
        massKg: (json['mass_kg'] as num).toDouble(),
        sigmaKg: (json['sigma_kg'] as num).toDouble(),
      );
}

class MaterialDatabase {
  final List<MaterialEntry> materials;
  final List<ReferenceMassEntry> referenceMasses;

  const MaterialDatabase({
    required this.materials,
    required this.referenceMasses,
  });

  static MaterialDatabase fromJsonString(String raw) {
    final map = jsonDecode(raw) as Map<String, dynamic>;
    final mats = (map['materials'] as List<dynamic>)
        .map((e) => MaterialEntry.fromJson(e as Map<String, dynamic>))
        .toList();
    final refs = (map['reference_masses_kg'] as List<dynamic>)
        .map((e) => ReferenceMassEntry.fromJson(e as Map<String, dynamic>))
        .toList();
    return MaterialDatabase(materials: mats, referenceMasses: refs);
  }

  static Future<MaterialDatabase> loadFromAssets() async {
    final raw = await rootBundle.loadString('assets/data/materials.json');
    return fromJsonString(raw);
  }
}
