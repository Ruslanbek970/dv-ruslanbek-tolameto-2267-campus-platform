#!/usr/bin/env bash
# One-time creation of the S3 bucket that holds the Terraform state (versioned, encrypted, private).
set -euo pipefail
usage() { echo "Usage: tf-backend.sh   (creates s3://dv-ruslanbek-tolameto-2267-tfstate if missing)"; }
[[ "${1:-}" == "-h" ]] && { usage; exit 0; }
BUCKET="${PREFIX:-dv-ruslanbek-tolameto-2267}-tfstate"
REGION="${AWS_REGION:-us-east-1}"
if aws s3api head-bucket --bucket "$BUCKET" 2>/dev/null; then echo "[backend] $BUCKET exists"; exit 0; fi
aws s3api create-bucket --bucket "$BUCKET" --region "$REGION" >/dev/null
aws s3api put-bucket-versioning --bucket "$BUCKET" --versioning-configuration Status=Enabled
aws s3api put-bucket-encryption --bucket "$BUCKET" \
  --server-side-encryption-configuration '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}'
aws s3api put-public-access-block --bucket "$BUCKET" \
  --public-access-block-configuration BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
echo "[backend] created $BUCKET"
