import 'package:flutter/material.dart';
import '../../core/physics/mass_mechanics.dart';
import '../../core/physics/material_db.dart';
import '../../core/state/app_state.dart';
import '../../core/theme/gravitas_theme.dart';
import '../../core/widgets/physics_result_card.dart';

enum WeightMode { volumetric, hollowShell, anthropometric }

class WeightScreen extends StatefulWidget {
  final GravitasAppState appState;

  const WeightScreen({super.key, required this.appState});

  @override
  State<WeightScreen> createState() => _WeightScreenState();
}

class _WeightScreenState extends State<WeightScreen> {
  WeightMode _mode = WeightMode.volumetric;

  // Volumetric + Material Density
  String _primitive = 'box';
  final _dim1Ctrl = TextEditingController(text: '0.40');
  final _dim2Ctrl = TextEditingController(text: '0.30');
  final _dim3Ctrl = TextEditingController(text: '0.50');
  final _wallCtrl = TextEditingController(text: '0.015');
  double _fillFactor = 1.0;
  MaterialEntry? _selectedMaterial;
  MassResult? _volResult;

  // Anthropometric Body Estimate (Camera + Pose)
  final _personHCtrl = TextEditingController(text: '1.75');
  final _shoulderCtrl = TextEditingController(text: '0.44');
  final _waistCtrl = TextEditingController(text: '0.32');
  final _hipCtrl = TextEditingController(text: '0.36');
  MassResult? _bodyResult;

  @override
  void dispose() {
    _dim1Ctrl.dispose();
    _dim2Ctrl.dispose();
    _dim3Ctrl.dispose();
    _wallCtrl.dispose();
    _personHCtrl.dispose();
    _shoulderCtrl.dispose();
    _waistCtrl.dispose();
    _hipCtrl.dispose();
    super.dispose();
  }

  void _solveVolumetric({required bool hollow}) {
    final mats = widget.appState.materialDb?.materials ?? [];
    final mat = _selectedMaterial ?? (mats.isNotEmpty ? mats.first : null);
    if (mat == null) return;
    final d1 = double.tryParse(_dim1Ctrl.text.trim()) ?? 0.3;
    final d2 = double.tryParse(_dim2Ctrl.text.trim()) ?? 0.3;
    final d3 = double.tryParse(_dim3Ctrl.text.trim()) ?? 0.3;
    final tw = double.tryParse(_wallCtrl.text.trim()) ?? 0.015;

    double vol = 0.0;
    if (hollow) {
      vol = MassMechanicsPhysics.hollowBoxShellVolume(
        widthM: d1,
        depthM: d2,
        heightM: d3,
        wallThicknessM: tw,
      );
    } else if (_primitive == 'box') {
      vol = MassMechanicsPhysics.boxVolume(widthM: d1, depthM: d2, heightM: d3);
    } else if (_primitive == 'cylinder') {
      vol = MassMechanicsPhysics.cylinderVolume(radiusM: d1, heightM: d3);
    } else {
      vol = MassMechanicsPhysics.frustumVolume(
          radiusBottomM: d1, radiusTopM: d2, heightM: d3);
    }

    final res = MassMechanicsPhysics.volumetricMass(
      volumeM3: vol > 0 ? vol : 0.001,
      sigmaVolumeM3: vol * 0.05,
      rhoMinKgM3: mat.rhoMin,
      rhoTypKgM3: mat.rhoTyp,
      rhoMaxKgM3: mat.rhoMax,
      fillFactor: hollow ? 1.0 : _fillFactor,
    );
    setState(() => _volResult = res);
  }

