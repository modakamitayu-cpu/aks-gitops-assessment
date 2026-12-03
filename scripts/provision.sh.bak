
#!/usr/bin/env bash

set -euo pipefail

cd "$(dirname "$0")/.."

source .env

MODE=${1:-full}

[[ "$MODE" == full || "$MODE" == --oidc-only ]] || {
  echo 'Usage: provision.sh [--oidc-only]'
  exit 1
}

: "${RG:?Set RG}"
: "${GITHUB_REPO:?Set GITHUB_REPO}"

# ==========================================
# STEP 1: Generate GitHub OIDC subject
# ==========================================

# Immutable OIDC subject format.
# For legacy/custom subjects, set
# GITHUB_OIDC_SUBJECT explicitly in .env.

if [[ -z "${GITHUB_OIDC_SUBJECT:-}" ]]; then

  OWNER=$(gh api "repos/$GITHUB_REPO" --jq '.owner.login')

  OWNER_ID=$(gh api "repos/$GITHUB_REPO" --jq '.owner.id')

  REPO=$(gh api "repos/$GITHUB_REPO" --jq '.name')

  REPO_ID=$(gh api "repos/$GITHUB_REPO" --jq '.id')

  GITHUB_OIDC_SUBJECT="repo:${OWNER}@${OWNER_ID}/${REPO}@${REPO_ID}:ref:refs/heads/main"

fi

az account show -o table

# ==========================================
# STEP 2: Federated credential function
# ==========================================

configure_federation() {

  local identity=$1
  local name=$2
  local issuer=$3
  local subject=$4

  local action=create

  if az identity federated-credential show \
    -g "$RG" \
    --identity-name "$identity" \
    -n "$name" \
    -o none 2>/dev/null; then

    action=update

  fi

  az identity federated-credential "$action" \
    -g "$RG" \
    --identity-name "$identity" \
    -n "$name" \
    --issuer "$issuer" \
    --subject "$subject" \
    --audiences api://AzureADTokenExchange \
    -o none
}

configure_github_oidc() {

  configure_federation \
    assessment-ci \
    github-main \
    https://token.actions.githubusercontent.com \
    "$GITHUB_OIDC_SUBJECT"

  az identity federated-credential show \
    -g "$RG" \
    --identity-name assessment-ci \
    -n github-main \
    --query '{subject:subject,issuer:issuer,audiences:audiences}' \
    -o json
}

# ==========================================
# OIDC repair mode
# ==========================================

if [[ "$MODE" == --oidc-only ]]; then

  configure_github_oidc

  echo 'GitHub OIDC credential configured.'

  exit 0

fi

# ==========================================
# STEP 3: Validate environment variables
# ==========================================

: "${REGION:?}"
: "${AKS:?}"
: "${ACR:?}"
: "${KV:?}"
: "${VM_SIZE:?}"

