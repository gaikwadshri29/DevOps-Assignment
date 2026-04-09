#!/usr/bin/env bash
set -euo pipefail

TARGET_URL="${1:-http://user1.127.0.0.1.nip.io/}"
DURATION="${2:-60s}"
RATE="${3:-50}"

if ! command -v kubectl >/dev/null 2>&1; then
  echo "kubectl is required"
  exit 1
fi

cat <<EOF | kubectl apply -f -
apiVersion: batch/v1
kind: Job
metadata:
  name: loadtest-$(date +%s)
  namespace: user1
spec:
  template:
    spec:
      restartPolicy: Never
      containers:
        - name: k6
          image: grafana/k6:0.52.0
          command: ["/bin/sh", "-c"]
          args:
            - |
              cat <<'K6EOF' > /tmp/test.js
              import http from 'k6/http';
              import { sleep } from 'k6';
              export let options = {
                scenarios: {
                  constant_load: {
                    executor: 'constant-arrival-rate',
                    rate: ${RATE},
                    timeUnit: '1s',
                    duration: '${DURATION}',
                    preAllocatedVUs: 20,
                    maxVUs: 100
                  }
                }
              };
              export default function () {
                http.get('${TARGET_URL}');
                sleep(0.2);
              }
              K6EOF
              k6 run /tmp/test.js
EOF

echo "Load test job submitted. Monitor HPA:"
echo "kubectl get hpa -A -w"
