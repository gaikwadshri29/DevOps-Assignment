#!/usr/bin/env bash
set -euo pipefail

NAMESPACE="${1:?namespace required}"
RELEASE="${2:?release required}"
REVISION="${3:?revision required}"

helm -n "${NAMESPACE}" rollback "${RELEASE}" "${REVISION}"
kubectl -n "${NAMESPACE}" rollout status deploy/"${RELEASE}"-website --timeout=180s || true
echo "Rollback executed for ${RELEASE} in ${NAMESPACE} to revision ${REVISION}"
