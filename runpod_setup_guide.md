# RunPod Hand Detection Training - Setup Guide

## Safe to Share Instructions (No Personal Info)

### What We Built
A custom AI model that detects hands in real-time using YOLOv8 image classification, trained on RunPod GPUs.

### Prerequisites
- RunPod account with $10 credit
- SSH key pair (we created one with `ssh-keygen -t ed25519`)
- Dataset created with `capture_and_prepare.py` (~300 images)

### Key Steps That Worked

#### 1. SSH Key Setup
```bash
# Create SSH key without passphrase (easier for workshop)
ssh-keygen -t ed25519 -C "your-email" -f ~/.ssh/id_ed25519_runpod -N ""

# Get public key to add to RunPod
cat ~/.ssh/id_ed25519_runpod.pub
```

#### 2. RunPod Configuration
- Add SSH public key to RunPod Settings → SSH Keys
- Create RTX A5000 pod with PyTorch 2.4 template
- Use network storage mounted at `/workspace`

#### 3. Connection Issues & Solutions

**Problem**: SCP/rsync failed with RunPod's SSH proxy
```bash
# This DIDN'T work:
scp -r hand_cls pod-id@ssh.runpod.io:/workspace/
```

**Solution**: Use direct IP connection from RunPod dashboard
```bash
# This WORKED:
# First, add host key to known_hosts
ssh-keyscan -p [PORT] -H [IP] >> ~/.ssh/known_hosts

# Then upload using direct IP
scp -r -P [PORT] -i ~/.ssh/id_ed25519_runpod hand_cls root@[IP]:/workspace/
```

#### 4. Training Command
```bash
# In RunPod terminal (keep on ONE line!)
yolo classify train model=yolov8n-cls.pt data=/workspace/hand_cls epochs=15 batch=32 device=0
```

### Important Tips
1. **Two Terminals**: Keep LOCAL and RUNPOD terminals separate
2. **Direct IP Works Better**: Use the secondary SSH option from RunPod dashboard
3. **Single Line Commands**: YOLO commands must be on one line or parameters get ignored
4. **Stop Pod After Use**: Charges accumulate by the minute!

### File Transfer Methods That Work
1. ✅ Direct IP with SCP: `scp -r -P [port] -i ~/.ssh/key_file hand_cls root@[ip]:/workspace/`
2. ❌ RunPod SSH proxy: Often fails with subsystem errors
3. ❌ Rsync: Fails with tag errors on RunPod proxy

### Verification Commands
```bash
# Check dataset uploaded (in RunPod terminal)
find /workspace/hand_cls -name "*.jpg" | wc -l  # Should show ~300

# Check GPU available
nvidia-smi

# Check PyTorch CUDA
python3 -c "import torch; print(torch.cuda.is_available())"
```

### Download Trained Model
```bash
# From LOCAL terminal
scp -P [PORT] -i ~/.ssh/id_ed25519_runpod root@[IP]:/workspace/runs/classify/train/weights/best.pt ./
```

### Common Issues
- **"Permission denied"**: SSH key not added to RunPod before creating pod
- **"subsystem request failed"**: Use direct IP instead of RunPod proxy
- **"data argument missing"**: YOLO command split across lines - keep on one line

### No Personal Information Included
- Replace [IP], [PORT], [pod-id] with your actual values
- SSH keys shown are examples only
- No passwords or private keys included