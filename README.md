# gke-platform-sre

A small but complete SRE / Platform Engineering lab. It runs **for free** in a GitHub Codespace on a local Kubernetes cluster (kind): Helm deployments to dev and prod, Prometheus + Grafana + alerting, NetworkPolicy, self-service environments that expire, an incident drill, and a CI pipeline that tests every change on a throwaway cluster.

The production design for Google Cloud (private GKE, VPC, Cloud NAT, least-privilege IAM, KMS, Secret Manager, Artifact Registry, GitHub OIDC) is kept as Terraform code. CI validates it on every change, but it is not applied, so it costs nothing.

**Step-by-step guide (Spanish, beginner friendly):** [`docs/GUIA_PASO_A_PASO.md`](docs/GUIA_PASO_A_PASO.md)

## Quick start

1. Open the repository in a Codespace (**Code > Codespaces > Create codespace on main**). The devcontainer installs kind, kubectl, Helm and Terraform.
2. `./scripts/up.sh` creates the cluster, builds the app, installs monitoring, deploys dev and prod, and runs a smoke test.
3. `./scripts/open.sh grafana|prometheus|app` opens a tunnel to a service.
4. `./scripts/down.sh` deletes the cluster.

## Architecture

```mermaid
flowchart LR
  dev[Developer] -->|push / PR| gh[GitHub Actions]
  gh -->|validate| tf[Terraform GCP code]
  gh -->|build + deploy + smoke test| kci[kind cluster in runner]
  gh -->|push image| ghcr[ghcr.io]
  subgraph cs[GitHub Codespace]
    subgraph kind[kind cluster]
      devns[demo-dev]
      prodns[demo-prod]
      envs[demo-* self-service, TTL]
      mon[monitoring: Prometheus, Alertmanager, Grafana]
    end
  end
  mon -->|ServiceMonitor scrape /metrics| devns & prodns
```

## What this demonstrates

| Area | Implementation |
|------|----------------|
| Infrastructure as Code | Terraform for GCP: VPC, subnets, Cloud NAT, private GKE, node pool, KMS (CMEK for etcd secrets), Secret Manager, Artifact Registry, IAM. `fmt` and `validate` run in CI |
| Kubernetes / Helm | Own chart: probes, non-root, read-only filesystem, dropped capabilities, no SA token, PDB, NetworkPolicy, per-environment values |
| Secrets | Kubernetes Secret generated at deploy time, never in Git, mounted read-only (GCP design: Secret Manager + Workload Identity) |
| CI/CD | GitHub Actions: IaC/Helm/shell/Python checks, deploy to an ephemeral kind cluster, smoke tests, image published to ghcr.io from `main` |
| Pipeline security | Actions pinned to commit SHAs, minimal `permissions:`, built-in `GITHUB_TOKEN` (no stored secrets) |
| Observability | kube-prometheus-stack sized for 2 vCPU, ServiceMonitor, PrometheusRule alerts, Grafana RED dashboard |
| Automation / toil | `new_env.sh` (validated self-service environments with owner + TTL) and `cleanup_envs.py` (expiry cleanup), both tested in CI |
| Incident management | Chaos endpoints (dev only, verified off in prod by CI), drill runbook and post-mortem template |

## Repository layout

```
.devcontainer/  Codespace definition (kind, kubectl, helm, terraform)
kind/           local cluster config
app/            Flask demo service (+ Dockerfile)
helm/           demo-app chart (values-dev / values-prod)
monitoring/     kube-prometheus-stack values + Grafana dashboard
scripts/        up.sh, down.sh, open.sh, smoke_test.sh, new_env.sh, cleanup_envs.py
terraform/      GCP infrastructure (validated, not applied); gcp-reference/ has the GCP bootstrap, workflows and guide
docs/           step-by-step guide, incident drill, post-mortem template
.github/        ci.yml
```

## Known trade-offs (and what I would do next)

- **Local cluster instead of GKE** to keep the lab free. The GCP design is in `terraform/`. Next step with a budget: apply it and switch CI to deploy through Workload Identity Federation (see `terraform/gcp-reference/`).
- **Single node, namespaces as environments.** Production would use separate clusters or projects per environment.
- **No persistent storage for Prometheus** (1-day retention). Next: a PVC and remote write.
- **No Ingress / TLS.** Access is through `kubectl port-forward`. Next: Gateway API + cert-manager.
- **SLOs are described, not enforced.** Next: SLIs/SLOs with multi-window burn-rate alerts.
