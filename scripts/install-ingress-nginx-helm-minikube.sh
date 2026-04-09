#!/usr/bin/env bash
# Install ingress-nginx via Helm when stub DNS (127.0.0.53) breaks Helm/GitHub fetches.
# Uses public DNS @8.8.8.8 to resolve github.com and curl --resolve to download the chart.
#
# Env:
#   INGRESS_NGINX_ADMISSION=disabled  — skip validating webhook Jobs (no kube-webhook-certgen pull).
set -euo pipefail

CHART_VER="${INGRESS_NGINX_CHART_VERSION:-4.15.1}"
TGZ="${INGRESS_NGINX_CHART_TGZ:-/tmp/ingress-nginx-${CHART_VER}.tgz}"

resolve_github_ip() {
  if command -v dig >/dev/null 2>&1; then
    dig +short github.com @8.8.8.8 | grep -E '^[0-9.]+$' | head -n1
    return
  fi
  if command -v nslookup >/dev/null 2>&1; then
    nslookup github.com 8.8.8.8 | awk '/^Address: / { ip = $2 } END { print ip }'
    return
  fi
  echo "Need dig or nslookup in PATH" >&2
  return 1
}

GH_IP="$(resolve_github_ip || true)"
if [[ -z "${GH_IP}" || "${GH_IP}" == 8.8.8.8 ]]; then
  echo "Could not resolve github.com A record via 8.8.8.8 (got '${GH_IP:-empty}')." >&2
  exit 1
fi

echo "Using github.com -> ${GH_IP}"
curl -fsSL --resolve "github.com:443:${GH_IP}" \
  "https://github.com/kubernetes/ingress-nginx/releases/download/helm-chart-${CHART_VER}/ingress-nginx-${CHART_VER}.tgz" \
  -o "${TGZ}"

# Chart defaults pin digests for different tags. If we only override repository/tag, Helm keeps
# the old digest and kubelet pulls image:tag@sha256:wrong… → ImagePullBackOff. Clear digests.
# Set INGRESS_NGINX_ADMISSION=disabled to skip webhook Jobs entirely (ingress still works).
HELM_EXTRA=()
if [[ "${INGRESS_NGINX_ADMISSION:-enabled}" == "disabled" ]]; then
  HELM_EXTRA+=(--set controller.admissionWebhooks.enabled=false)
fi

helm upgrade --install ingress-nginx "${TGZ}" \
  -n ingress-nginx --create-namespace \
  --set controller.ingressClassResource.name=nginx \
  --set controller.ingressClass=nginx \
  --set controller.image.repository="m.daocloud.io/registry.k8s.io/ingress-nginx/controller" \
  --set controller.image.tag="v1.13.2" \
  --set controller.image.digest= \
  --set controller.image.digestChroot= \
  --set controller.admissionWebhooks.patch.image.repository="m.daocloud.io/registry.k8s.io/ingress-nginx/kube-webhook-certgen" \
  --set controller.admissionWebhooks.patch.image.tag="v1.6.2" \
  --set controller.admissionWebhooks.patch.image.digest= \
  "${HELM_EXTRA[@]}"

kubectl -n ingress-nginx rollout status deploy/ingress-nginx-controller --timeout=300s
kubectl get pods -n ingress-nginx
