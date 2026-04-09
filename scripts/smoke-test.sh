#!/usr/bin/env bash
set -euo pipefail

# For Minikube: export MINIKUBE_IP=$(minikube ip) before running.
# Without `minikube tunnel`, the ingress Service is often NodePort only — set INGRESS_HTTP_PORT
# or we auto-pick the controller's http NodePort when MINIKUBE_IP is set.
# Optional: run `minikube tunnel` (separate terminal) so LoadBalancer gets an IP and port 80 works.
# For kind/port-forward setups, default 127.0.0.1 often works.
IP="${MINIKUBE_IP:-127.0.0.1}"

PORT="${INGRESS_HTTP_PORT:-}"
if [[ -z "${PORT}" && -n "${MINIKUBE_IP:-}" ]]; then
  PORT="$(kubectl get svc -n ingress-nginx ingress-nginx-controller \
    -o jsonpath='{.spec.ports[?(@.name=="http")].nodePort}' 2>/dev/null || true)"
fi
[[ -z "${PORT}" ]] && PORT=80

HOSTS=(
  "user1.${IP}.nip.io"
  "user2.${IP}.nip.io"
  "user3.${IP}.nip.io"
)

for host in "${HOSTS[@]}"; do
  echo "Testing ${host} (port ${PORT})"
  curl -sS --fail --resolve "${host}:${PORT}:${IP}" "http://${host}:${PORT}/healthz" >/dev/null
  if command -v jq >/dev/null 2>&1; then
    curl -sS --fail --resolve "${host}:${PORT}:${IP}" "http://${host}:${PORT}/" | jq . >/dev/null
  else
    curl -sS --fail --resolve "${host}:${PORT}:${IP}" "http://${host}:${PORT}/" >/dev/null
  fi
  echo "OK: ${host}"
done

echo "Smoke test completed."
