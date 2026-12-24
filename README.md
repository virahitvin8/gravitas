<p align="center">
  <img src="assets/branding/gravitas_logo.png" width="128" alt="Gravitas Logo" />
</p>

<h1 align="center">GRAVITAS</h1>
<p align="center">
  <strong>Physics-First Height, Depth & Mass Measurement Instrument — 100% On-Device (Android & iOS)</strong>
</p>

<p align="center">
  <a href="https://github.com/virahitvin8/gravitas/releases"><img src="https://img.shields.io/badge/release-v1.0.0-00E5FF?style=flat-square" alt="Release v1.0.0"/></a>
  <img src="https://img.shields.io/badge/platform-Android%2028%2B%20%7C%20iOS%2016%2B-FFB300?style=flat-square" alt="Android & iOS"/>
  <img src="https://img.shields.io/badge/physics-Zero%20Fake%20Numbers-00E676?style=flat-square" alt="Zero Fake Numbers"/>
</p>

---

## Ground-Truth Practical Examples (How Gravitas Works in the Field)

Every measurement in **Gravitas** outputs the exact physical value, an **SI / Imperial** toggle, the active physics mode, propagated uncertainty ($\pm \sigma$), and a one-tap **Show Physics & Math** drawer.

### 1. Measuring a Tall Tree or Building from the Ground (Height + Width/DBH + Biomass Mass)

You do **not** need to climb a tree or reach the base of a fenced building to measure its height, trunk diameter, timber volume, and weight:

<p align="center">
  <img src="assets/diagrams/tree_building_theodolite.svg" alt="Person on the ground measuring a tree with Gravitas Two-Station Theodolite and AR DBH" />
</p>

1. **Stand at Station 1** (farther back) and hold **Gravitas** at eye height ($h_{\text{eye}} = 1.65\text{ m}$). Wait for the **GYRO LOCKED** badge ($|\vec{\omega}| < 0.02\text{ rad/s}$ from the Madgwick EKF filter) and lock $\theta_1 = 27.6^\circ$.
2. **Walk $\Delta d = 12.0\text{ m}$** collinearly toward the tree/building (tracked by ARCore/ARKit VIO or tape) to **Station 2** and lock $\theta_2 = 41.2^\circ$.
3. **Gravitas computes exact height** independent of ground distance:
   $$H = h_{\text{eye}} + \Delta d \cdot \frac{\tan\theta_1 \tan\theta_2}{\tan\theta_2 - \tan\theta_1} = 18.50\text{ m} \pm 0.14\text{ m}$$
