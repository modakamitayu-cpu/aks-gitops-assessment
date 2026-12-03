#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
source .env
: "${RG:?}" "${REGION:?}" "${AKS:?}" "${ACR:?}" "${KV:?}" "${VM_SIZE:?}" "${GITHUB_REPO:?}"
[[ "$GITHUB_REPO" != YOUR_GITHUB_OWNER/* && "$ACR" != replace* && "$KV" != replace* ]] || { echo 'Edit .env first'; exit 1; }
az account show -o table
az group create -n "$RG" -l "$REGION" -o none
az acr create -g "$RG" -n "$ACR" --sku Basic --admin-enabled false --role-assignment-mode rbac -o none
az keyvault create -g "$RG" -n "$KV" -l "$REGION" --enable-rbac-authorization true -o none
az aks create -g "$RG" -n "$AKS" -l "$REGION" --tier free --node-count 2 --node-vm-size "$VM_SIZE" --enable-managed-identity --enable-oidc-issuer --enable-workload-identity --enable-addons azure-keyvault-secrets-provider --attach-acr "$ACR" --generate-ssh-keys -o none
az aks get-credentials -g "$RG" -n "$AKS" --overwrite-existing
kubectl get nodes
az identity create -g "$RG" -n assessment-ci -o none
az identity create -g "$RG" -n assessment-workload -o none
CI_PRINCIPAL=$(az identity show -g "$RG" -n assessment-ci --query principalId -o tsv)
APP_PRINCIPAL=$(az identity show -g "$RG" -n assessment-workload --query principalId -o tsv)
ACR_ID=$(az acr show -g "$RG" -n "$ACR" --query id -o tsv)
KV_ID=$(az keyvault show -g "$RG" -n "$KV" --query id -o tsv)
OPERATOR_ID=$(az ad signed-in-user show --query id -o tsv)
az role assignment create --assignee-object-id "$CI_PRINCIPAL" --assignee-principal-type ServicePrincipal --role AcrPush --scope "$ACR_ID" -o none
az role assignment create --assignee-object-id "$CI_PRINCIPAL" --assignee-principal-type ServicePrincipal --role Reader --scope "$ACR_ID" -o none
az role assignment create --assignee-object-id "$APP_PRINCIPAL" --assignee-principal-type ServicePrincipal --role 'Key Vault Secrets User' --scope "$KV_ID" -o none
az role assignment create --assignee-object-id "$OPERATOR_ID" --assignee-principal-type User --role 'Key Vault Secrets Officer' --scope "$KV_ID" -o none
ISSUER=$(az aks show -g "$RG" -n "$AKS" --query oidcIssuerProfile.issuerUrl -o tsv)
az identity federated-credential create -g "$RG" --identity-name assessment-ci -n github-main --issuer https://token.actions.githubusercontent.com --subject "repo:$GITHUB_REPO:ref:refs/heads/main" --audiences api://AzureADTokenExchange -o none
az identity federated-credential create -g "$RG" --identity-name assessment-workload -n aks-app --issuer "$ISSUER" --subject system:serviceaccount:assessment:assessment-sa --audiences api://AzureADTokenExchange -o none
echo 'Infrastructure and identity setup complete. Wait for RBAC propagation before running configure.sh.'