[[ "$GITHUB_REPO" != YOUR_GITHUB_OWNER/* && \
   "$ACR" != replace* && \
   "$KV" != replace* ]] || {
  echo 'Edit .env first'
  exit 1
}

# ==========================================
# STEP 4: Register Azure resource providers
# ==========================================

for provider in \
  Microsoft.ContainerRegistry \
  Microsoft.ContainerService \
  Microsoft.Compute \
  Microsoft.Network \
  Microsoft.Storage \
  Microsoft.KeyVault \
  Microsoft.ManagedIdentity
do

  if [[ $(az provider show \
    --namespace "$provider" \
    --query registrationState \
    -o tsv) != Registered ]]; then

    az provider register \
      --namespace "$provider" \
      --wait

  fi

done

# ==========================================
# STEP 5: Create Resource Group
# ==========================================

az group create \
  -n "$RG" \
  -l "$REGION" \
  -o none

# ==========================================
# STEP 6: Create Azure Container Registry
# ==========================================

if ! az acr show \
  -g "$RG" \
  -n "$ACR" \
  -o none 2>/dev/null; then

  az acr create \
    -g "$RG" \
    -n "$ACR" \
    --sku Basic \
    --admin-enabled false \
    --role-assignment-mode rbac \
    -o none

fi

# ==========================================
# STEP 7: Create Azure Key Vault
# ==========================================

if ! az keyvault show \
  -g "$RG" \
  -n "$KV" \
  -o none 2>/dev/null; then

  az keyvault create \
    -g "$RG" \
    -n "$KV" \
    -l "$REGION" \
    --enable-rbac-authorization true \
    -o none

fi

# ==========================================
# STEP 8: Create AKS cluster
# ==========================================

if ! az aks show \
  -g "$RG" \
  -n "$AKS" \
  -o none 2>/dev/null; then

  az aks create \
    -g "$RG" \
    -n "$AKS" \
    -l "$REGION" \
    --tier free \
    --node-count 2 \
    --node-vm-size "$VM_SIZE" \
    --enable-managed-identity \
    --enable-oidc-issuer \
    --enable-workload-identity \
    --enable-addons azure-keyvault-secrets-provider \
    --attach-acr "$ACR" \
    --generate-ssh-keys \
    -o none

fi

# ==========================================
# STEP 9: Connect to AKS
# ==========================================

az aks get-credentials \
  -g "$RG" \
  -n "$AKS" \
  --overwrite-existing

kubectl get nodes

# ==========================================
# STEP 10: Create managed identities
# ==========================================

for identity in assessment-ci assessment-workload
do

  if ! az identity show \
    -g "$RG" \
    -n "$identity" \
    -o none 2>/dev/null; then

    az identity create \
      -g "$RG" \
      -n "$identity" \
      -o none

  fi

done

# ==========================================
# STEP 11: Retrieve resource IDs
# ==========================================

CI_PRINCIPAL=$(az identity show \
  -g "$RG" \
  -n assessment-ci \
  --query principalId \
  -o tsv)

APP_PRINCIPAL=$(az identity show \
  -g "$RG" \
  -n assessment-workload \
  --query principalId \
  -o tsv)

ACR_ID=$(az acr show \
  -g "$RG" \
  -n "$ACR" \
  --query id \
  -o tsv)

KV_ID=$(az keyvault show \
  -g "$RG" \
  -n "$KV" \
  --query id \
  -o tsv)

OPERATOR_ID=$(az ad signed-in-user show \
  --query id \
  -o tsv)

# ==========================================
# STEP 12: Assign ACR permissions
# ==========================================

az role assignment create \
  --assignee-object-id "$CI_PRINCIPAL" \
  --assignee-principal-type ServicePrincipal \
  --role AcrPush \
  --scope "$ACR_ID" \
  -o none

az role assignment create \
  --assignee-object-id "$CI_PRINCIPAL" \
  --assignee-principal-type ServicePrincipal \
  --role Reader \
  --scope "$ACR_ID" \
  -o none

# ==========================================
# STEP 13: Assign Key Vault permissions
# ==========================================

az role assignment create \
  --assignee-object-id "$APP_PRINCIPAL" \
  --assignee-principal-type ServicePrincipal \
  --role 'Key Vault Secrets User' \
  --scope "$KV_ID" \
  -o none

az role assignment create \
  --assignee-object-id "$OPERATOR_ID" \
  --assignee-principal-type User \
  --role 'Key Vault Secrets Officer' \
  --scope "$KV_ID" \
  -o none

# ==========================================
# STEP 14: GitHub Actions OIDC federation
# ==========================================

configure_github_oidc

# ==========================================
# STEP 15: AKS workload identity federation
# ==========================================

ISSUER=$(az aks show \
  -g "$RG" \
  -n "$AKS" \
  --query oidcIssuerProfile.issuerUrl \
  -o tsv)

: "${ISSUER:?AKS OIDC issuer must be enabled}"

configure_federation \
  assessment-workload \
  aks-app \
  "$ISSUER" \
  system:serviceaccount:assessment:assessment-sa

# ==========================================
# Completion
# ==========================================

echo 'Infrastructure and identity setup complete.'
echo 'Allow RBAC propagation before configure.sh.'
