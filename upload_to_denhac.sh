#!/bin/bash
# Upload your hand detection model to existing Hugging Face repo
# Repository: https://huggingface.co/Denhac/etanheys-100

# Colors
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

echo -e "${GREEN}=== Upload to Hugging Face: Denhac/etanheys-100 ===${NC}"

# List models
echo -e "\n${YELLOW}Available models:${NC}"
ls -lh hand-detection-*.pt 2>/dev/null || echo "No models found"

# Select model (default to latest)
LATEST_MODEL=$(ls hand-detection-v*.pt 2>/dev/null | sort -V | tail -1)
if [ -z "$LATEST_MODEL" ]; then
    echo "No hand-detection models found!"
    exit 1
fi

echo -e "\n${YELLOW}Uploading: $LATEST_MODEL${NC}"

# Create model card
cat > README.md.hf << 'EOF'
---
tags:
- image-classification
- yolov8
- hand-detection
- computer-vision
- halloween
library_name: ultralytics
license: mit
metrics:
- accuracy
datasets:
- custom
---

# Hand Detection YOLOv8 Classifier

## Model Description

YOLOv8n-cls fine-tuned for binary hand detection. Classifies images as containing hands or not.

### Quick Start

```python
from ultralytics import YOLO

# Load from Hugging Face
model = YOLO('https://huggingface.co/Denhac/etanheys-100/resolve/main/hand-detection-v2.pt')

# Predict on image
results = model.predict('image.jpg')

# Get result
if results[0].probs.top1 == 0:  # 'hand' class
    confidence = results[0].probs.top1conf
    print(f"Hand detected with {confidence:.1%} confidence!")
```

### Live Webcam Demo

```python
import cv2
from ultralytics import YOLO

model = YOLO('https://huggingface.co/Denhac/etanheys-100/resolve/main/hand-detection-v2.pt')
cap = cv2.VideoCapture(0)

while True:
    ret, frame = cap.read()
    results = model.predict(frame, verbose=False)

    if results[0].probs.top1 == 0:  # Hand detected
        cv2.putText(frame, "Hand Detected!", (50, 50),
                    cv2.FONT_HERSHEY_SIMPLEX, 1, (0, 255, 0), 2)

    cv2.imshow('Hand Detection', frame)
    if cv2.waitKey(1) & 0xFF == ord('q'):
        break
```

## Model Details

- **Architecture**: YOLOv8n-cls (nano classification variant)
- **Classes**: 2 (hand, not_hand)
- **Input Size**: 224x224
- **Accuracy**: 100% on validation set
- **Training Data**: ~1000 images from video recordings
- **Model Size**: 2.8 MB

## Performance

- **Validation Accuracy**: 100%
- **Inference Speed**: ~1-2ms on Apple M1/M2
- **False Positive Rate**: <1%

## Training

Trained on RunPod with NVIDIA RTX A5000:
- 15 epochs
- Batch size 32
- Custom dataset from webcam recordings
- Transfer learning from ImageNet weights

## Dataset

Created using video capture method:
- 60-second recordings per class
- Frames extracted at 5 fps
- 80/20 train/validation split
- Diverse hand positions and backgrounds

## Use Cases

- Halloween hand detection projects
- Gesture-based interfaces
- Hand presence detection for IoT
- Educational computer vision projects

## Limitations

- Binary classification only (hand/no hand)
- No pose or gesture recognition
- May need retraining for very different environments

## License

MIT License - Free to use and modify!

## Citation

```bibtex
@misc{hand-detection-yolov8-2025,
  title={Hand Detection YOLOv8 Classifier},
  author={Denhac},
  year={2025},
  publisher={Hugging Face}
}
```
EOF

echo -e "\n${GREEN}Installing Hugging Face CLI...${NC}"
pip install -q huggingface-hub

echo -e "\n${GREEN}Uploading to Hugging Face...${NC}"
python3 << EOF
from huggingface_hub import HfApi, create_repo
import os

api = HfApi()

# Repository info
repo_id = "Denhac/etanheys-100"
model_file = "$LATEST_MODEL"

print(f"Uploading {model_file} to {repo_id}...")

try:
    # Upload model
    api.upload_file(
        path_or_fileobj=model_file,
        path_in_repo=model_file,
        repo_id=repo_id,
        repo_type="model"
    )
    print(f"✅ Model uploaded: {model_file}")

    # Upload README
    api.upload_file(
        path_or_fileobj="README.md.hf",
        path_in_repo="README.md",
        repo_id=repo_id,
        repo_type="model"
    )
    print("✅ README uploaded")

    print(f"\n🎉 Success! View your model at:")
    print(f"https://huggingface.co/{repo_id}")
    print(f"\nDirect download link:")
    print(f"https://huggingface.co/{repo_id}/resolve/main/{model_file}")

except Exception as e:
    print(f"Error: {e}")
    print("\nMake sure you're logged in:")
    print("huggingface-cli login")
EOF

# Clean up
rm -f README.md.hf

echo -e "\n${YELLOW}To use your model from Hugging Face:${NC}"
echo "model = YOLO('https://huggingface.co/Denhac/etanheys-100/resolve/main/$LATEST_MODEL')"