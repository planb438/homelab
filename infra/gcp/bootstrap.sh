#!/usr/bin/env bash
# One-time setup for the Google Cloud lab: the Terraform state bucket.
# Terraform can't create the bucket it stores its own state in, so this one step is gcloud.
# Usage: bash infra/gcp/bootstrap.sh            (safe to run again)
set -euo pipefail

PROJECT="${PROJECT:-ck-lab-planb438}"
REGION="${REGION:-northamerica-northeast2}"
BUCKET="${BUCKET:-${PROJECT}-tfstate}"
SA="terraform@${PROJECT}.iam.gserviceaccount.com"

echo "Project: ${PROJECT}   Region: ${REGION}   Bucket: gs://${BUCKET}"

# APIs start switched off on Google Cloud: turn on the ones this lab uses.
gcloud services enable storage.googleapis.com compute.googleapis.com container.googleapis.com \
  iam.googleapis.com iamcredentials.googleapis.com cloudresourcemanager.googleapis.com \
  --project "${PROJECT}"

if gcloud storage buckets describe "gs://${BUCKET}" --project "${PROJECT}" >/dev/null 2>&1; then
  echo "State bucket already exists."
else
  # Uniform access = IAM only (no per-object ACLs); public access blocked, like S3 Block Public Access.
  gcloud storage buckets create "gs://${BUCKET}" --project "${PROJECT}" --location "${REGION}" \
    --uniform-bucket-level-access --public-access-prevention
fi

# Versioning keeps old state files, so a bad apply can be rolled back.
gcloud storage buckets update "gs://${BUCKET}" --versioning >/dev/null

# The Terraform service account reads and writes state here.
gcloud storage buckets add-iam-policy-binding "gs://${BUCKET}" \
  --member "serviceAccount:${SA}" --role roles/storage.objectAdmin >/dev/null

echo "Done. Next: cd infra/gcp/network && terraform init && terraform plan"