  void _solveAnthropometric() {
    try {
      final res = MassMechanicsPhysics.anthropometricBodyMass(
        heightMeters: double.parse(_personHCtrl.text.trim()),
        shoulderWidthMeters: double.parse(_shoulderCtrl.text.trim()),
        waistWidthMeters: double.parse(_waistCtrl.text.trim()),
        hipWidthMeters: double.parse(_hipCtrl.text.trim()),
      );
      setState(() => _bodyResult = res);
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
        if (_mode == WeightMode.volumetric || _mode == WeightMode.hollowShell)
          _buildVolumetricPanel(hollow: _mode == WeightMode.hollowShell),
        if (_mode == WeightMode.anthropometric) _buildAnthropometricPanel(),
      ],
    );
  }

  Widget _buildModeSelector() {
    const items = [
      (WeightMode.volumetric, '3D Volumetric + AI'),
      (WeightMode.hollowShell, 'Hollow Shell'),
      (WeightMode.anthropometric, 'Person Body Est.'),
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

  Widget _buildVolumetricPanel({required bool hollow}) {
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
                Text(
                  hollow
                      ? 'Hollow Shell Mass (Containers / Pipes / Tanks)'
                      : '3D Volumetric + Material Density',
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Computes enclosed volume from AR-pinned dimensions and material density bounds — zero physical scales or props.',
                  style: TextStyle(
                      color: GravitasTheme.textSecondary, fontSize: 12),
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
                if (!hollow)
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
                          labelText:
                              (!hollow && _primitive != 'box') ? 'R₁ (m)' : 'Width (m)',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _dim2Ctrl,
                        decoration: InputDecoration(
                          labelText:
                              (!hollow && _primitive != 'box') ? 'R₂ (m)' : 'Depth (m)',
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
                if (hollow) ...[
                  const SizedBox(height: 8),
                  TextField(
                    controller: _wallCtrl,
                    decoration:
                        const InputDecoration(labelText: 'Wall Thickness t_w (m)'),
                  ),
                ] else ...[
                  const SizedBox(height: 10),
                  Text('Fill / Solid Factor: ${(_fillFactor * 100).round()}%'),
                  Slider(
                    value: _fillFactor,
                    min: 0.05,
                    max: 1.0,
                    activeColor: GravitasTheme.amber,
                    onChanged: (v) => setState(() => _fillFactor = v),
                  ),
                ],
                const SizedBox(height: 8),
                ElevatedButton(
                  onPressed: () => _solveVolumetric(hollow: hollow),
                  style: ElevatedButton.styleFrom(
                      backgroundColor: GravitasTheme.amber),
                  child: const Text('Compute Mass & Bounds'),
                ),
              ],
            ),
          ),
        ),
        if (_volResult != null) ...[
          const SizedBox(height: 12),
          PhysicsResultCard(
            title: 'Estimated Mass (Density Bounded)',
            modeBadge: hollow ? 'HOLLOW SHELL' : 'VOLUMETRIC + DENSITY',
            formattedValue: widget.appState
                .formatMass(_volResult!.massKg, _volResult!.sigmaKg),
            confidence: 0.82,
            equationText: _volResult!.equationLatex,
            rawReadings: {
              'Lower Bound': '${_volResult!.minMassKg.toStringAsFixed(2)} kg',
              'Upper Bound': '${_volResult!.maxMassKg.toStringAsFixed(2)} kg',
              'Fill Factor': '${(_fillFactor * 100).round()}%',
            },
            appState: widget.appState,
          ),
        ],
      ],
    );
  }

  Widget _buildAnthropometricPanel() {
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
                  'Anthropometric Optical Body Mass',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Optical body volume from Pose + AR silhouette using 1.01–1.07 g/cm³ density bounds (non-clinical).',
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
                  onPressed: _solveAnthropometric,
                  style: ElevatedButton.styleFrom(
                      backgroundColor: GravitasTheme.amber),
                  child: const Text('Estimate Body Mass'),
                ),
              ],
            ),
          ),
        ),
        if (_bodyResult != null) ...[
          const SizedBox(height: 12),
          PhysicsResultCard(
            title: 'Optical Anthropometric Estimate (Non-Clinical)',
            modeBadge: 'ANTHROPOMETRIC',
            formattedValue: widget.appState
                .formatMass(_bodyResult!.massKg, _bodyResult!.sigmaKg),
            confidence: 0.78,
            equationText: _bodyResult!.equationLatex,
            rawReadings: {
              'Density Bounds': '1010 – 1070 kg/m³',
              'Range':
                  '${_bodyResult!.minMassKg.toStringAsFixed(1)} – ${_bodyResult!.maxMassKg.toStringAsFixed(1)} kg',
            },
            appState: widget.appState,
          ),
        ],
      ],
    );
  }
}
