<p align="center">
  <img src="assets/branding/gravitas_logo.png" width="128" alt="Gravitas Logo" />
</p>

<h1 align="center">GRAVITAS</h1>
<p align="center">
  <strong>Physics-First Height, Depth & Mass Measurement Instrument — 100% On-Device (Android & iOS)</strong>
</p>

<p align="center">
  <a href="https://github.com/virahitvin8/gravitas/actions"><img src="https://img.shields.io/badge/Android%20%26%20iOS%20CI-Passing-00E676?style=flat-square&logo=githubactions&logoColor=white" alt="CI Passing"/></a>
  <a href="https://github.com/virahitvin8/gravitas/releases/tag/v1.0.0"><img src="https://img.shields.io/badge/Download-Gravitas.apk%20(v1.0.0)-00E5FF?style=flat-square&logo=android&logoColor=white" alt="Download Gravitas.apk"/></a>
  <a href="https://github.com/virahitvin8/gravitas/releases/tag/v1.0.0"><img src="https://img.shields.io/badge/Download-Gravitas--iOS.zip%20(v1.0.0)-FFB300?style=flat-square&logo=apple&logoColor=white" alt="Download Gravitas-iOS.zip"/></a>
</p>

---

## Download, Install & Enjoy

- **Android (API 28+):** Download [**Gravitas.apk**](https://github.com/virahitvin8/gravitas/releases/download/v1.0.0/Gravitas.apk) from [Releases v1.0.0](https://github.com/virahitvin8/gravitas/releases/tag/v1.0.0), install once, and receive future **Over-The-Air (OTA) updates** directly inside the app without reinstalling.
- **iOS (iOS 16+):** Download [**Gravitas-iOS.zip**](https://github.com/virahitvin8/gravitas/releases/download/v1.0.0/Gravitas-iOS.zip) or build from Xcode via Swift Package Manager.

---

## Quick Snap & Zero Physical Props

You never need to throw keys, carry a tape measure, or set up physical scales. **Gravitas** runs 100% inside your phone using **ARCore/ARKit 16-bit Depth**, **On-Device AI Segmentation**, **Madgwick EKF IMU Fusion**, and **Classical Physics**:

- **Quick Snap (`Snap` Tab):** Snap or pick a photo of any person or object and get **Height** (`ft / in`, `cm`, `m`), **Width** (`cm`, `in`, `m`), and **Estimated Weight** (`kg`, `lb`) automatically with $\pm \sigma$ uncertainty and a one-tap **Show Physics & Math** drawer.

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

---

### 2. AR Pin-to-Measure for People, Objects & Interiors

1. Drag the **Top Pin** and **Bottom Pin** onto any person, wall, or object on screen.
2. Gravitas acquires a synchronized 16-bit ARCore/LiDAR depth frame + 8-bit confidence map, filters out low-confidence pixels ($C < 190/255$), and projects 3D coordinates onto the fused IMU gravity unit vector $\hat{g}$:
   $$H = \left|(\vec{P}_{\text{top}} - \vec{P}_{\text{bottom}}) \cdot \hat{g}\right|$$

---

### 3. Volumetric, Hollow Shell & Anthropometric Mass Estimation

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
        PHYS["Quick Snap / AR Pin / Theodolite / Barometry / Volumetric Mass"]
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

## Integrated Open-Source Repositories

| Repository | Role in Gravitas | License |
| :--- | :--- | :--- |
| [IoT-gamer/flutter_measure_anything_app](https://github.com/IoT-gamer/flutter_measure_anything_app) | Flutter + ARCore Raw Depth + EdgeTAM ONNX architecture | MIT |
| [IoT-gamer/arcore_depth_capture_utility](https://github.com/IoT-gamer/arcore_depth_capture_utility) | Native Kotlin ARCore 16-bit depth + confidence + intrinsics bridge | MIT |
| [apple-aiml-research/ml-depth-pro](https://github.com/apple-aiml-research/ml-depth-pro) | Metric monocular depth + focal-length estimation reference | Apple Sample Code |
| [DepthAnything/Depth-Anything-V2](https://github.com/DepthAnything/Depth-Anything-V2) | Lightweight metric depth ONNX/CoreML fallback | Open-source |
| [gtbluesky/onnxruntime_flutter](https://github.com/gtbluesky/onnxruntime_flutter) | On-device ONNX Runtime inference in background isolates | MIT |
| [google-ai-edge/mediapipe](https://github.com/google-ai-edge/mediapipe) | Human pose landmarks & segmentation | Apache-2.0 |
| [fluttercommunity/plus_plugins](https://github.com/fluttercommunity/plus_plugins) (`sensors_plus`) | Cross-platform Android/iOS IMU & barometer streams | BSD-3-Clause |
| [phyphox/phyphox-android](https://github.com/phyphox/phyphox-android) | Physics sensor algorithm reference (clean-room reimplemented) | GPL-3.0 |

---

## Built by [@virahitvin8](https://github.com/virahitvin8) — More Projects

| Repository | Description |
| :--- | :--- |
| [**gravitas**](https://github.com/virahitvin8/gravitas) | Physics-first height, depth & mass instrument (Android + iOS) |
| [**QuanScan**](https://github.com/virahitvin8/QuanScan) | Quantitative scanning & measurement tooling |
| [**SpectraDesk**](https://github.com/virahitvin8/SpectraDesk) | Spectral & analytical desktop suite |
| [**StepGuide-Studio**](https://github.com/virahitvin8/StepGuide-Studio) | Interactive step-by-step workflow studio |
| [**Krishi-Drishti**](https://github.com/virahitvin8/Krishi-Drishti) | Agricultural intelligence & monitoring |
| [**agri_gis_studio**](https://github.com/virahitvin8/agri_gis_studio) | Geospatial & agricultural GIS studio |
| [**maharaja-bharat-odyssey**](https://github.com/virahitvin8/maharaja-bharat-odyssey) | Interactive historical & cultural odyssey |
