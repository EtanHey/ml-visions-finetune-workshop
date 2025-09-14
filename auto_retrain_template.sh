#!/bin/bash
# ============================================================================
# AUTO RETRAIN TEMPLATE - Automated model training pipeline for RunPod
# ============================================================================
# This script automates the entire retraining workflow:
# 1. Uploads your dataset and model to RunPod
# 2. Trains a new version
# 3. Downloads the improved model
# 4. Automatically increments version numbers (v1 → v2 → v3)
#
# USAGE:
#   ./auto_retrain.sh          # Default 15 epochs
#   ./auto_retrain.sh 30       # Custom epoch count
#
# ============================================================================

# ============================================================================
# CONFIGURATION - YOU MUST UPDATE THESE VALUES!
# ============================================================================
# Get these values from your RunPod dashboard:
# 1. Go to runpod.io and find your running pod
# 2. Look for "SSH Connection" section
# 3. You'll see something like:
#    ssh root@123.45.67.89 -p 12345 -i ~/.ssh/id_ed25519
#    OR
#    ssh abc123def456@ssh.runpod.io -i ~/.ssh/id_ed25519
#
# Extract the IP and PORT from your connection string:
# ============================================================================

# REPLACE THESE WITH YOUR ACTUAL VALUES FROM RUNPOD:
RUNPOD_IP="YOUR_IP_HERE"        # Example: "203.57.40.104" or "ssh.runpod.io"
RUNPOD_PORT="YOUR_PORT_HERE"    # Example: "10047" (often 5 digits)
SSH_KEY="~/.ssh/YOUR_KEY_HERE"  # Example: "~/.ssh/id_ed25519_runpod"

# If using RunPod SSH proxy (pod-id@ssh.runpod.io), use this format instead:
# RUNPOD_USER="your-pod-id@ssh.runpod.io"  # Example: "2hz3mhybqegonu-64411409@ssh.runpod.io"
# Then modify the scp/ssh commands below to use: $RUNPOD_USER instead of root@$RUNPOD_IP

# ============================================================================
# SCRIPT CONFIGURATION (usually don't need to change these)
# ============================================================================
EPOCHS=${1:-15}                 # Default training epochs
MODEL_PREFIX="best_etan"        # Your model naming convention
BASE_PRETRAINED="yolov8n-cls.pt" # Base YOLO model

# Colors for terminal output
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m' # No Color

# ============================================================================
# VALIDATION - Check if configuration is updated
# ============================================================================
if [[ "$RUNPOD_IP" == "YOUR_IP_HERE" ]] || [[ "$RUNPOD_PORT" == "YOUR_PORT_HERE" ]]; then
    echo -e "${RED}ERROR: You must update the RUNPOD_IP and RUNPOD_PORT values!${NC}"
    echo "Edit this script and replace:"
    echo "  RUNPOD_IP with your actual RunPod IP address"
    echo "  RUNPOD_PORT with your actual RunPod port number"
    echo "  SSH_KEY with your SSH key path"
    echo ""
    echo "Find these in your RunPod dashboard under 'SSH Connection'"
    exit 1
fi

echo -e "${GREEN}=== Automated Model Retraining ===${NC}"

# ============================================================================
# FIND LATEST MODEL VERSION
# ============================================================================
# This automatically finds your latest model (v1, v2, v3, etc.)
# and determines the next version number
LATEST_MODEL=$(ls ${MODEL_PREFIX}*.pt 2>/dev/null | sort -V | tail -1)
if [ -z "$LATEST_MODEL" ]; then
    echo "No existing model found. Starting from base pretrained model."
    BASE_MODEL="$BASE_PRETRAINED"
    NEXT_VERSION="${MODEL_PREFIX}v1.pt"
else
    echo "Latest model found: $LATEST_MODEL"
    # Extract version number and increment
    VERSION=$(echo $LATEST_MODEL | sed "s/${MODEL_PREFIX}v//" | sed 's/.pt//')
    NEXT_VERSION_NUM=$((VERSION + 1))
    BASE_MODEL=$LATEST_MODEL
    NEXT_VERSION="${MODEL_PREFIX}v${NEXT_VERSION_NUM}.pt"
fi

# ============================================================================
# DISPLAY TRAINING PLAN
# ============================================================================
echo -e "${YELLOW}Training plan:${NC}"
echo "  Base model: $BASE_MODEL"
echo "  New version: $NEXT_VERSION"
echo "  Epochs: $EPOCHS"

# Count dataset images
IMAGE_COUNT=$(find hand_cls -name "*.jpg" 2>/dev/null | wc -l)
echo "  Dataset size: $IMAGE_COUNT images"

