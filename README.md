# OpenClaw on GCP

A reproducible deployment of a small Flask service (`OpenClaw`) to **Google Kubernetes Engine** using **Terraform** for infrastructure and **Helm** for Kubernetes manifests.

## What's in the box

| Layer | Files | Produces |
|---|---|---|
| App | `app.py`, `Dockerfile`, `requirement.txt` | Container image on Artifact Registry |
| Infrastructure | `terraform/` | VPC, subnet, GKE, Artifact Registry, IAM SAs, Secret Manager, Workload Identity Federation |
| Kubernetes | `helm/openclaw/` | Namespace, Deployment, Service, Ingress, HPA, NetworkPolicy, ConfigMap, Secret, ServiceAccount, RBAC |
| CI/CD | `.github/workflows/deploy.yml` | Build, push, deploy on every `main` push |

## Requirements satisfied

- [x] **IaC on GCP** — Terraform creates VPC + subnet, GKE cluster, IAM service accounts, Artifact Registry, Secret Manager
- [x] **Kubernetes deployment** — Namespace, Deployment, Service, Ingress, resource requests + limits, liveness + readiness probes, HPA, NetworkPolicy
- [x] **External access** — Ingress (`gce` class) provisions a Google Cloud Load Balancer with a public IP
- [x] **Secrets + config separated** — Non-secret values in a ConfigMap, secrets in Secret Manager (read at runtime via Workload Identity) or an optional K8s Secret; none committed to the repo

## Prerequisites

- GCP project with billing enabled
- `gcloud`, `terraform >= 1.5`, `kubectl`, `helm 3`, `docker`

## Quick start

See [RUN_GUIDE.md](RUN_GUIDE.md) for the end-to-end walkthrough. At a high level:

```bash
# 1. Provision infrastructure
cd terraform
cp terraform.tfvars.example terraform.tfvars   # edit project_id
terraform init
terraform apply

# 2. Put the API key in Secret Manager (one-time)
echo -n "replace-with-real-key" | gcloud secrets versions add openclaw-api-key --data-file=-

# 3. Build + push + deploy (or let GitHub Actions do it on push)
PROJECT_ID=$(terraform output -raw project_id)
REGION=$(terraform output -raw region)
REPO=$(terraform output -raw image_repository)

gcloud auth configure-docker ${REGION}-docker.pkg.dev
docker build -t ${REPO}:latest ..
docker push ${REPO}:latest

gcloud container clusters get-credentials openclaw-gke --region ${REGION} --project ${PROJECT_ID}

helm upgrade --install openclaw ../helm/openclaw \
  -n openclaw --create-namespace \
  --set image.repository=${REPO} \
  --set image.tag=latest \
  --set gcpProject=${PROJECT_ID}
```

## Design

See [DESIGN.md](DESIGN.md) for architecture notes and trade-offs.
