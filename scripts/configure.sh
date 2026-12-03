#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
source .env
CI_CLIENT=$(az identity show -g "$RG" -n assessment-ci --query clientId -o tsv)
export WORKLOAD_CLIENT_ID=$(az identity show -g "$RG" -n assessment-workload --query clientId -o tsv)
export TENANT_ID=$(az account show --query tenantId -o tsv)
SUBSCRIPTION_ID=$(az account show --query id -o tsv)
ACR_SERVER=$(az acr show -g "$RG" -n "$ACR" --query loginServer -o tsv)
# Generate a disposable demo secret on disk with restricted permissions, then delete it.
umask 077
secret_file=$(mktemp)
trap 'rm -f "$secret_file"' EXIT
openssl rand -hex 32 | tr -d '\n' > "$secret_file"
az keyvault secret set --vault-name "$KV" -n demo-api-key --file "$secret_file" --encoding utf-8 -o none
rm -f "$secret_file"
# The GitHub repository must already exist (empty, no initial README).
for entry in "AZURE_CLIENT_ID=$CI_CLIENT" "AZURE_TENANT_ID=$TENANT_ID" "AZURE_SUBSCRIPTION_ID=$SUBSCRIPTION_ID" "ACR_NAME=$ACR" "ACR_SERVER=$ACR_SERVER"; do
  gh variable set "${entry%%=*}" --body "${entry#*=}" --repo "$GITHUB_REPO"
done
python3 - <<'PYCODE'
from pathlib import Path
import os
mapping = {'__WORKLOAD_CLIENT_ID__': os.environ['WORKLOAD_CLIENT_ID'], '__KEYVAULT_NAME__': os.environ['KV'], '__TENANT_ID__': os.environ['TENANT_ID'], '__GITHUB_REPO__': os.environ['GITHUB_REPO']}
for name in ['gitops/serviceaccount.yaml','gitops/secretproviderclass.yaml','argocd/application.yaml']:
    p=Path(name); text=p.read_text()
    for a,b in mapping.items(): text=text.replace(a,b)
    p.write_text(text)
PYCODE
kubectl create namespace assessment --dry-run=client -o yaml | kubectl apply -f -
echo 'Variables and GitOps configuration ready. Commit and push main, then wait for successful CI.'
