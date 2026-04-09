# Multi-Tenant DevOps Assignment (Production-Style)

This repository contains a submit-ready implementation for:

- Multi-tenant Kubernetes deployment (3 users/namespaces)
- Dynamic domain mapping through Ingress
- CI/CD with build, deploy, smoke test, rollback, and Kafka event trigger
- Autoscaling and resource controls
- Observability with Prometheus/Grafana
- Kafka event-driven deployment notifications

## Architecture

- **App**: Node.js service exposing `/`, `/healthz`, `/readyz`, `/metrics`
- **Container**: Docker image built and pushed to GHCR
- **Kubernetes**: Namespaced per tenant (`user1`, `user2`, `user3`)
- **Ingress**: NGINX Ingress routes hostnames to tenant service
- **Helm**: Single reusable chart + tenant-specific values
- **CI/CD**: GitHub Actions matrix deploy for each tenant
- **Rollback**: Automatic `helm rollback` if smoke checks fail
- **Kafka**: Topic events for deployment completion/failure
- **Observability**: `kube-prometheus-stack`, HPA metrics

## Repository Structure

- `app/` Node.js sample app
- `docker/` Container definition
- `helm/website/` Reusable Helm chart
- `tenants/` Tenant-specific Helm values
- `k8s/bootstrap/` Namespaces, quotas, limits, network policies, optional monitoring bootstrap
- `.github/workflows/` CI/CD pipeline
- `scripts/` Verify, load test, rollback helper, local bootstrap
- `docker-compose.kafka.yml` Single-node Kafka for local testing

## Prerequisites

- Docker
- kubectl
- Helm v3
- A local Kubernetes cluster (`kind` or `k3d`) OR cloud cluster
- Ingress NGINX controller installed
- metrics-server installed
- Optional: Prometheus/Grafana (`kube-prometheus-stack`)

## Quick Start (Local)

1. Create cluster (example kind):

```bash
kind create cluster --name devops-assignment
```

2. Install ingress and metrics server:

```bash
./scripts/bootstrap-local.sh
```

3. Create tenant namespaces and policies:

```bash
kubectl apply -f k8s/bootstrap/namespaces/
kubectl apply -f k8s/bootstrap/policies/
```

4. Build and load image locally:

```bash
docker build -t website-app:local -f docker/Dockerfile .
kind load docker-image website-app:local --name devops-assignment
```

5. Deploy all tenants:

```bash
helm upgrade --install website-user1 helm/website -n user1 -f tenants/user1-values.yaml --set image.repository=website-app --set image.tag=local
helm upgrade --install website-user2 helm/website -n user2 -f tenants/user2-values.yaml --set image.repository=website-app --set image.tag=local
helm upgrade --install website-user3 helm/website -n user3 -f tenants/user3-values.yaml --set image.repository=website-app --set image.tag=local
```

6. Verify:

```bash
./scripts/smoke-test.sh
```

## Quick Start (Minikube)

Use Minikube’s built-in **ingress** and **metrics-server** addons (do not run `bootstrap-local.sh`; that installs the kind-specific Ingress manifest).

1. Start Minikube (give it enough CPU/memory for three tenants + HPA):

```bash
minikube start --cpus=4 --memory=8192
```

2. Point `kubectl` at Minikube and enable addons:

```bash
kubectl config use-context minikube
./scripts/bootstrap-minikube.sh
```

3. Set the IP used in `nip.io` hostnames (Minikube’s VM IP, not `127.0.0.1`):

```bash
export MINIKUBE_IP=$(minikube ip)
```

4. Create namespaces and policies:

```bash
kubectl apply -f k8s/bootstrap/namespaces/
kubectl apply -f k8s/bootstrap/policies/
```

5. Build the image and load it into Minikube (pick one approach):

```bash
cd /path/to/devops-assignment
docker build -t website-app:local -f docker/Dockerfile .
minikube image load website-app:local
```

Alternative: build inside Minikube’s Docker daemon:

```bash
eval $(minikube docker-env)
docker build -t website-app:local -f docker/Dockerfile .
eval $(minikube docker-env -u)
```

6. Deploy each tenant with ingress hosts that resolve to `MINIKUBE_IP`:

```bash
helm upgrade --install website-user1 helm/website -n user1 -f tenants/user1-values.yaml \
  --set image.repository=website-app --set image.tag=local \
  --set ingress.host=user1.${MINIKUBE_IP}.nip.io
helm upgrade --install website-user2 helm/website -n user2 -f tenants/user2-values.yaml \
  --set image.repository=website-app --set image.tag=local \
  --set ingress.host=user2.${MINIKUBE_IP}.nip.io
helm upgrade --install website-user3 helm/website -n user3 -f tenants/user3-values.yaml \
  --set image.repository=website-app --set image.tag=local \
  --set ingress.host=user3.${MINIKUBE_IP}.nip.io
```

7. Verify from your machine (same shell with `MINIKUBE_IP` exported):

```bash
./scripts/smoke-test.sh
```

`smoke-test.sh` uses the ingress controller’s **HTTP NodePort** when `MINIKUBE_IP` is set, because Minikube often leaves `LoadBalancer` `EXTERNAL-IP` as `<pending>` until you run **`minikube tunnel`** (separate terminal). With tunnel, port 80 on the tunnel IP works; without it, use NodePort (see `kubectl get svc -n ingress-nginx ingress-nginx-controller`).

Optional checks:

```bash
kubectl get ingress -A
kubectl get pods -n user1
kubectl get hpa -n user1
HTTP_NODE=$(kubectl get svc -n ingress-nginx ingress-nginx-controller -o jsonpath='{.spec.ports[?(@.name=="http")].nodePort}')
curl -s --resolve "user1.${MINIKUBE_IP}.nip.io:${HTTP_NODE}:${MINIKUBE_IP}" "http://user1.${MINIKUBE_IP}.nip.io:${HTTP_NODE}/"
```

**Note:** If NetworkPolicies block traffic (rare CNI quirks on Minikube), temporarily skip them with `kubectl delete networkpolicy --all -n user1` (and same for `user2`, `user3`) while debugging.

**Ingress install (Helm):** If `ingress-nginx-admission-create` is `ImagePullBackOff`, the chart may still be using a **digest** that does not match your **tag** (common after `--set` overrides). Use `./scripts/install-ingress-nginx-helm-minikube.sh` (it clears digests). If Jobs still cannot pull images, run `INGRESS_NGINX_ADMISSION=disabled ./scripts/install-ingress-nginx-helm-minikube.sh` (ingress works; validating webhook for Ingress objects is off).

## Dynamic Domain Mapping

- Domain hostnames are provided per tenant in values files under `ingress.host`.
- To add or change domains, update only tenant values and run `helm upgrade`.
- Cluster-wide redeploy is not required.
- Local dev uses wildcard DNS via `nip.io` style domains.

## CI/CD Summary

Workflow file: `.github/workflows/deploy.yml`

- Trigger: push to `main`, manual dispatch
- Build and push image to GHCR
- Matrix deploy for tenants
- Post-deploy smoke checks
- Auto rollback on failure
- Kafka deployment event publish

## Kafka Event Flow

- Topic: `website-events`
- Event examples:
  - `WebsiteCreated`
  - `DeploymentSucceeded`
  - `DeploymentFailed`

Run local Kafka:

```bash
docker compose -f docker-compose.kafka.yml up -d
```

## Observability

- App exposes Prometheus metrics at `/metrics`
- Recommended install:

```bash
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
helm repo update
helm upgrade --install monitoring prometheus-community/kube-prometheus-stack -n monitoring --create-namespace
```

- Suggested dashboard views:
  - CPU/memory by namespace
  - HPA desired/current replicas
  - HTTP request count/latency

## Rollback Demo

```bash
./scripts/rollback.sh user1 website-user1 1
```

Where final argument is target Helm revision.

## Submission Checklist

For a **screenshot-by-screenshot** outline and example paragraphs to hand in, see **[docs/SUBMISSION.md](docs/SUBMISSION.md)**.

- [ ] 3 tenants deployed in isolated namespaces
- [ ] Domain mapping working for all 3 hosts
- [ ] CI/CD pipeline logs for deploy + rollback + event trigger
- [ ] HPA scaling evidence under load
- [ ] Kafka producer/consumer evidence
- [ ] Prometheus/Grafana screenshots