if [ $IMAGE_COUNT -eq 0 ]; then
    echo -e "${RED}ERROR: No images found in hand_cls/ directory${NC}"
    echo "Run 'python3 capture_and_prepare.py' first to create your dataset"
    exit 1
fi

# ============================================================================
# STEP 1: UPLOAD DATASET AND MODEL
# ============================================================================
echo -e "\n${GREEN}Step 1: Uploading dataset and model to RunPod...${NC}"
echo "Uploading $IMAGE_COUNT images..."

# Upload dataset (always needed)
scp -r -P $RUNPOD_PORT -i $SSH_KEY hand_cls root@$RUNPOD_IP:/workspace/

# Upload base model if continuing from a custom model
if [ "$BASE_MODEL" != "$BASE_PRETRAINED" ]; then
    echo "Uploading base model: $BASE_MODEL"
    scp -P $RUNPOD_PORT -i $SSH_KEY $BASE_MODEL root@$RUNPOD_IP:/workspace/
fi

# ============================================================================
# STEP 2: TRAIN ON RUNPOD
# ============================================================================
echo -e "\n${GREEN}Step 2: Training on RunPod GPU...${NC}"

# Create appropriate training command based on model type
if [ "$BASE_MODEL" == "$BASE_PRETRAINED" ]; then
    # Training from scratch with pretrained YOLO
    TRAIN_CMD="cd /workspace && yolo classify train model=$BASE_PRETRAINED data=/workspace/hand_cls epochs=$EPOCHS batch=32 device=0"
else
    # Continuing from existing custom model
    TRAIN_CMD="cd /workspace && yolo classify train model=/workspace/$BASE_MODEL data=/workspace/hand_cls epochs=$EPOCHS batch=32 device=0"
fi

echo "Executing training command..."
echo "Command: $TRAIN_CMD"
ssh -p $RUNPOD_PORT -i $SSH_KEY root@$RUNPOD_IP "$TRAIN_CMD"

# ============================================================================
# STEP 3: LOCATE TRAINED MODEL
# ============================================================================
echo -e "\n${GREEN}Step 3: Finding trained model on RunPod...${NC}"

# Find the most recent training output directory
FIND_CMD="ls -dt /workspace/runs/classify/train* 2>/dev/null | head -1"
TRAIN_DIR=$(ssh -p $RUNPOD_PORT -i $SSH_KEY root@$RUNPOD_IP "$FIND_CMD")

if [ -z "$TRAIN_DIR" ]; then
    echo -e "${RED}ERROR: Could not find training output directory${NC}"
    echo "Training may have failed. Check RunPod logs."
    exit 1
fi

echo "Model located at: $TRAIN_DIR/weights/best.pt"

# ============================================================================
# STEP 4: DOWNLOAD NEW MODEL
# ============================================================================
echo -e "\n${GREEN}Step 4: Downloading trained model as $NEXT_VERSION...${NC}"
scp -P $RUNPOD_PORT -i $SSH_KEY root@$RUNPOD_IP:$TRAIN_DIR/weights/best.pt ./$NEXT_VERSION

# ============================================================================
# STEP 5: VERIFY AND LOG
# ============================================================================
if [ -f "$NEXT_VERSION" ]; then
    echo -e "\n${GREEN}✅ SUCCESS! Model saved as $NEXT_VERSION${NC}"
    echo "Model size: $(ls -lh $NEXT_VERSION | awk '{print $5}')"

    # Log training history
    echo "$(date): Trained $NEXT_VERSION from $BASE_MODEL with $IMAGE_COUNT images ($EPOCHS epochs)" >> model_history.log

    echo -e "\n${YELLOW}Test your new model:${NC}"
    echo "python3 live_demo.py --weights $NEXT_VERSION"

    if [ "$BASE_MODEL" != "$BASE_PRETRAINED" ]; then
        echo -e "\n${YELLOW}Compare with previous version:${NC}"
        echo "python3 live_demo.py --weights $BASE_MODEL  # Previous"
        echo "python3 live_demo.py --weights $NEXT_VERSION  # New"
    fi
else
    echo -e "\n${RED}❌ ERROR: Failed to download model${NC}"
    echo "Check your RunPod connection and try again"
    exit 1
fi

# ============================================================================
# REMINDER
# ============================================================================
echo -e "\n${YELLOW}⚠️  IMPORTANT: Stop your RunPod pod to avoid charges!${NC}"
echo "Go to runpod.io → Pods → Stop/Terminate your pod"

# ============================================================================
# END OF SCRIPT
# ============================================================================