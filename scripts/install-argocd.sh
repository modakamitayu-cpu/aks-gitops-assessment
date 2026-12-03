#!/usr/bin/env bash
set -euo pipefail
# Set ARGOCD_REF to a reviewed release tag before production use; stable is for this lab.
ARGOCD_REF=${ARGOCD_REF:-stable}
kubectl create namespace argocd --dry-run=client -o yaml | kubectl apply -f -
kubectl apply --server-side --force-conflicts -n argocd -f "https://raw.githubusercontent.com/argoproj/argo-cd/${ARGOCD_REF}/manifests/install.yaml"
kubectl -n argocd rollout status deployment/argocd-server --timeout=600s
kubectl -n argocd get pods
