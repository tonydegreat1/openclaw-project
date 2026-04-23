# Design Decisions

## Topology

```
  GitHub push ──► Actions (WIF) ──► Artifact Registry ──► GKE
                                                           │
                        ┌──────────────────────────────────┼──────────────┐
                        ▼                                  ▼              ▼
                  Namespace: openclaw              NetworkPolicy       HPA (2–5)
                  ├── Deployment (probes, limits)
                  ├── Service (ClusterIP)          ConfigMap ──┐
                  ├── Ingress (GCE LB)             Secret? ────┤
                  └── ServiceAccount ──► GCP SA ──► Secret Manager
                           (Workload Identity)
```

## Infrastructure (Terraform)

- **Custom VPC** (`10.10.0.0/16`) with a VPC-native GKE setup: secondary ranges for pods (`10.20.0.0/16`) and services (`10.30.0.0/20`). Default auto-subnets are off to keep the blast radius small.
- **GKE cluster** on the `REGULAR` release channel, deletion protection off (makes teardown in a demo project cheap), shielded nodes on, and Workload Identity enabled at the cluster level.
- **Node pool** with autoscaling (1–3 per zone by default), auto-repair + auto-upgrade, and `GKE_METADATA` so pods pick up the Workload Identity metadata server instead of the legacy GCE one.
- **Artifact Registry** Docker repo in the same region as the cluster — keeps pulls on the backbone.
- **Two GCP service accounts**:
  - `openclaw@…` — the app's runtime identity (WI-bound to the `openclaw-sa` KSA). Only gets `logging.logWriter` and `secretmanager.secretAccessor` on its one secret.
  - `openclaw-ci@…` — used by CI. Gets `artifactregistry.writer` and `container.developer`. Nothing else.
- **Workload Identity Federation** for GitHub Actions (OIDC). No downloaded JSON key. The provider has an attribute condition pinning it to a specific repo so a stolen token from another repo can't impersonate the CI SA.
- **APIs enabled by Terraform itself** so a fresh project doesn't need manual `gcloud services enable ...`.

## Kubernetes (Helm)

- **Namespace is a chart resource** (not just `--create-namespace`). It lives in source, it gets the `name: openclaw` label used by any NetworkPolicy selectors.
- **Deployment** runs as a non-root user (UID 10001), read-only root filesystem, drops all capabilities, `seccompProfile: RuntimeDefault`. Health checks hit `/health`; probes are tuned so a slow first boot (gunicorn + Cloud Logging setup) doesn't get killed.
- **Rolling update** with `maxUnavailable: 0` — no capacity dip during deploys given the small replica count.
- **Service** is ClusterIP — nothing in the cluster needs a NodePort; external reach is via Ingress.
- **Ingress** defaults to `ingressClassName: gce` so a vanilla GKE cluster gets an external L7 LB with no extra controller install. The chart supports swapping to `nginx` by changing `ingress.className`.
- **HPA** on CPU (2–5 pods, 70% target) is a reasonable default for a stateless HTTP app; more sophisticated scaling (RPS, custom metrics) can be layered in later without template changes.
- **NetworkPolicy** locks ingress to pods from the ingress namespace + peer openclaw pods. Disabled by default when `ingress.className=gce` because GCLB health checks come from Google IP ranges, not a cluster namespace; flip it on when using ingress-nginx.
- **RBAC** gives the app's KSA read on ConfigMaps and Secrets in its own namespace — nothing broader.

## Secrets & Configuration

- **Config (non-secret)** — `values.yaml.config` → rendered to `openclaw-config` ConfigMap → mounted via `envFrom`. Changing it rolls pods (pod template annotation is a checksum of the ConfigMap).
- **Secrets** — Two supported paths, depending on security posture:
  1. **Secret Manager (default)** — Terraform creates `openclaw-api-key`; app reads via its Workload Identity at startup. Nothing secret ever enters Kubernetes.
  2. **K8s Secret** — `secret.create=true`; CI injects values via `--set-string`. Useful for dev clusters. Still never committed.
- **Nothing sensitive is committed.** `.gitignore` excludes `terraform.tfvars`, service-account JSONs, and `.env*` files.

## CI/CD

- Trigger: `push` to `main` (plus manual dispatch).
- Auth: GitHub OIDC → WIF provider → `openclaw-ci` SA. No long-lived keys.
- Pipeline: build → push (SHA + `latest`) → ensure pull secret → `helm lint` → `helm upgrade --install --wait` → verify rollout.
- Tagging: each image carries the commit SHA, so rollbacks are a single `helm rollback` away and the Deployment's image reference is always traceable.
