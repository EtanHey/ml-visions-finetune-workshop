#!/usr/bin/env python3
"""
Continue training from an existing model with version control.
Allows incremental improvements while keeping model history.
"""
import os
import sys
import subprocess
from datetime import datetime
import shutil


def get_next_version(base_name="best_etan"):
    """Find the next version number for the model."""
    existing_versions = []
    for file in os.listdir('.'):
        if file.startswith(base_name) and file.endswith('.pt'):
            # Extract version number from filename like best_etanv1.pt
            try:
                version_str = file.replace(base_name, '').replace('.pt', '').replace('v', '')
                if version_str:
                    existing_versions.append(int(version_str))
            except:
                pass

    if existing_versions:
        return max(existing_versions) + 1
    return 1


def create_training_script(model_path, output_name, epochs=10):
    """Create a training script for RunPod."""
    script_content = f"""#!/bin/bash
# Training script for {output_name}
# Generated on {datetime.now().strftime('%Y-%m-%d %H:%M')}

echo "=== Continuing training from {model_path} ==="
echo "Output model: {output_name}"

cd /workspace

# Continue training from existing model
yolo classify train \\
    model={model_path} \\
    data=/workspace/hand_cls \\
    epochs={epochs} \\
    batch=32 \\
    device=0 \\
    name={output_name.replace('.pt', '')}

echo "Training complete!"
echo "Model saved to: /workspace/runs/classify/{output_name.replace('.pt', '')}/weights/best.pt"
"""

    script_name = f"train_{output_name.replace('.pt', '')}.sh"
    with open(script_name, 'w') as f:
        f.write(script_content)

    os.chmod(script_name, 0o755)
    return script_name


def main():
    """Main function for continuing training."""
    print("=== Model Version Control & Continued Training ===")

    # List existing models
    print("\nExisting models:")
    models = []
    for file in sorted(os.listdir('.')):
        if file.endswith('.pt') and file != 'yolov8n-cls.pt':
            models.append(file)
            print(f"  {len(models)}. {file}")

    if not models:
        print("No custom models found. Train a model first!")
        return 1

    # Select base model
    print("\nWhich model to continue training from?")
    choice = input(f"Enter number (1-{len(models)}) or model name: ").strip()

    if choice.isdigit() and 1 <= int(choice) <= len(models):
        base_model = models[int(choice) - 1]
    elif choice.endswith('.pt') and os.path.exists(choice):
        base_model = choice
    else:
        print(f"Invalid choice: {choice}")
        return 1

    print(f"\nSelected base model: {base_model}")

    # Get version info
    if 'etan' in base_model:
        base_name = base_model.split('v')[0] if 'v' in base_model else 'best_etan'
        next_version = get_next_version(base_name)
        new_model_name = f"{base_name}v{next_version}.pt"
    else:
        new_model_name = input("Enter name for new model (e.g., best_etanv2.pt): ").strip()
        if not new_model_name.endswith('.pt'):
            new_model_name += '.pt'

    print(f"New model will be: {new_model_name}")

    # Training configuration
    print("\nTraining configuration:")
    epochs = input("Number of epochs (default 10): ").strip()
    epochs = int(epochs) if epochs.isdigit() else 10

    print("\nTraining plan:")
    print(f"  Base model: {base_model}")
    print(f"  New version: {new_model_name}")
    print(f"  Epochs: {epochs}")
    print(f"  Dataset: hand_cls/")

    # Create version log
    log_entry = {
        'timestamp': datetime.now().isoformat(),
        'base_model': base_model,
        'new_model': new_model_name,
        'epochs': epochs,
        'dataset_size': len([f for f in os.listdir('hand_cls/train/hand') if f.endswith('.jpg')]) if os.path.exists('hand_cls/train/hand') else 'unknown'
    }

    # Append to model history
    with open('model_history.log', 'a') as f:
        f.write(f"{log_entry}\n")

    # Generate training script
    script_name = create_training_script(base_model, new_model_name, epochs)
    print(f"\n✅ Created training script: {script_name}")

    print("\n=== Next Steps ===")
    print("1. Upload your model and dataset to RunPod:")
    print(f"   scp -P [PORT] -i ~/.ssh/id_ed25519_runpod {base_model} root@[IP]:/workspace/")
    print(f"   scp -P [PORT] -i ~/.ssh/id_ed25519_runpod {script_name} root@[IP]:/workspace/")
    print("\n2. On RunPod, run the training script:")
    print(f"   bash /workspace/{script_name}")
    print("\n3. Download the improved model:")
    print(f"   scp -P [PORT] root@[IP]:/workspace/runs/classify/{new_model_name.replace('.pt', '')}/weights/best.pt ./{new_model_name}")

    # Option to create upload script
    create_upload = input("\nCreate upload helper script? (y/n): ").lower()
    if create_upload == 'y':
        with open('upload_for_training.sh', 'w') as f:
            f.write(f"""#!/bin/bash
# Upload script for continuing training
# Update PORT and IP with your RunPod values

PORT=10047  # Update this!
IP=203.57.40.104  # Update this!

echo "Uploading model and training script..."
scp -P $PORT -i ~/.ssh/id_ed25519_runpod {base_model} root@$IP:/workspace/
scp -P $PORT -i ~/.ssh/id_ed25519_runpod {script_name} root@$IP:/workspace/
scp -r -P $PORT -i ~/.ssh/id_ed25519_runpod hand_cls root@$IP:/workspace/

echo "Files uploaded! Now SSH in and run:"
echo "bash /workspace/{script_name}"
""")
        os.chmod('upload_for_training.sh', 0o755)
        print("✅ Created upload_for_training.sh - update PORT and IP before running!")

    return 0


if __name__ == "__main__":
    sys.exit(main())