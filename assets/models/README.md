# On-Device AI Weights (ONNX & Core ML Export)

Large binary model weights are **never** committed to Git. Run the scripts below on a workstation with Python 3.10+ to download and quantize open-source weights for on-device inference.

## 1. Depth-Anything-V2-Small (Metric Monocular Fallback)

```bash
pip install torch torchvision onnx onnxruntime coremltools huggingface_hub
```

```python
import torch
import coremltools as ct
from huggingface_hub import hf_hub_download

# Download Depth-Anything-V2-Small checkpoint
ckpt_path = hf_hub_download(
    repo_id="depth-anything/Depth-Anything-V2-Small",
    filename="depth_anything_v2_vits.pth",
)

# Export to ONNX (Android / onnxruntime_flutter)
# Load into DepthAnythingV2(encoder='vits', features=64, out_channels=[48, 96, 192, 384])
# torch.onnx.export(model, torch.randn(1, 3, 518, 518), "depth_anything_v2_small.onnx", opset_version=17)
```

## 2. EdgeTAM / SAM Interactive Segmentation

Clone `IoT-gamer/flutter_measure_anything_app` or `facebookresearch/EdgeTAM`, export the image encoder and mask decoder to FP16/INT8 ONNX, and place:
- `assets/models/depth_anything_v2_small.onnx`
- `assets/models/edgetam_encoder.onnx`
- `assets/models/edgetam_decoder.onnx`
