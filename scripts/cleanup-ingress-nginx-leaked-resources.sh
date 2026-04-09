#!/usr/bin/env bash
# Remove cluster-scoped leftovers from minikube ingress addon or failed Helm installs.
# Safe when you intend to reinstall ingress-nginx via Helm.
set -euo pipefail

echo "Deleting ingress-nginx cluster-scoped resources (NotFound is OK)..."

kubectl delete clusterrole ingress-nginx --ignore-not-found
kubectl delete clusterrolebinding ingress-nginx --ignore-not-found
kubectl delete clusterrole ingress-nginx-admission --ignore-not-found
kubectl delete clusterrolebinding ingress-nginx-admission --ignore-not-found
kubectl delete ingressclass nginx --ignore-not-found

# Webhook configurations (name depends on install; delete any match)
while IFS= read -r name; do
  [[ -z "${name}" ]] && continue
  kubectl delete validatingwebhookconfiguration "${name}" --ignore-not-found
done < <(kubectl get validatingwebhookconfiguration -o jsonpath='{range .items[*]}{.metadata.name}{"\n"}{end}' 2>/dev/null | grep ingress || true)

while IFS= read -r name; do
  [[ -z "${name}" ]] && continue
  kubectl delete mutatingwebhookconfiguration "${name}" --ignore-not-found
done < <(kubectl get mutatingwebhookconfiguration -o jsonpath='{range .items[*]}{.metadata.name}{"\n"}{end}' 2>/dev/null | grep ingress || true)

echo "Done. Then run: ./scripts/install-ingress-nginx-helm-minikube.sh"
