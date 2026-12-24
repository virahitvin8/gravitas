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
  <img src="https://img.shields.io/badge/physics-Zero%20Props%20%7C%20Zero%20Fake%20Numbers-00E676?style=flat-square" alt="Zero Props"/>
</p>

---

## Zero Physical Props — Everything Runs Inside the Phone

You never need to throw keys, drop objects, carry a tape measure, or set up physical scales. **Gravitas** combines **ARCore/ARKit 16-bit Depth**, **On-Device AI Segmentation**, **Madgwick EKF IMU Fusion**, and **Classical Physics** inside your phone. Point, pin two points on screen, and read the exact physical result with propagated $\pm \sigma$ uncertainty.

---

## Ground-Truth Practical Examples

### 1. Measuring a Tall Tree or Building from the Ground (Height + Width/DBH + Biomass Mass)

<p align="center">
  <img src="assets/diagrams/tree_building_theodolite.svg" alt="Person on the ground measuring a tree with Gravitas Two-Station Theodolite and AR DBH" />
</p>

1. **Stand at Station 1** holding **Gravitas** at eye height ($h_{\text{eye}} = 1.65\text{ m}$). Wait for **GYRO LOCKED** ($|\vec{\omega}| < 0.02\text{ rad/s}$) and pin $\theta_1 = 27.6^\circ$.
2. **Walk $\Delta d = 12.0\text{ m}$** toward the target (tracked by AR VIO) to **Station 2** and pin $\theta_2 = 41.2^\circ$.
3. **Gravitas computes exact height** without reaching the base:
   $$H = h_{\text{eye}} + \Delta d \cdot \frac{\tan\theta_1 \tan\theta_2}{\tan\theta_2 - \tan\theta_1} = 18.50\text{ m} \pm 0.14\text{ m}$$
4. **Pin Trunk Width (DBH) & Standing Biomass:** Pin the trunk at breast height ($1.3\text{ m}$) using 16-bit AR depth ($\text{DBH} = 0.42\text{ m}$), fit a tapered frustum ($V = 1.24\text{ m}^3$), select **Pine / Oak** from `assets/data/materials.json`, and Gravitas outputs green biomass ($1,054\text{ kg} \pm 88\text{ kg}$) plus the **$1.5 \times H$ Tree-Fall Safety Zone ($27.8\text{ m}$)**.

```dart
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

### 2. AR Pin-to-Measure for People, Objects & Interiors (Camera + 16-bit Depth + Gravity Vector)

1. Drag the **Top Pin** and **Bottom Pin** onto any person, wall, or object on screen.
2. Gravitas acquires a synchronized 16-bit ARCore/LiDAR depth frame + 8-bit confidence map, filters out low-confidence pixels ($C < 190/255$), and back-projects 3D coordinates using camera intrinsics $(f_x, f_y, c_x, c_y)$.
3. Projects onto the fused IMU gravity unit vector $\hat{g}$ so camera tilt never distorts vertical height:
   $$H = \left|(\vec{P}_{\text{top}} - \vec{P}_{\text{bottom}}) \cdot \hat{g}\right|$$

---

### 3. Volumetric, Hollow Shell & Anthropometric Mass Estimation (No Physical Scales)

- **3D Volumetric + Material Density:** Compute enclosed volume $V$ from AR-pinned dimensions (Box, Cylinder, Frustum, or Hollow Shell $V_{\text{outer}} - V_{\text{inner}}$) and multiply by verified material density bounds $[\rho_{\min}, \rho_{\text{typ}}, \rho_{\max}]$ in `assets/data/materials.json`:
  $$m = \rho \cdot V \cdot f_{\text{fill}}$$
- **Anthropometric Body Mass:** Estimates human body volume from silhouette height and shoulder/waist/hip breadth with validated density bounds ($1.01\text{–}1.07\text{ g/cm}^3$, explicitly labeled non-clinical).

---

## System Architecture & Sensor-to-Physics Pipeline

```mermaid
flowchart LR
    subgraph Hardware["Native Sensors & AR (Android Kotlin / iOS Swift)"]
        IMU["Accelerometer + Gyro + Barometer"]
        AR["ARCore 16-bit Raw Depth / ARKit LiDAR"]
        GPS["GPS Latitude & Altitude"]
    end

    subgraph Fusion["Sensor Fusion & Confidence Gate"]
        EKF["Madgwick EKF (lib/core/sensors/ekf_orientation.dart)"]
        GATE{"Confidence >= 190/255\n& |ω| < 0.02 rad/s?"}
    end

    subgraph Output["Physics Engine & UI"]
        PHYS["AR Pin / Theodolite / Barometry / Volumetric Mass"]
        SIGMA["Analytical ± σ Error Propagation"]
        CARD["PhysicsResultCard + Show Physics Drawer"]
    end

    IMU --> EKF --> GATE
    AR --> GATE
    GPS --> PHYS
    GATE -- "Pass" --> PHYS --> SIGMA --> CARD
    GATE -- "Low Confidence" --> HALT["Halt Capture + Exact Physical Fix"]
```

---

## Build & Verify

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```