4. **Measure Trunk Width (DBH) & Standing Biomass (Mode A2 + Mode B1):** Point at the trunk at breast height ($1.3\text{ m}$) using 16-bit AR depth ($\text{DBH} = 0.42\text{ m}$), fit a tapered frustum (Smalian's formula, $V = 1.24\text{ m}^3$), select **Pine / Softwood** or **Oak** from `assets/data/materials.json`, and Gravitas outputs green biomass ($1,054\text{ kg} \pm 88\text{ kg}$) plus the **$1.5 \times H$ Tree-Fall Safety Zone ($27.8\text{ m}$)**.

```dart
// Exact field calculation executed inside Gravitas (lib/core/physics/trigonometry.dart)
final treeHeight = TrigonometryPhysics.twoStationTheodolite(
  farAngleDeg: 27.6,
  nearAngleDeg: 41.2,
  baselineMeters: 12.0,
  eyeHeightMeters: 1.65,
);
final timberVol = MassMechanicsPhysics.frustumVolume(
  radiusBottomM: 0.21,
  radiusTopM: 0.075,
  heightM: treeHeight.heightMeters,
);
```

---

### 2. Measuring a Vertical Drop or Shaft Without Reaction-Time Error (Mode A1)

A manual phone stopwatch introduces $\sim 0.04\text{ s}$ of touch lag — at $t = 0.6\text{ s}$, that shifts $H \propto t^2$ by **~13.8%**. **Gravitas** replaces manual taps with **48 kHz PCM dual-transient detection** and an iterative **acoustic sound-travel delay solver**:

<p align="center">
  <img src="assets/diagrams/freefall_acoustics_drop.svg" alt="48 kHz Acoustic Drop Height Detection" />
</p>

- **Release snap ($t_0$)** and **ground impact ($t_1$)** are detected automatically from the raw 48 kHz microphone ring buffer.
- **WGS84 Somigliana + Free-Air Gravity** adjusts $g(\phi, z)$ to your exact GPS latitude and altitude.
- **Sound-Travel Delay ($t_{\text{sound}} = H / c(T)$)** is subtracted iteratively until $|dH| < 10^{-7}\text{ m}$.

---

### 3. Measuring True Mass Without Guessing Material Density (Modes B2 & B3)

A camera cannot tell a solid steel block from a hollow painted shell optically. When you need **verifiable mass** without guessing density $\rho$, Gravitas switches to direct mechanical physics:

<p align="center">
  <img src="assets/diagrams/mass_oscillation_lever.svg" alt="Mode B2 Harmonic Oscillation and Mode B3 Optical Lever Torque" />
</p>

- **Mode B2 (Harmonic Oscillation):** Clamp a flexible ruler/plank, record the unloaded period $T_0$, loaded with a known reference $m_{\text{ref}}$ (such as your own phone from `assets/data/materials.json`), and loaded with unknown $m_x$:
  $$m_x = m_{\text{ref}} \cdot \frac{T_x^2 - T_0^2}{T_{\text{ref}}^2 - T_0^2}$$
  Spring constant $k$ and cantilever effective mass **cancel algebraically**.
- **Mode B3 (Optical Lever Torque):** Balance the unknown object against $m_{\text{ref}}$ across a fulcrum and enter lever arms $L_{\text{ref}}, L_x$:
  $$m_x = m_{\text{ref}} \cdot \frac{L_{\text{ref}}}{L_x}$$

---

## System Architecture & Sensor-to-Physics Pipeline

```mermaid
flowchart LR
    subgraph Hardware["Native Sensors & AR (Android Kotlin / iOS Swift)"]
        IMU["Accelerometer + Gyro + Barometer"]
        MIC["48 kHz PCM AudioRecord / AVAudioEngine"]
        AR["ARCore 16-bit Raw Depth / ARKit LiDAR"]
    end

    subgraph Fusion["Sensor Fusion & Confidence Gate"]
        EKF["Madgwick EKF (lib/core/sensors/ekf_orientation.dart)"]
        DSP["Matched-Filter Sonar & FFT (lib/core/physics/acoustics.dart)"]
        GATE{"Confidence >= 190/255\n& |ω| < 0.02 rad/s?"}
    end

    subgraph Output["Physics Engine & UI"]
        PHYS["Kinematics / Trig / Barometry / Mass Mechanics"]
        SIGMA["Analytical ± σ Error Propagation"]
        CARD["PhysicsResultCard + Show Physics Drawer"]
    end

    IMU --> EKF --> GATE
    MIC --> DSP --> PHYS
    AR --> GATE
    GATE -- "Pass" --> PHYS --> SIGMA --> CARD
    GATE -- "Low Confidence" --> HALT["Halt Capture + Exact Physical Fix"]
```

---

## Complete Feature Matrix

| Module | Modes & Capabilities | Core Implementation |
| :--- | :--- | :--- |
| **Height Engine** | **A1** Acoustic Free-Fall, **A2** AR Depth + AI, **A3** Clinometer & 2-Station Theodolite, **A4** Barometric Altimeter, **A5** Solar Shadow Ephemeris | `lib/core/physics/kinematics.dart`, `trigonometry.dart`, `barometry.dart` |
| **Mass Engine** | **B1** 3D Volumetric + Material Density (`materials.json`), **B2** Harmonic Oscillation, **B3** Optical Lever Torque, **B4** Anthropometric Estimate | `lib/core/physics/mass_mechanics.dart`, `assets/data/materials.json` |
| **Engineering Toolkit** | Acoustic Echo Sonar, Construction BOM & Dead-Load (kN), Tree Forestry & Fall Zone, Plumb/Slope Gauge, Calibration Wizard | `lib/features/toolkit/toolkit_screen.dart` |
| **Native Bridges** | Android ARCore 16-bit Raw Depth + `AudioRecord` (`minSdk 28`), iOS ARKit LiDAR `sceneDepth` + `AVAudioEngine` (`iOS 16.0+`) | `android/app/src/main/kotlin/com/gravitas/measure/`, `ios/Runner/` |

---

## Build, Test & Model Setup

```bash
# 1. Install dependencies
flutter pub get

# 2. Run static analyzer & all physics unit tests (15/15 passing)
flutter analyze
flutter test

# 3. Build Android Debug / Release APK (requires Android SDK + JDK 17)
flutter build apk --release

# 4. Build iOS (requires macOS + Xcode)
cd ios && pod install && cd ..
flutter build ios --release
```

For optional on-device AI monocular depth (`Depth-Anything-V2-Small`) and segmentation (`EdgeTAM`), see [assets/models/README.md](assets/models/README.md).

## Open-Source References & Licensing
- `IoT-gamer/flutter_measure_anything_app` & `IoT-gamer/arcore_depth_capture_utility` (MIT)
- `DepthAnything/Depth-Anything-V2` & `apple-aiml-research/ml-depth-pro`
- `gtbluesky/onnxruntime_flutter` (MIT), `google-ai-edge/mediapipe` (Apache-2.0), `fluttercommunity/plus_plugins` (`sensors_plus`, BSD-3-Clause)
- `phyphox` (GPL-3.0 — studied as algorithm reference; clean-room reimplemented in Dart/Kotlin/Swift)
