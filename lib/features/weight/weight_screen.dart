import 'package:flutter/material.dart';
import '../../core/physics/mass_mechanics.dart';
import '../../core/physics/material_db.dart';
import '../../core/state/app_state.dart';
import '../../core/theme/gravitas_theme.dart';
import '../../core/widgets/physics_result_card.dart';

enum WeightMode { b1Volumetric, b2Oscillation, b3Lever, b4Anthropometric }

class WeightScreen extends StatefulWidget {
  final GravitasAppState appState;

  const WeightScreen({super.key, required this.appState});

  @override
  State<WeightScreen> createState() => _WeightScreenState();
}

class _WeightScreenState extends State<WeightScreen> {
  WeightMode _mode = WeightMode.b1Volumetric;

  // B1
  String _primitive = 'box';
  final _dim1Ctrl = TextEditingController(text: '0.40'); // width / radius
  final _dim2Ctrl = TextEditingController(text: '0.30'); // depth / topRadius
  final _dim3Ctrl = TextEditingController(text: '0.50'); // height
  double _fillFactor = 1.0;
  MaterialEntry? _selectedMaterial;
  MassResult? _b1Result;

  // B2
  ReferenceMassEntry? _refMass;
  final _t0Ctrl = TextEditingController(text: '0.320');
  final _tRefCtrl = TextEditingController(text: '0.540');
  final _txCtrl = TextEditingController(text: '0.680');
  MassResult? _b2Result;

  // B3
  final _lRefCtrl = TextEditingController(text: '0.240');
  final _lxCtrl = TextEditingController(text: '0.095');
  MassResult? _b3Result;

  // B4
  final _personHCtrl = TextEditingController(text: '1.75');
  final _shoulderCtrl = TextEditingController(text: '0.44');
  final _waistCtrl = TextEditingController(text: '0.32');
  final _hipCtrl = TextEditingController(text: '0.36');
  MassResult? _b4Result;

  @override
  void dispose() {
    _dim1Ctrl.dispose();
    _dim2Ctrl.dispose();
    _dim3Ctrl.dispose();
    _t0Ctrl.dispose();
    _tRefCtrl.dispose();
    _txCtrl.dispose();
    _lRefCtrl.dispose();
    _lxCtrl.dispose();
    _personHCtrl.dispose();
    _shoulderCtrl.dispose();
    _waistCtrl.dispose();
    _hipCtrl.dispose();
    super.dispose();
  }

  void _solveB1() {
    final mats = widget.appState.materialDb?.materials ?? [];
    final mat = _selectedMaterial ?? (mats.isNotEmpty ? mats.first : null);
    if (mat == null) return;
    final d1 = double.tryParse(_dim1Ctrl.text.trim()) ?? 0.3;
    final d2 = double.tryParse(_dim2Ctrl.text.trim()) ?? 0.3;
    final d3 = double.tryParse(_dim3Ctrl.text.trim()) ?? 0.3;

    double vol = 0.0;
    if (_primitive == 'box') {
      vol = MassMechanicsPhysics.boxVolume(widthM: d1, depthM: d2, heightM: d3);
    } else if (_primitive == 'cylinder') {
      vol = MassMechanicsPhysics.cylinderVolume(radiusM: d1, heightM: d3);
    } else {
      vol = MassMechanicsPhysics.frustumVolume(
          radiusBottomM: d1, radiusTopM: d2, heightM: d3);
    }

    final res = MassMechanicsPhysics.volumetricMass(
      volumeM3: vol,
      sigmaVolumeM3: vol * 0.05,
      rhoMinKgM3: mat.rhoMin,
      rhoTypKgM3: mat.rhoTyp,
      rhoMaxKgM3: mat.rhoMax,
      fillFactor: _fillFactor,
    );
    setState(() => _b1Result = res);
  }

  void _solveB2() {
    final refs = widget.appState.materialDb?.referenceMasses ?? [];
    final ref = _refMass ?? (refs.isNotEmpty ? refs.first : null);
    if (ref == null) return;
    try {
      final res = MassMechanicsPhysics.oscillationMass(
        referenceMassKg: ref.massKg,
        sigmaReferenceMassKg: ref.sigmaKg,
        unloadedPeriodS: double.parse(_t0Ctrl.text.trim()),
        referencePeriodS: double.parse(_tRefCtrl.text.trim()),
        unknownPeriodS: double.parse(_txCtrl.text.trim()),
      );
      setState(() => _b2Result = res);
    } catch (e) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  void _solveB3() {
    final refs = widget.appState.materialDb?.referenceMasses ?? [];
    final ref = _refMass ?? (refs.isNotEmpty ? refs.first : null);
    if (ref == null) return;
    try {
      final res = MassMechanicsPhysics.leverTorqueMass(
        referenceMassKg: ref.massKg,
        sigmaReferenceMassKg: ref.sigmaKg,
        referenceArmMeters: double.parse(_lRefCtrl.text.trim()),
        unknownArmMeters: double.parse(_lxCtrl.text.trim()),
      );
      setState(() => _b3Result = res);
    } catch (e) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  void _solveB4() {
    try {
      final res = MassMechanicsPhysics.anthropometricBodyMass(
        heightMeters: double.parse(_personHCtrl.text.trim()),
        shoulderWidthMeters: double.parse(_shoulderCtrl.text.trim()),
        waistWidthMeters: double.parse(_waistCtrl.text.trim()),
        hipWidthMeters: double.parse(_hipCtrl.text.trim()),
      );
      setState(() => _b4Result = res);
    } catch (e) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        _buildModeSelector(),
        const SizedBox(height: 16),
        if (_mode == WeightMode.b1Volumetric) _buildB1(),
        if (_mode == WeightMode.b2Oscillation) _buildB2(),
        if (_mode == WeightMode.b3Lever) _buildB3(),
        if (_mode == WeightMode.b4Anthropometric) _buildB4(),
      ],
    );
  }

