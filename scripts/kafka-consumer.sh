#!/usr/bin/env bash
# Consume from Kafka without Docker Hub (uses Bitnami tools inside the cluster).
# Usage:
#   ./scripts/kafka-consumer.sh [topic]
#   ./scripts/kafka-consumer.sh website-events
#
# Optional Docker/kcat path (needs working docker.io DNS/pull):
#   KAFKA_CONSUMER_DOCKER=1 ./scripts/kafka-consumer.sh localhost:9092 website-events
#
# Override cluster target:
#   KAFKA_NAMESPACE=kafka KAFKA_DEPLOYMENT=kafka ./scripts/kafka-consumer.sh
set -euo pipefail

if [[ "${KAFKA_CONSUMER_DOCKER:-0}" == "1" ]]; then
  BROKER="${1:-localhost:9092}"
  TOPIC="${2:-website-events}"
  docker run --rm --network host edenhill/kcat:1.7.1 \
    -b "${BROKER}" \
    -t "${TOPIC}" \
    -C -o beginning -q
  exit 0
fi

TOPIC="${1:-website-events}"
NS="${KAFKA_NAMESPACE:-kafka}"
DEPLOY="${KAFKA_DEPLOYMENT:-kafka}"
BOOTSTRAP="${KAFKA_BOOTSTRAP_INTERNAL:-localhost:9092}"

kubectl exec -n "${NS}" "deploy/${DEPLOY}" -- \
  /opt/bitnami/kafka/bin/kafka-console-consumer.sh \
  --bootstrap-server "${BOOTSTRAP}" \
  --topic "${TOPIC}" \
  --from-beginning
