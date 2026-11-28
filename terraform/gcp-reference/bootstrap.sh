#!/usr/bin/env bash
# One-time bootstrap (run locally as a project owner). Creates what Terraform itself needs:
# state bucket, Workload Identity Federation for GitHub, and the Terraform CI service account.
# Usage: PROJECT_ID=my-proj GITHUB_REPO=owner/repo ./scripts/bootstrap.sh
set -euo pipefail

: "${PROJECT_ID:?set PROJECT_ID}"
: "${GITHUB_REPO:?set GITHUB_REPO as owner/name}"
REGION="${REGION:-europe-west1}"
ZONE="${ZONE:-europe-west1-b}"
CLUSTER="${CLUSTER:-sre-platform}"
BUCKET="${PROJECT_ID}-tfstate"
POOL="github-pool"
PROVIDER="github"
TF_SA="gh-terraform"
TF_SA_EMAIL="${TF_SA}@${PROJECT_ID}.iam.gserviceaccount.com"
PROJECT_NUMBER="$(gcloud projects describe "$PROJECT_ID" --format='value(projectNumber)')"

echo ">> Enabling bootstrap APIs"
gcloud services enable serviceusage.googleapis.com cloudresourcemanager.googleapis.com iam.googleapis.com \
  iamcredentials.googleapis.com sts.googleapis.com storage.googleapis.com --project "$PROJECT_ID"

echo ">> State bucket gs://${BUCKET} (versioned, uniform access)"
gcloud storage buckets describe "gs://${BUCKET}" --project "$PROJECT_ID" >/dev/null 2>&1 || \
  gcloud storage buckets create "gs://${BUCKET}" --project "$PROJECT_ID" --location "$REGION" \
    --uniform-bucket-level-access --public-access-prevention
gcloud storage buckets update "gs://${BUCKET}" --versioning --project "$PROJECT_ID"

echo ">> Terraform CI service account ${TF_SA_EMAIL}"
gcloud iam service-accounts describe "$TF_SA_EMAIL" --project "$PROJECT_ID" >/dev/null 2>&1 || \
  gcloud iam service-accounts create "$TF_SA" --display-name "GitHub Actions Terraform" --project "$PROJECT_ID"

for role in roles/compute.networkAdmin roles/container.admin roles/iam.serviceAccountAdmin roles/iam.serviceAccountUser \
  roles/resourcemanager.projectIamAdmin roles/cloudkms.admin roles/secretmanager.admin roles/artifactregistry.admin \
  roles/serviceusage.serviceUsageAdmin; do
  gcloud projects add-iam-policy-binding "$PROJECT_ID" --member "serviceAccount:${TF_SA_EMAIL}" --role "$role" \
    --condition=None --quiet >/dev/null
done
gcloud storage buckets add-iam-policy-binding "gs://${BUCKET}" --member "serviceAccount:${TF_SA_EMAIL}" \
  --role roles/storage.objectAdmin --project "$PROJECT_ID" >/dev/null

echo ">> Workload Identity Federation (GitHub OIDC), restricted to ${GITHUB_REPO}"
gcloud iam workload-identity-pools describe "$POOL" --location global --project "$PROJECT_ID" >/dev/null 2>&1 || \
  gcloud iam workload-identity-pools create "$POOL" --location global --display-name "GitHub Actions" --project "$PROJECT_ID"
gcloud iam workload-identity-pools providers describe "$PROVIDER" --workload-identity-pool "$POOL" --location global \
  --project "$PROJECT_ID" >/dev/null 2>&1 || \
  gcloud iam workload-identity-pools providers create-oidc "$PROVIDER" --workload-identity-pool "$POOL" --location global \
    --issuer-uri "https://token.actions.githubusercontent.com" \
    --attribute-mapping "google.subject=assertion.sub,attribute.repository=assertion.repository" \
    --attribute-condition "assertion.repository=='${GITHUB_REPO}'" --project "$PROJECT_ID"

gcloud iam service-accounts add-iam-policy-binding "$TF_SA_EMAIL" --role roles/iam.workloadIdentityUser \
  --member "principalSet://iam.googleapis.com/projects/${PROJECT_NUMBER}/locations/global/workloadIdentityPools/${POOL}/attribute.repository/${GITHUB_REPO}" \
  --project "$PROJECT_ID" >/dev/null

WIF_PROVIDER="projects/${PROJECT_NUMBER}/locations/global/workloadIdentityPools/${POOL}/providers/${PROVIDER}"
cat <<OUT

Bootstrap done. Set these GitHub repository variables (copy/paste):

gh variable set GCP_PROJECT_ID  --repo ${GITHUB_REPO} --body "${PROJECT_ID}"
gh variable set GCP_REGION      --repo ${GITHUB_REPO} --body "${REGION}"
gh variable set GCP_ZONE        --repo ${GITHUB_REPO} --body "${ZONE}"
gh variable set GKE_CLUSTER     --repo ${GITHUB_REPO} --body "${CLUSTER}"
gh variable set TF_STATE_BUCKET --repo ${GITHUB_REPO} --body "${BUCKET}"
gh variable set WIF_PROVIDER    --repo ${GITHUB_REPO} --body "${WIF_PROVIDER}"
gh variable set TF_SA_EMAIL     --repo ${GITHUB_REPO} --body "${TF_SA_EMAIL}"
gh variable set DEPLOY_SA_EMAIL --repo ${GITHUB_REPO} --body "gh-deploy@${PROJECT_ID}.iam.gserviceaccount.com"
gh variable set APP_SA_EMAIL    --repo ${GITHUB_REPO} --body "app-sa@${PROJECT_ID}.iam.gserviceaccount.com"
OUT
