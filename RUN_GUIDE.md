# Run Guide

Step-by-step deployment of OpenClaw on GCP.

## Prerequisites

- GCP project with billing enabled
- `gcloud`, `terraform >= 1.5`, `kubectl`, `helm 3`, `docker`
- Owner or Editor on the project (needed for the first-time bootstrap; the Terraform IAM bindings can be tightened afterward)

Throughout this guide replace `YOUR_PROJECT_ID` with your actual ID (example: `project-d488f26b-c261-4fdc-857`).

## 1. Local auth

```bash
gcloud auth login
gcloud auth application-default login
gcloud config set project YOUR_PROJECT_ID
```

The APIs required (`compute`, `container`, `artifactregistry`, `iam`, `iamcredentials`, `secretmanager`, `cloudresourcemanager`) are enabled by Terraform itself — no manual `gcloud services enable`.

## 2. Terraform — provision infrastructure

```bash
cd terraform
cp terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars:
#   project_id        = "YOUR_PROJECT_ID"
#   github_repository = "your-org/openclaw"   # optional; enables WIF for CI
terraform init
terraform apply
```

Terraform creates:

- VPC (`openclaw-vpc`) + subnet (`openclaw-subnet`) with secondary ranges for pods and services
- GKE cluster (`openclaw-gke`) with Workload Identity, shielded nodes, autoscaling node pool
- Artifact Registry Docker repo (`openclaw`)
- GCP service accounts: `openclaw@…` (app) and `openclaw-ci@…` (CI)
- Secret Manager secret `openclaw-api-key` (empty — add a version below)
- Workload Identity Federation pool + provider for GitHub Actions (if `github_repository` is set)

Grab the outputs:

```bash
terraform output
```

Useful ones: `image_repository`, `ci_service_account_email`, `workload_identity_provider`, `gke_get_credentials_command`.

## 3. Put the real secret in Secret Manager

Terraform makes the secret *container*; you add the value so it never touches git:

```bash
echo -n "my-real-api-key" | gcloud secrets versions add openclaw-api-key \
  --data-file=- --project=YOUR_PROJECT_ID
```

The app reads this at startup through its service account — no Kubernetes Secret needed.

## 4. GitHub Secrets (only if using CI)

Add these in the repo → Settings → Secrets and variables → Actions:

| Name | Value |
|---|---|
| `GCP_PROJECT` | `YOUR_PROJECT_ID` |
| `GCP_REGION` | `us-central1` |
| `GKE_CLUSTER_NAME` | `openclaw-gke` |
| `WIF_PROVIDER` | `terraform output -raw workload_identity_provider` |
| `GCP_SERVICE_ACCOUNT` | `terraform output -raw ci_service_account_email` |

## 5. Configure kubectl

```bash
$(terraform output -raw gke_get_credentials_command)
kubectl cluster-info
```

## 6. Deploy

### Option A — let GitHub Actions do it

Push to `main`. The workflow at [.github/workflows/deploy.yml](.github/workflows/deploy.yml) builds, pushes, and runs `helm upgrade --install --wait`.

### Option B — deploy from your machine

```bash
cd ..   # back to repo root
PROJECT_ID=$(terraform -chdir=terraform output -raw project_id)
REGION=$(terraform -chdir=terraform output -raw region)
REPO=$(terraform -chdir=terraform output -raw image_repository)

gcloud auth configure-docker ${REGION}-docker.pkg.dev --quiet
docker build -t ${REPO}:latest .
docker push ${REPO}:latest

# one-time pull secret so pods can pull from Artifact Registry
kubectl create namespace openclaw --dry-run=client -o yaml | kubectl apply -f -
kubectl create secret docker-registry artifact-registry-secret \
  --docker-server=${REGION}-docker.pkg.dev \
  --docker-username=oauth2accesstoken \
  --docker-password="$(gcloud auth print-access-token)" \
  -n openclaw --dry-run=client -o yaml | kubectl apply -f -

helm upgrade --install openclaw ./helm/openclaw \
  -n openclaw --create-namespace \
  --set image.repository=${REPO} \
  --set image.tag=latest \
  --set gcpProject=${PROJECT_ID} \
  --wait --timeout 5m
```

## 7. Verify

```bash
kubectl get pods,svc,ingress,hpa -n openclaw
kubectl logs -n openclaw -l app=openclaw --tail=50

# External IP (takes a minute or two for GCE LB to provision)
kubectl get ingress openclaw -n openclaw -w
```

Once the Ingress shows an address:

```bash
INGRESS_IP=$(kubectl get ingress openclaw -n openclaw -o jsonpath='{.status.loadBalancer.ingress[0].ip}')
curl http://${INGRESS_IP}/health
curl http://${INGRESS_IP}/
```

## 8. Teardown

```bash
helm uninstall openclaw -n openclaw
kubectl delete ns openclaw
cd terraform
terraform destroy
```

## Troubleshooting

**Image pull errors** — Ingress or deployment showing `ImagePullBackOff`? Recreate the pull secret:
```bash
kubectl -n openclaw delete secret artifact-registry-secret --ignore-not-found
kubectl create secret docker-registry artifact-registry-secret \
  --docker-server=us-central1-docker.pkg.dev \
  --docker-username=oauth2accesstoken \
  --docker-password="$(gcloud auth print-access-token)" \
  -n openclaw
```

**Ingress shows no address** — GCE Ingress can take 2–5 minutes to provision. Check events: `kubectl describe ingress openclaw -n openclaw`.

**App 500s reading secret** — Confirm the Workload Identity binding:
```bash
kubectl -n openclaw get sa openclaw-sa -o yaml | grep iam.gke.io
gcloud iam service-accounts get-iam-policy openclaw@YOUR_PROJECT_ID.iam.gserviceaccount.com
```
The binding should include `serviceAccount:YOUR_PROJECT_ID.svc.id.goog[openclaw/openclaw-sa]`.

**Helm rollback** — `helm rollback openclaw -n openclaw`. Each release carries the commit SHA as the image tag, so the rollback points at the previous known-good image.
