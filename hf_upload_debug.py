#!/usr/bin/env python3
"""Debug and upload to Hugging Face"""
from huggingface_hub import HfApi, create_repo
import sys

api = HfApi()

# Check current user
whoami = api.whoami()
print(f"Logged in as: {whoami['name']}")
print(f"Organizations: {[org['name'] for org in whoami.get('orgs', [])]}")

repo_id = "Denhac/etanheys-100"
print(f"\nTrying to upload to: {repo_id}")

try:
    # Try to get repo info first
    repo_info = api.repo_info(repo_id=repo_id, repo_type="model")
    print(f"Repository exists: {repo_info.id}")
    print(f"Private: {repo_info.private}")

    # Try uploading with create_pr flag
    print("\nAttempting upload with create_pr=True...")
    url = api.upload_file(
        path_or_fileobj="hand-detection-v2.pt",
        path_in_repo="hand-detection-v2.pt",
        repo_id=repo_id,
        repo_type="model",
        create_pr=True  # Force PR creation
    )
    print(f"Success! File uploaded: {url}")

except Exception as e:
    print(f"\nError with PR approach: {e}")

    # Try creating your own repo instead
    print("\n--- Creating personal repository instead ---")
    try:
        personal_repo = f"{whoami['name']}/hand-detection-yolov8"
        create_repo(
            repo_id=personal_repo,
            repo_type="model",
            exist_ok=True
        )
        print(f"Created/found repo: {personal_repo}")

        # Upload to personal repo
        url = api.upload_file(
            path_or_fileobj="hand-detection-v2.pt",
            path_in_repo="hand-detection-v2.pt",
            repo_id=personal_repo,
            repo_type="model"
        )
        print(f"✅ Success! Model uploaded to: {url}")
        print(f"View at: https://huggingface.co/{personal_repo}")

    except Exception as e2:
        print(f"Error creating personal repo: {e2}")