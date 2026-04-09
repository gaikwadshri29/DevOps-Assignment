#!/usr/bin/env bash
set -euo pipefail

minikube addons enable ingress
minikube addons enable metrics-server

echo "Waiting for ingress controller..."
kubectl wait --namespace ingress-nginx \
  --for=condition=ready pod \
  --selector=app.kubernetes.io/component=controller \
  --timeout=300s 2>/dev/null || \
kubectl wait --namespace ingress-nginx \
  --for=condition=ready pod \
  -l app.kubernetes.io/name=ingress-nginx \
  --timeout=300s

echo "Minikube addons ready. Minikube IP: $(minikube ip)"
echo "Export this before Helm deploy and smoke tests:"
echo "  export MINIKUBE_IP=\$(minikube ip)"
