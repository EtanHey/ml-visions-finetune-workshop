#!/usr/bin/env python3
"""
Upload your trained model to Hugging Face Hub.
Makes your model publicly available and easy to share.
"""
import os
import sys
from pathlib import Path


def create_model_card(model_name, accuracy="100%", dataset_size="988"):
    """Create a README.md model card for Hugging Face."""
    return f"""---
tags:
- image-classification
- yolov8
- hand-detection
- computer-vision
library_name: ultralytics
license: mit
metrics:
- accuracy
datasets:
- custom
---

# {model_name}

## Model Description

YOLOv8 classifier fine-tuned for hand detection. Detects whether a hand is visible in an image.

### Model Details
- **Architecture**: YOLOv8n-cls (classification variant)
- **Classes**: 2 (hand, not_hand)
- **Input Size**: 224x224
- **Accuracy**: {accuracy} on validation set
- **Training Data**: {dataset_size} images

## Usage

### With Ultralytics
```python
from ultralytics import YOLO

# Load model
model = YOLO('{model_name}')

# Predict
results = model.predict('image.jpg')

# Get class and confidence
for result in results:
    class_id = result.probs.top1
    confidence = result.probs.top1conf
    class_name = result.names[class_id]
    print(f"{{class_name}}: {{confidence:.2%}}")
```

### With Live Demo
```python
import cv2
from ultralytics import YOLO

model = YOLO('{model_name}')
cap = cv2.VideoCapture(0)

while True:
    ret, frame = cap.read()
    results = model.predict(frame, verbose=False)

    if results[0].probs.top1 == 0:  # 'hand' class
        confidence = results[0].probs.top1conf
        print(f"Hand detected: {{confidence:.1%}}")
```

## Training Details

- **Base Model**: yolov8n-cls.pt (pretrained on ImageNet)
- **Fine-tuning**: 15 epochs with batch size 32
- **Hardware**: NVIDIA RTX A5000 (RunPod)
- **Framework**: Ultralytics YOLOv8

## Dataset

Custom dataset created from webcam recordings:
- **Classes**: hand, not_hand
- **Train**: ~790 images
- **Validation**: ~200 images
- **Collection Method**: 60-second video recordings, frames extracted at 5 fps

## Performance

- **Validation Accuracy**: {accuracy}
- **Inference Speed**: ~1-2ms on Apple M1 (MPS)
- **Model Size**: 3MB

## Limitations

- Trained on limited dataset from single environment
- May need retraining for different lighting conditions
- Binary classification only (hand/not_hand)

## License

MIT License - Feel free to use and modify!

## Citation

If you use this model, please cite:
```
@misc{{hand-detection-yolov8,
  title={{Hand Detection with YOLOv8}},
  author={{Your Name}},
  year={{2025}},
  publisher={{Hugging Face}}
}}
```
"""


def main():
    """Main function to prepare and upload model to Hugging Face."""
    print("=== Upload Model to Hugging Face ===\n")

    # List available models
    models = sorted([f for f in os.listdir('.') if f.endswith('.pt') and 'hand-detection' in f])

    if not models:
        print("No hand-detection models found!")
        return 1

    print("Available models:")
    for i, model in enumerate(models, 1):
        size = os.path.getsize(model) / (1024 * 1024)
        print(f"  {i}. {model} ({size:.1f} MB)")

    # Select model
    choice = input("\nWhich model to upload? (number): ").strip()
    if choice.isdigit() and 1 <= int(choice) <= len(models):
        model_file = models[int(choice) - 1]
    else:
        print("Invalid choice!")
        return 1

    print(f"\nSelected: {model_file}")

    # Get HF username and repo name
    print("\n=== Hugging Face Setup ===")
    print("1. Create account at https://huggingface.co")
    print("2. Get token from https://huggingface.co/settings/tokens")
    print("3. Install: pip install huggingface-hub")

    username = input("\nYour HF username: ").strip()
    repo_name = input("Repository name (default: hand-detection-yolov8): ").strip()
    if not repo_name:
        repo_name = "hand-detection-yolov8"

    model_card = create_model_card(model_file)

    # Save model card
    with open("README.md.hf", "w") as f:
        f.write(model_card)

    print("\n=== Upload Instructions ===")
    print("Run these commands:\n")

    print("# 1. Install Hugging Face CLI")
    print("pip install huggingface-hub")
    print()

    print("# 2. Login to Hugging Face")
    print("huggingface-cli login")
    print()

    print("# 3. Create repository and upload")
    print(f"""python -c "
from huggingface_hub import HfApi, create_repo, upload_file
import os

# Create repo
try:
    create_repo(
        repo_id='{username}/{repo_name}',
        repo_type='model',
        exist_ok=True
    )
    print('Repository created/found')
except Exception as e:
    print(f'Repo exists or error: {{e}}')

# Upload model
api = HfApi()
api.upload_file(
    path_or_fileobj='{model_file}',
    path_in_repo='{model_file}',
    repo_id='{username}/{repo_name}',
    repo_type='model'
)
print('Model uploaded!')

# Upload README
api.upload_file(
    path_or_fileobj='README.md.hf',
    path_in_repo='README.md',
    repo_id='{username}/{repo_name}',
    repo_type='model'
)
print('Model card uploaded!')
"
""")

    print(f"\n=== After Upload ===")
    print(f"Your model will be available at:")
    print(f"https://huggingface.co/{username}/{repo_name}")
    print()
    print("To use it:")
    print(f"model = YOLO('https://huggingface.co/{username}/{repo_name}/resolve/main/{model_file}')")

    # Create upload script
    with open("hf_upload.sh", "w") as f:
        f.write(f"""#!/bin/bash
# Hugging Face upload script
pip install huggingface-hub

python -c "
from huggingface_hub import HfApi, create_repo

# Create repo
create_repo(
    repo_id='{username}/{repo_name}',
    repo_type='model',
    exist_ok=True
)

# Upload files
api = HfApi()
api.upload_file(
    path_or_fileobj='{model_file}',
    path_in_repo='{model_file}',
    repo_id='{username}/{repo_name}',
    repo_type='model'
)
api.upload_file(
    path_or_fileobj='README.md.hf',
    path_in_repo='README.md',
    repo_id='{username}/{repo_name}',
    repo_type='model'
)
print('✅ Upload complete!')
print('View at: https://huggingface.co/{username}/{repo_name}')
"
""")
    os.chmod("hf_upload.sh", 0o755)
    print("\n✅ Created hf_upload.sh - run this after logging in!")

    return 0


if __name__ == "__main__":
    sys.exit(main())