  Widget _buildModeSelector() {
    const items = [
      (WeightMode.b1Volumetric, 'B1 · Volumetric'),
      (WeightMode.b2Oscillation, 'B2 · Oscillation'),
      (WeightMode.b3Lever, 'B3 · Lever Torque'),
      (WeightMode.b4Anthropometric, 'B4 · Body Est.'),
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: items.map((item) {
          final selected = _mode == item.$1;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              selected: selected,
              label: Text(item.$2),
              selectedColor: GravitasTheme.amber,
              backgroundColor: GravitasTheme.card,
              labelStyle: TextStyle(
                color: selected
                    ? GravitasTheme.voidBg
                    : GravitasTheme.textPrimary,
                fontWeight: FontWeight.w700,
                fontSize: 12,
              ),
              side: BorderSide(
                color: selected ? GravitasTheme.amber : GravitasTheme.border,
              ),
              onSelected: (_) => setState(() => _mode = item.$1),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildB1() {
    final mats = widget.appState.materialDb?.materials ?? [];
    final currentMat = _selectedMaterial ?? (mats.isNotEmpty ? mats.first : null);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Mode B1 · Volumetric + Material Density',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                if (mats.isNotEmpty)
                  DropdownButtonFormField<MaterialEntry>(
                    initialValue: currentMat,
                    dropdownColor: GravitasTheme.cardElevated,
                    decoration: const InputDecoration(labelText: 'Material'),
                    items: mats
                        .map((m) => DropdownMenuItem(
                              value: m,
                              child: Text('${m.name} (${m.rhoTyp.round()} kg/m³)'),
                            ))
                        .toList(),
                    onChanged: (v) => setState(() {
                      _selectedMaterial = v;
                      if (v != null) _fillFactor = v.defaultFill;
                    }),
                  ),
                const SizedBox(height: 10),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'box', label: Text('Box')),
                    ButtonSegment(value: 'cylinder', label: Text('Cylinder')),
                    ButtonSegment(value: 'frustum', label: Text('Frustum')),
                  ],
                  selected: {_primitive},
                  onSelectionChanged: (s) =>
                      setState(() => _primitive = s.first),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _dim1Ctrl,
                        decoration: InputDecoration(
                          labelText: _primitive == 'box' ? 'Width (m)' : 'R₁ (m)',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _dim2Ctrl,
                        decoration: InputDecoration(
                          labelText: _primitive == 'box' ? 'Depth (m)' : 'R₂ (m)',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _dim3Ctrl,
                        decoration: const InputDecoration(labelText: 'Height (m)'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text('Fill / Solid Factor: ${(_fillFactor * 100).round()}%'),
                Slider(
                  value: _fillFactor,
                  min: 0.05,
                  max: 1.0,
                  activeColor: GravitasTheme.amber,
                  onChanged: (v) => setState(() => _fillFactor = v),
                ),
                ElevatedButton(
                  onPressed: _solveB1,
                  style: ElevatedButton.styleFrom(
                      backgroundColor: GravitasTheme.amber),
                  child: const Text('Compute Mass & Bounds'),
                ),
              ],
            ),
          ),
        ),
        if (_b1Result != null) ...[
          const SizedBox(height: 12),
          PhysicsResultCard(
            title: 'Estimated Mass (Density Bounded)',
            modeBadge: 'MODE B1 · VOLUMETRIC',
            formattedValue: widget.appState
                .formatMass(_b1Result!.massKg, _b1Result!.sigmaKg),
            confidence: 0.80,
            equationText: _b1Result!.equationLatex,
            rawReadings: {
              'Lower Bound': '${_b1Result!.minMassKg.toStringAsFixed(2)} kg',
              'Upper Bound': '${_b1Result!.maxMassKg.toStringAsFixed(2)} kg',
              'Fill Factor': '${(_fillFactor * 100).round()}%',
            },
            appState: widget.appState,
          ),
        ],
      ],
    );
  }

  Widget _buildB2() {
    final refs = widget.appState.materialDb?.referenceMasses ?? [];
    final currentRef = _refMass ?? (refs.isNotEmpty ? refs.first : null);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Mode B2 · Harmonic Oscillation (Direct Mass)',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Spring constant k cancels algebraically — true inertial mass independent of material composition.',
                  style: TextStyle(
                      color: GravitasTheme.textSecondary, fontSize: 12),
                ),
                const SizedBox(height: 12),
                if (refs.isNotEmpty)
                  DropdownButtonFormField<ReferenceMassEntry>(
                    initialValue: currentRef,
                    dropdownColor: GravitasTheme.cardElevated,
                    decoration:
                        const InputDecoration(labelText: 'Reference Mass m_ref'),
                    items: refs
                        .map((r) => DropdownMenuItem(
                              value: r,
                              child: Text('${r.name} (${(r.massKg * 1000).toStringAsFixed(1)} g)'),
                            ))
                        .toList(),
                    onChanged: (v) => setState(() => _refMass = v),
                  ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _t0Ctrl,
                        decoration: const InputDecoration(labelText: 'T₀ (s)'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _tRefCtrl,
                        decoration: const InputDecoration(labelText: 'T_ref (s)'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _txCtrl,
                        decoration: const InputDecoration(labelText: 'T_x (s)'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ElevatedButton(
                  onPressed: _solveB2,
                  style: ElevatedButton.styleFrom(
                      backgroundColor: GravitasTheme.amber),
                  child: const Text('Solve Direct Mass'),
                ),
              ],
            ),
          ),
        ),
        if (_b2Result != null) ...[
          const SizedBox(height: 12),
          PhysicsResultCard(
            title: 'True Harmonic Mass',
            modeBadge: 'MODE B2 · OSCILLATION',
            formattedValue: widget.appState
                .formatMass(_b2Result!.massKg, _b2Result!.sigmaKg),
            confidence: 0.95,
            equationText: _b2Result!.equationLatex,
            rawReadings: {
              'T₀ / T_ref / T_x':
                  '${_t0Ctrl.text}s / ${_tRefCtrl.text}s / ${_txCtrl.text}s',
            },
            appState: widget.appState,
          ),
        ],
      ],
    );
  }

  Widget _buildB3() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Mode B3 · Optical Lever Torque Balance',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _lRefCtrl,
                        decoration:
                            const InputDecoration(labelText: 'L_ref (m)'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _lxCtrl,
                        decoration: const InputDecoration(labelText: 'L_x (m)'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ElevatedButton(
                  onPressed: _solveB3,
                  style: ElevatedButton.styleFrom(
                      backgroundColor: GravitasTheme.amber),
                  child: const Text('Compute Lever Balance Mass'),
                ),
              ],
            ),
          ),
        ),
        if (_b3Result != null) ...[
          const SizedBox(height: 12),
          PhysicsResultCard(
            title: 'Balanced Torque Mass',
            modeBadge: 'MODE B3 · TORQUE',
            formattedValue: widget.appState
                .formatMass(_b3Result!.massKg, _b3Result!.sigmaKg),
            confidence: 0.94,
            equationText: _b3Result!.equationLatex,
            rawReadings: {
              'L_ref / L_x': '${_lRefCtrl.text} m / ${_lxCtrl.text} m',
            },
            appState: widget.appState,
          ),
        ],
      ],
    );
  }

  Widget _buildB4() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Mode B4 · Anthropometric Optical Estimate',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Optical volume estimate using 1.01–1.07 g/cm³ density bounds (non-clinical).',
                  style: TextStyle(
                      color: GravitasTheme.textSecondary, fontSize: 12),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _personHCtrl,
                        decoration:
                            const InputDecoration(labelText: 'Height (m)'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _shoulderCtrl,
                        decoration:
                            const InputDecoration(labelText: 'Shoulder (m)'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _waistCtrl,
                        decoration:
                            const InputDecoration(labelText: 'Waist (m)'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _hipCtrl,
                        decoration: const InputDecoration(labelText: 'Hip (m)'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ElevatedButton(
                  onPressed: _solveB4,
                  style: ElevatedButton.styleFrom(
                      backgroundColor: GravitasTheme.amber),
                  child: const Text('Estimate Body Mass'),
                ),
              ],
            ),
          ),
        ),
        if (_b4Result != null) ...[
          const SizedBox(height: 12),
          PhysicsResultCard(
            title: 'Optical Anthropometric Estimate (Non-Clinical)',
            modeBadge: 'MODE B4 · ANTHROPOMETRIC',
            formattedValue: widget.appState
                .formatMass(_b4Result!.massKg, _b4Result!.sigmaKg),
            confidence: 0.78,
            equationText: _b4Result!.equationLatex,
            rawReadings: {
              'Density Bounds': '1010 – 1070 kg/m³',
              'Range':
                  '${_b4Result!.minMassKg.toStringAsFixed(1)} – ${_b4Result!.maxMassKg.toStringAsFixed(1)} kg',
            },
            appState: widget.appState,
          ),
        ],
      ],
    );
  }
}
