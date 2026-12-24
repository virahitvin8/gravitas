import 'package:flutter/material.dart';
import 'core/physics/material_db.dart';
import 'core/sensors/ar_depth_bridge.dart';
import 'core/sensors/sensor_hub.dart';
import 'core/services/ota_updater.dart';
import 'core/state/app_state.dart';
import 'core/theme/gravitas_theme.dart';
import 'features/height/height_screen.dart';
import 'features/history/history_screen.dart';
import 'features/snap/quick_snap_screen.dart';
import 'features/toolkit/toolkit_screen.dart';
import 'features/weight/weight_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const GravitasApp());
}

class GravitasApp extends StatefulWidget {
  const GravitasApp({super.key});

  @override
  State<GravitasApp> createState() => _GravitasAppState();
}

class _GravitasAppState extends State<GravitasApp> {
  final GravitasAppState _appState = GravitasAppState();
  final SensorHub _sensorHub = SensorHub();
  final ArDepthBridge _arBridge = ArDepthBridge();
  int _tabIndex = 0;
  OtaReleaseInfo? _availableUpdate;
  double? _downloadProgress;

  @override
  void initState() {
    super.initState();
    _initServices();
  }

  Future<void> _initServices() async {
    try {
      final db = await MaterialDatabase.loadFromAssets();
      _appState.materialDb = db;
    } catch (_) {
      // Handled gracefully if assets not yet bundled in unit-test harness
    }
    await _sensorHub.startImuAndBarometer();
    final update = await OtaUpdater.checkForUpdate();
    if (update != null && mounted) {
      setState(() => _availableUpdate = update);
    }
  }

  Future<void> _installOtaUpdate() async {
    final url = _availableUpdate?.androidApkUrl;
    if (url == null) return;
    setState(() => _downloadProgress = 0.01);
    await OtaUpdater.downloadAndInstallAndroid(
      url,
      onProgress: (p) {
        if (mounted) setState(() => _downloadProgress = p);
      },
    );
    if (mounted) setState(() => _downloadProgress = null);
  }

  @override
  void dispose() {
    _sensorHub.dispose();
    _appState.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _appState,
      builder: (context, _) {
        return MaterialApp(
          title: 'Gravitas',
          debugShowCheckedModeBanner: false,
          theme: GravitasTheme.darkTheme(),
          home: Scaffold(
            appBar: AppBar(
              title: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.asset(
                      'assets/branding/gravitas_logo.png',
                      width: 30,
                      height: 30,
                      errorBuilder: (_, __, ___) => const Icon(
                        Icons.straighten_rounded,
                        color: GravitasTheme.cyan,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Text('GRAVITAS'),
                  const SizedBox(width: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: GravitasTheme.cyan.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Text(
                      'v${OtaUpdater.currentVersion}',
                      style: TextStyle(
                        color: GravitasTheme.cyan,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ),
                ],
              ),
              actions: [
                if (_availableUpdate != null)
                  IconButton(
                    tooltip: 'OTA Update ${_availableUpdate!.tagName}',
                    onPressed: _installOtaUpdate,
                    icon: const Icon(
                      Icons.system_update_rounded,
                      color: GravitasTheme.emerald,
                    ),
                  ),
                TextButton(
                  onPressed: _appState.toggleUnitSystem,
                  child: Text(
                    _appState.unitSystem == UnitSystem.si
                        ? 'SI (m/kg)'
                        : 'IMP (ft/lb)',
                    style: const TextStyle(
                      color: GravitasTheme.amber,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
            body: Column(
              children: [
                if (_availableUpdate != null)
                  Container(
                    width: double.infinity,
                    color: GravitasTheme.emerald.withValues(alpha: 0.14),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    child: Row(
                      children: [
                        const Icon(Icons.system_update_alt_rounded,
                            color: GravitasTheme.emerald, size: 18),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _downloadProgress != null
                                ? 'Downloading OTA ${(_downloadProgress! * 100).round()}%...'
                                : 'OTA Update ${_availableUpdate!.tagName} ready',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (_downloadProgress == null)
                          TextButton(
                            onPressed: _installOtaUpdate,
                            child: const Text(
                              'Update Now',
                              style: TextStyle(
                                color: GravitasTheme.emerald,
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                Expanded(
                  child: IndexedStack(
                    index: _tabIndex,
                    children: [
                      QuickSnapScreen(
                        appState: _appState,
                        sensorHub: _sensorHub,
                        arBridge: _arBridge,
                      ),
                      HeightScreen(
                        appState: _appState,
                        sensorHub: _sensorHub,
                        arBridge: _arBridge,
                      ),
                      WeightScreen(appState: _appState),
                      ToolkitScreen(
                          appState: _appState, sensorHub: _sensorHub),
                      HistoryScreen(appState: _appState),
                    ],
                  ),
                ),
              ],
            ),
            bottomNavigationBar: NavigationBar(
              selectedIndex: _tabIndex,
              onDestinationSelected: (i) => setState(() => _tabIndex = i),
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.camera_alt_rounded),
                  label: 'Snap',
                ),
                NavigationDestination(
                  icon: Icon(Icons.height_rounded),
                  label: 'Height',
                ),
                NavigationDestination(
                  icon: Icon(Icons.scale_rounded),
                  label: 'Mass',
                ),
                NavigationDestination(
                  icon: Icon(Icons.precision_manufacturing_rounded),
                  label: 'Toolkit',
                ),
                NavigationDestination(
                  icon: Icon(Icons.history_rounded),
                  label: 'Log',
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
