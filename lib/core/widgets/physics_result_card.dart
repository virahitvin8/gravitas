import 'package:flutter/material.dart';
import '../state/app_state.dart';
import '../theme/gravitas_theme.dart';

/// Mandatory Physics Honesty Card: displays measured value, SI/Imperial unit toggle,
/// active physics mode, confidence / error margin (± sigma), and expandable
/// "Show Physics & Math" drawer.
class PhysicsResultCard extends StatefulWidget {
  final String title;
  final String modeBadge;
  final String formattedValue;
  final double confidence; // 0..1
  final String equationText;
  final Map<String, String> rawReadings;
  final String? lowConfidenceFix;
  final GravitasAppState appState;
  final VoidCallback? onSave;

  const PhysicsResultCard({
    super.key,
    required this.title,
    required this.modeBadge,
    required this.formattedValue,
    required this.confidence,
    required this.equationText,
    required this.rawReadings,
    required this.appState,
    this.lowConfidenceFix,
    this.onSave,
  });

  @override
  State<PhysicsResultCard> createState() => _PhysicsResultCardState();
}

class _PhysicsResultCardState extends State<PhysicsResultCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final isLowConf = widget.confidence < 0.65 || widget.lowConfidenceFix != null;
    final badgeColor = isLowConf ? GravitasTheme.coral : GravitasTheme.emerald;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: GravitasTheme.cyan.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: GravitasTheme.cyan.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Text(
                    widget.modeBadge,
                    style: const TextStyle(
                      color: GravitasTheme.cyan,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const Spacer(),
                InkWell(
                  onTap: widget.appState.toggleUnitSystem,
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: GravitasTheme.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: GravitasTheme.border),
                    ),
                    child: Text(
                      widget.appState.unitSystem == UnitSystem.si ? 'SI' : 'IMP',
                      style: const TextStyle(
                        color: GravitasTheme.amber,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: badgeColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text(
                    '${(widget.confidence * 100).round()}% CONF',
                    style: TextStyle(
                      color: badgeColor,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              widget.title,
              style: const TextStyle(
                color: GravitasTheme.textSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              widget.formattedValue,
              style: GravitasTheme.monoReadout.copyWith(fontSize: 24),
            ),
            if (widget.lowConfidenceFix != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: GravitasTheme.coral.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: GravitasTheme.coral.withValues(alpha: 0.4),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.warning_amber_rounded,
                        color: GravitasTheme.coral, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        widget.lowConfidenceFix!,
                        style: const TextStyle(
                          color: GravitasTheme.textPrimary,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 10),
            Row(
              children: [
                TextButton.icon(
                  onPressed: () => setState(() => _expanded = !_expanded),
                  icon: Icon(
                    _expanded ? Icons.expand_less : Icons.functions_rounded,
                    size: 18,
                    color: GravitasTheme.cyan,
                  ),
                  label: Text(
                    _expanded ? 'Hide Physics & Math' : 'Show Physics & Math',
                    style: const TextStyle(
                      color: GravitasTheme.cyan,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const Spacer(),
                if (widget.onSave != null)
                  TextButton.icon(
                    onPressed: widget.onSave,
                    icon: const Icon(Icons.bookmark_add_outlined,
                        size: 18, color: GravitasTheme.amber),
                    label: const Text(
                      'Log',
                      style: TextStyle(
                        color: GravitasTheme.amber,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
            if (_expanded) ...[
              const Divider(color: GravitasTheme.border),
              const SizedBox(height: 6),
              Text(
                widget.equationText,
                style: GravitasTheme.monoReadout.copyWith(
                  fontSize: 13,
                  color: GravitasTheme.cyan,
                ),
              ),
              const SizedBox(height: 8),
              ...widget.rawReadings.entries.map(
                (e) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        e.key,
                        style: const TextStyle(
                          color: GravitasTheme.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                      Text(
                        e.value,
                        style: GravitasTheme.monoReadout.copyWith(fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
