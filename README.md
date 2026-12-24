<p align="center">
  <img src="assets/branding/gravitas_logo.png" width="128" alt="Gravitas Logo" />
</p>

# Gravitas — Physics-First Height, Depth & Mass Instrument (Android & iOS)

**Gravitas** is a 100% on-device, offline-first mobile physics instrument for **Android (API 28+)** and **iOS (iOS 16+)**. Every measurement outputs the measured value, SI/Imperial toggle, active physics mode, propagated uncertainty ($\pm \sigma$), and a one-tap **Show Physics & Math** breakdown.

## Height Engine (Modes A1–A5)
- **Mode A1 (Precision Free-Fall Drop):** 48 kHz dual-transient acoustic trigger, WGS84 Somigliana + free-air local gravity $g(\phi, z)$, iterative sound-travel delay solver ($t_{\text{sound}} = H/c(T)$), and optional quadratic air drag.
- **Mode A2 (AR Depth + AI Segmentation):** Synchronized 16-bit ARCore Raw Depth / ARKit LiDAR `sceneDepth` + 8-bit confidence map ($C \ge 190/255$) + gravity-aligned height $H = |(\vec{P}_{\text{top}} - \vec{P}_{\text{bottom}}) \cdot \hat{g}|$.
- **Mode A3 (Clinometer & Two-Station Theodolite):** Madgwick/EKF pitch-roll-gravity fusion with gyro-stability lock ($|\vec{\omega}| < 0.02\text{ rad/s}$).
- **Mode A4 (Barometric Differential Altimeter):** Hypsometric pressure-altitude $\Delta H = \frac{RT}{Mg}\ln(P_1/P_2)$ over a 2-second low-pass window.
- **Mode A5 (Solar Shadow Ephemeris):** NOAA solar elevation $\alpha$ from GPS + UTC timestamp, solving $H = L \tan(\alpha)$.

## Weight & Mass Engine (Modes B1–B4)
- **Mode B1 (Volumetric + Material Density):** $m = \rho V f_{\text{fill}}$ with offline density bounds $[\rho_{\min}, \rho_{\text{typ}}, \rho_{\max}]$ in `assets/data/materials.json`.
- **Mode B2 (Harmonic Oscillation):** $m_x = m_{\text{ref}}\frac{T_x^2 - T_0^2}{T_{\text{ref}}^2 - T_0^2}$ (spring constant $k$ cancels algebraically).
- **Mode B3 (Optical Lever Torque):** $m_x = m_{\text{ref}}\frac{L_{\text{ref}}}{L_x}$.
- **Mode B4 (Anthropometric Optical Estimate):** Non-clinical silhouette volume with $1.01\text{–}1.07\text{ g/cm}^3$ density bounds.

## Verification

```bash
flutter pub get
flutter analyze
flutter test
```

## Open-Source References & Licensing
- `IoT-gamer/flutter_measure_anything_app` & `IoT-gamer/arcore_depth_capture_utility` (MIT)
- `DepthAnything/Depth-Anything-V2` & `apple-aiml-research/ml-depth-pro`
- `gtbluesky/onnxruntime_flutter` (MIT), `google-ai-edge/mediapipe` (Apache-2.0), `fluttercommunity/plus_plugins` (`sensors_plus`, BSD-3-Clause)
- `phyphox` (GPL-3.0 — studied as algorithm reference; clean-room reimplemented in Dart/Kotlin/Swift)
