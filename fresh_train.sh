#!/bin/bash
# Fresh training script - creates new dataset and trains from scratch
# Usage: ./fresh_train.sh [epochs] [mode]
# Modes:
#   - replace: Delete old dataset and create new one (default)
#   - add: Add new images to existing dataset

# Configuration - UPDATE THESE WITH YOUR RUNPOD VALUES
RUNPOD_IP="203.57.40.104"
RUNPOD_PORT="10047"
SSH_KEY="~/.ssh/id_ed25519_runpod"

# Default values
EPOCHS=${1:-15}
MODE=${2:-replace}

# Colors for output
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m' # No Color

echo -e "${GREEN}=== Fresh Model Training ===${NC}"
echo -e "${YELLOW}Mode: $MODE${NC}"

# Step 1: Handle dataset based on mode
if [ "$MODE" == "replace" ]; then
    echo -e "\n${RED}⚠️  REPLACE MODE: This will delete your existing dataset!${NC}"
    echo "You have 5 seconds to cancel (Ctrl+C)..."
    sleep 5

    # Backup existing dataset locally
    if [ -d "hand_cls" ]; then
        BACKUP_NAME="hand_cls_backup_$(date +%Y%m%d_%H%M%S)"
        echo "Backing up existing dataset to $BACKUP_NAME..."
        mv hand_cls $BACKUP_NAME
        echo -e "${GREEN}✓ Backup saved as $BACKUP_NAME${NC}"
    fi

    # Create fresh dataset
    echo -e "\n${GREEN}Creating fresh dataset...${NC}"
    python3 capture_and_prepare.py

    if [ ! -d "hand_cls" ]; then
        echo -e "${RED}Error: Dataset creation failed${NC}"
        exit 1
    fi

elif [ "$MODE" == "add" ]; then
    echo -e "\n${YELLOW}ADD MODE: Adding new images to existing dataset${NC}"

    # Check if dataset exists
    if [ ! -d "hand_cls" ]; then
        echo "No existing dataset found. Creating new one..."
        python3 capture_and_prepare.py
    else
        EXISTING_COUNT=$(find hand_cls -name "*.jpg" | wc -l)
        echo "Existing dataset has $EXISTING_COUNT images"
        echo "Recording new videos to add to dataset..."

        # Run capture_and_prepare which adds to existing
        python3 capture_and_prepare.py

        NEW_COUNT=$(find hand_cls -name "*.jpg" | wc -l)
        ADDED=$((NEW_COUNT - EXISTING_COUNT))
        echo -e "${GREEN}Added $ADDED new images (total: $NEW_COUNT)${NC}"
    fi
else
    echo -e "${RED}Invalid mode: $MODE. Use 'replace' or 'add'${NC}"
    exit 1
fi

# Count final dataset size
IMAGE_COUNT=$(find hand_cls -name "*.jpg" | wc -l)
echo -e "\n${YELLOW}Dataset ready: $IMAGE_COUNT total images${NC}"

# Find next version number
LATEST_MODEL=$(ls hand-detection-v*.pt 2>/dev/null | sort -V | tail -1)
if [ -z "$LATEST_MODEL" ]; then
    NEXT_VERSION="hand-detection-v1.pt"
else
    VERSION=$(echo $LATEST_MODEL | sed 's/hand-detection-v//' | sed 's/.pt//')
    NEXT_VERSION_NUM=$((VERSION + 1))
    NEXT_VERSION="hand-detection-v${NEXT_VERSION_NUM}.pt"
fi

echo -e "\n${YELLOW}Training plan:${NC}"
echo "  Training from: scratch (yolov8n-cls.pt)"
echo "  New model: $NEXT_VERSION"
echo "  Dataset: $IMAGE_COUNT images"
echo "  Epochs: $EPOCHS"

# Step 2: Clear old dataset on RunPod and upload new one
echo -e "\n${GREEN}Step 2: Uploading fresh dataset to RunPod...${NC}"

# Check if RunPod is accessible
if ! ssh -p $RUNPOD_PORT -i $SSH_KEY -o ConnectTimeout=5 root@$RUNPOD_IP "echo 'Connected'" &>/dev/null; then
    echo -e "${RED}Error: Cannot connect to RunPod. Is your pod running?${NC}"
    exit 1
fi

# Clear old dataset on RunPod
echo "Clearing old dataset on RunPod..."
ssh -p $RUNPOD_PORT -i $SSH_KEY root@$RUNPOD_IP "rm -rf /workspace/hand_cls"

# Upload new dataset
echo "Uploading $IMAGE_COUNT images..."
scp -r -P $RUNPOD_PORT -i $SSH_KEY hand_cls root@$RUNPOD_IP:/workspace/

# Step 3: Train from scratch
echo -e "\n${GREEN}Step 3: Training from scratch on RunPod...${NC}"

TRAIN_CMD="cd /workspace && yolo classify train model=yolov8n-cls.pt data=/workspace/hand_cls epochs=$EPOCHS batch=32 device=0"

echo "Running training..."
ssh -p $RUNPOD_PORT -i $SSH_KEY root@$RUNPOD_IP "$TRAIN_CMD"

# Step 4: Find and download the model
echo -e "\n${GREEN}Step 4: Finding trained model...${NC}"

FIND_CMD="ls -dt /workspace/runs/classify/train* 2>/dev/null | head -1"
TRAIN_DIR=$(ssh -p $RUNPOD_PORT -i $SSH_KEY root@$RUNPOD_IP "$FIND_CMD")

if [ -z "$TRAIN_DIR" ]; then
    echo -e "${RED}Error: Could not find training output${NC}"
    exit 1
fi

echo "Model saved in: $TRAIN_DIR"

# Step 5: Download the new model
echo -e "\n${GREEN}Step 5: Downloading as $NEXT_VERSION...${NC}"
scp -P $RUNPOD_PORT -i $SSH_KEY root@$RUNPOD_IP:$TRAIN_DIR/weights/best.pt ./$NEXT_VERSION

if [ -f "$NEXT_VERSION" ]; then
    echo -e "\n${GREEN}✅ Success! Model saved as $NEXT_VERSION${NC}"
    echo "Model size: $(ls -lh $NEXT_VERSION | awk '{print $5}')"

    # Log the training
    echo "$(date): Fresh training $NEXT_VERSION with $IMAGE_COUNT images ($EPOCHS epochs) - Mode: $MODE" >> model_history.log

    echo -e "\n${YELLOW}Test your new model:${NC}"
    echo "python3 live_demo.py --weights $NEXT_VERSION"

    if [ "$MODE" == "replace" ] && [ -d "${BACKUP_NAME}" ]; then
        echo -e "\n${YELLOW}Your old dataset is backed up at: $BACKUP_NAME${NC}"
        echo "To restore: mv $BACKUP_NAME hand_cls"
    fi
else
    echo -e "\n${RED}Error: Failed to download model${NC}"
    exit 1
fi

echo -e "\n${YELLOW}⚠️  Don't forget to STOP your RunPod pod to avoid charges!${NC}"