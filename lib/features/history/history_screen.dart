import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/state/app_state.dart';
import '../../core/theme/gravitas_theme.dart';
import '../../core/widgets/physics_result_card.dart';

class HistoryScreen extends StatelessWidget {
  final GravitasAppState appState;

  const HistoryScreen({super.key, required this.appState});

  Future<void> _exportJson(BuildContext context) async {
    if (appState.history.isEmpty) return;
    final jsonStr = const JsonEncoder.withIndent('  ')
        .convert(appState.history.map((e) => e.toJson()).toList());
    await Share.share(jsonStr, subject: 'Gravitas Measurement Log (JSON)');
  }

  @override
  Widget build(BuildContext context) {
    final records = appState.history;
    if (records.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.history_toggle_off_rounded,
                  size: 48, color: GravitasTheme.textMuted),
              SizedBox(height: 12),
              Text(
                'No logged measurements yet',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              SizedBox(height: 6),
              Text(
                'Tap "Log" on any physics result card to store its equation, raw sensor readings, and ± σ uncertainty.',
                textAlign: TextAlign.center,
                style: TextStyle(color: GravitasTheme.textSecondary, fontSize: 12),
              ),
            ],
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        Row(
          children: [
            Text(
              '${records.length} Logged Measurements',
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
            ),
            const Spacer(),
            TextButton.icon(
              onPressed: () => _exportJson(context),
              icon: const Icon(Icons.ios_share_rounded, size: 18),
              label: const Text('Export JSON'),
            ),
            IconButton(
              onPressed: appState.clearHistory,
              icon: const Icon(Icons.delete_outline_rounded,
                  color: GravitasTheme.coral),
              tooltip: 'Clear Log',
            ),
          ],
        ),
        const SizedBox(height: 8),
        ...records.map(
          (r) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: PhysicsResultCard(
              title: '${r.mode} · ${r.timestamp.toLocal().toString().substring(0, 16)}',
              modeBadge: r.category.toUpperCase(),
              formattedValue: r.siUnit == 'm'
                  ? appState.formatLength(r.valueSi, r.sigmaSi)
                  : appState.formatMass(r.valueSi, r.sigmaSi),
              confidence: r.confidence,
              equationText: r.equation,
              rawReadings: r.rawInputs,
              appState: appState,
            ),
          ),
        ),
      ],
    );
  }
}
