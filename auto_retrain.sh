#!/bin/bash
# Automated retraining script - uploads, trains, downloads new version
# Usage: ./auto_retrain.sh [epochs]

# Configuration - UPDATE THESE WITH YOUR RUNPOD VALUES
RUNPOD_IP="203.57.40.104"
RUNPOD_PORT="10047"
SSH_KEY="~/.ssh/id_ed25519_runpod"

# Default epochs if not specified
EPOCHS=${1:-15}

# Colors for output
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

echo -e "${GREEN}=== Automated Model Retraining ===${NC}"

# Find the latest model version
LATEST_MODEL=$(ls hand-detection-v*.pt 2>/dev/null | sort -V | tail -1)
if [ -z "$LATEST_MODEL" ]; then
    # Also check for old naming convention
    LATEST_MODEL=$(ls best_etan*.pt 2>/dev/null | sort -V | tail -1)
    if [ -z "$LATEST_MODEL" ]; then
        echo "No existing model found. Using base model."
        BASE_MODEL="yolov8n-cls.pt"
        NEXT_VERSION="hand-detection-v1.pt"
    else
        echo "Latest model (old naming): $LATEST_MODEL"
        # Start new naming from v1
        BASE_MODEL=$LATEST_MODEL
        NEXT_VERSION="hand-detection-v1.pt"
    fi
else
    echo "Latest model: $LATEST_MODEL"
    # Extract version number and increment
    VERSION=$(echo $LATEST_MODEL | sed 's/hand-detection-v//' | sed 's/.pt//')
    NEXT_VERSION_NUM=$((VERSION + 1))
    BASE_MODEL=$LATEST_MODEL
    NEXT_VERSION="hand-detection-v${NEXT_VERSION_NUM}.pt"
fi

echo -e "${YELLOW}Training plan:${NC}"
echo "  Base model: $BASE_MODEL"
echo "  New version: $NEXT_VERSION"
echo "  Epochs: $EPOCHS"

# Count images
IMAGE_COUNT=$(find hand_cls -name "*.jpg" 2>/dev/null | wc -l)
echo "  Dataset size: $IMAGE_COUNT images"

# Step 1: Upload dataset and model
echo -e "\n${GREEN}Step 1: Uploading dataset and model...${NC}"
echo "Uploading $IMAGE_COUNT images..."
scp -r -P $RUNPOD_PORT -i $SSH_KEY hand_cls root@$RUNPOD_IP:/workspace/

if [ "$BASE_MODEL" != "yolov8n-cls.pt" ]; then
    echo "Uploading base model: $BASE_MODEL"
    scp -P $RUNPOD_PORT -i $SSH_KEY $BASE_MODEL root@$RUNPOD_IP:/workspace/
fi

# Step 2: Create and run training command on RunPod
echo -e "\n${GREEN}Step 2: Training on RunPod...${NC}"

# Create training command
if [ "$BASE_MODEL" == "yolov8n-cls.pt" ]; then
    TRAIN_CMD="cd /workspace && yolo classify train model=yolov8n-cls.pt data=/workspace/hand_cls epochs=$EPOCHS batch=32 device=0"
else
    TRAIN_CMD="cd /workspace && yolo classify train model=/workspace/$BASE_MODEL data=/workspace/hand_cls epochs=$EPOCHS batch=32 device=0"
fi

echo "Running training command..."
ssh -p $RUNPOD_PORT -i $SSH_KEY root@$RUNPOD_IP "$TRAIN_CMD"

# Step 3: Find the output directory
echo -e "\n${GREEN}Step 3: Finding trained model...${NC}"

# Get the latest training directory
FIND_CMD="ls -dt /workspace/runs/classify/train* 2>/dev/null | head -1"
TRAIN_DIR=$(ssh -p $RUNPOD_PORT -i $SSH_KEY root@$RUNPOD_IP "$FIND_CMD")

if [ -z "$TRAIN_DIR" ]; then
    echo "Error: Could not find training output directory"
    exit 1
fi

echo "Model saved in: $TRAIN_DIR"

# Step 4: Download the new model
echo -e "\n${GREEN}Step 4: Downloading trained model as $NEXT_VERSION...${NC}"
scp -P $RUNPOD_PORT -i $SSH_KEY root@$RUNPOD_IP:$TRAIN_DIR/weights/best.pt ./$NEXT_VERSION

# Step 5: Test the model
if [ -f "$NEXT_VERSION" ]; then
    echo -e "\n${GREEN}✅ Success! Model saved as $NEXT_VERSION${NC}"
    echo "Model size: $(ls -lh $NEXT_VERSION | awk '{print $5}')"

    # Log the training
    echo "$(date): Trained $NEXT_VERSION from $BASE_MODEL with $IMAGE_COUNT images ($EPOCHS epochs)" >> model_history.log

    echo -e "\n${YELLOW}Test your new model:${NC}"
    echo "python3 live_demo.py --weights $NEXT_VERSION"

    echo -e "\n${YELLOW}Compare with previous version:${NC}"
    echo "python3 live_demo.py --weights $BASE_MODEL  # Previous"
    echo "python3 live_demo.py --weights $NEXT_VERSION  # New"
else
    echo -e "\n❌ Error: Failed to download model"
    exit 1
fi

echo -e "\n${YELLOW}⚠️  Don't forget to STOP your RunPod pod to avoid charges!${NC}"