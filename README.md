# YouLend Loan Service — Take-Home Submission

> A deployed-on-EKS, OpenTelemetry-instrumented, chaos-tested loan microservice.
>

## What this is

The brief asks for a CRUD loan API + Angular SPA + Docker/K8s deployment. The role asks for **observability/SRE** depth. This submission is built to answer both — the surface area is the brief; the *construction* is built like a service a YouLend engineer would actually own:

- **OpenTelemetry .NET SDK** instrumented from day one (vendor-neutral; happens to point at Datadog).
- **Datadog Agent** with OTLP receiver enabled, **Fluent Bit DaemonSet** shipping JSON-structured logs, and **trace↔log correlation** working in the Datadog UI.
- **A real chaos experiment** (`chaos-mesh PodChaos` + `k6` load) with a written hypothesis, captured screenshots, and an MTTR measurement.
- **A runbook** (`RUNBOOK.md`) that maps every alert to diagnostic Datadog queries and concrete first-responder steps.
- **Terraform-managed everything**: VPC, EKS, ECR, ALB controller, ACM cert, Route53, Auth0 SPA app, Datadog Agent, Fluent Bit, chaos-mesh, dashboard, monitors. One `terraform apply` (after manual prerequisites, see HANDOFF.md) brings the entire stack up.
- **GitHub Actions CI/CD** with AWS OIDC federation — no long-lived AWS keys.

## Architecture

```mermaid
flowchart TB
    Dev[Developer] -->|git push main| GH[GitHub]
    GH -->|GHA: lint/test/Trivy/build/push| ECR[AWS ECR]
    GH -->|GHA: helm upgrade --atomic| EKS

    User[Reviewer / End user] -->|HTTPS| ALB[AWS ALB + ACM]
    ALB -->|/| SPA[Angular SPA pod]
    SPA -->|Auth0 OIDC| Auth0[(Auth0 SPA app)]
    SPA -->|/api/* proxied by nginx| API[.NET 8 API pod]

    subgraph EKS[AWS EKS · eu-west-2]
        SPA
        API
        FB[Fluent Bit DaemonSet]
        DDA[Datadog Agent DaemonSet]
        CM[chaos-mesh]
    end

    API -->|OTLP HTTP :4318| DDA
    API -->|stdout JSON| FB
    FB -->|HTTPS| DD[(Datadog SaaS · datadoghq.eu)]
    DDA -->|HTTPS| DD
    CM -.->|injects PodChaos| API

    DD -->|alert| Email[Email / Slack]
```

## Reviewer path (~10 minutes)

1. **Repository** — you're here. Code is organised by component. The headline artefacts for SRE thinking are:
   - `RUNBOOK.md` — alerts → diagnostics → mitigations.
   - `chaos/` — the experiment YAML.
   - `observability/` — Fluent Bit pipeline, Datadog Agent values, dashboard + monitors as Terraform HCL.
2. **Datadog dashboard** (read-only invite available) — RED metrics + pod health + log stream, all filterable by `env` / `service` / `version` template variables.

## Repository layout

```
.
├── api/                          .NET 8 Loan API (Minimal APIs + OTel + structured JSON logs)
│   ├── src/                      source — Models, Stores, Endpoints, Telemetry, Logging
│   ├── tests/                    xUnit + FluentAssertions + WebApplicationFactory
│   └── Dockerfile                multi-stage build, non-root, healthcheck
├── web/                          Angular 17 SPA with @auth0/auth0-angular
│   ├── src/app/                  standalone components, signal-based state
│   ├── nginx.conf.template       serves SPA, proxies /api → API service (prefix stripped)
│   ├── entrypoint.sh             templates assets/config.js from env at container start
│   └── Dockerfile                node build → nginx alpine
├── infra/
│   ├── terraform/                VPC, EKS, ECR, ALB controller, ACM, Route53, Auth0,
│   │                             chaos-mesh, Datadog agent, Fluent Bit, GHA OIDC,
│   │                             dashboard + monitors
│   └── helm/youlend-loan/        one chart, two Deployments, one Ingress, dev/prod values
├── observability/
│   ├── datadog-agent/values.yaml   OTLP gRPC + HTTP receivers explicitly enabled
│   ├── fluent-bit/values.yaml      tail → kubernetes → parse JSON → modify (dd.*) → datadog
│   ├── dashboards/                 RED metrics + K8s health, datadog_dashboard HCL
│   └── monitors/                   high 5xx rate, p95 latency
├── chaos/
│   ├── pod-chaos-api-kill.yaml     PodChaos resource, action: pod-kill, mode: one
│   └── README.md                   hypothesis + SLO target + run instructions
├── load/
│   ├── k6-loan-load.js             10 RPS sustained, lifecycle: POST → GET → DELETE
│   └── k6-job.yaml                 in-cluster Kubernetes Job
├── scripts/chaos-experiment.sh     orchestrates: load + 5×60s pod-kill + report capture
├── .github/workflows/              ci.yml (every push) + deploy.yml (main, OIDC-federated)
├── kind/kind-config.yaml           local-dev cluster (KinD)
├── docker-compose.yml              local dev: API + SPA, no AWS, no observability
├── RUNBOOK.md                      alert → diagnosis → mitigation
├── HANDOFF.md                      manual prerequisites + first-deploy walkthrough
└── Makefile                        task runner (`make help` for targets)
```

## Local development

### Quickest path — docker-compose

```bash
make up
# API:  http://localhost:5000  (Swagger at /swagger)
# SPA:  http://localhost:4200  (login UI; works without Auth0 if you bypass /loans guard)
```

Auth0 won't connect with the placeholder client ID; comment out the `canActivate: [AuthGuard]` route guard in `web/src/app/app.routes.ts` for offline UI testing.

### Full K8s simulation — KinD

```bash
make up-kind
kubectl port-forward svc/youlend-loan-web 8080:8080
# open http://localhost:8080
```

Brings up KinD, builds and side-loads both images, applies the Helm chart with `values.dev.yaml` (no Datadog Agent, no Fluent Bit, no Ingress — KinD has no ALB controller).

### Running tests

```bash
make test          # both API and Web
make test-api      # .NET only
make test-web      # Angular only
make lint          # Terraform fmt + validate, helm lint
```

## Deploying to AWS

See [`HANDOFF.md`](HANDOFF.md) for the full walk-through. Short version:

1. Create an AWS account, IAM admin user, set a budget alarm.
2. Buy a Route53 domain (~£10).
3. Create an Auth0 tenant + Management M2M app (one-time prerequisite).
4. Sign up for the Datadog free trial on `datadoghq.eu` (do this on Day 4 to maximise reviewer window).
5. Copy `infra/terraform/terraform.tfvars.example` → `terraform.tfvars`, fill in real values.
6. `make tf-apply` — VPC + EKS + ECR + ALB controller + Auth0 app come up (~25 min first time).
7. `make deploy` — Helm release deploys to EKS.
8. `make smoke-prod` — confirms the live URL returns 200.

## Demo: chaos experiment

Once deployed:

```bash
make chaos-experiment
# Runs ~8 minutes:
#   1. k6 load Job in-cluster (10 RPS for 8m)
#   2. 60s steady-state baseline
#   3. 5× chaos kill (60s each)
#   4. 60s recovery wait
#   5. Capture k6 logs to load/last-run.log
```

```bash
make destroy
```

This runs `helm uninstall` then `terraform destroy`. Datadog org and Auth0 application persist; archive them via their respective dashboards.

## Documents in this repo (in reading order for reviewers)

1. **[`RUNBOOK.md`](RUNBOOK.md)** — what an on-call does when an alert fires.
2. **[`docs/chaos-report.md`](docs/chaos-report.md)** — chaos experiment writeup.
3. **[`HANDOFF.md`](HANDOFF.md)** — manual prerequisites + first-deploy walkthrough.

## What I'd add next (production hardening)

- **Real authn on the API** — JWT validation middleware (currently Auth0 protects the SPA only; documented limitation).
- **Burn-rate SLO alerts** — pair the existing 5-minute monitor with 1-hour fast-burn + 6-hour slow-burn (Google SRE workbook chapter 5).
- **HPA + cluster-autoscaler** — currently fixed 2 replicas; add request-rate-driven HPA + Karpenter.
- **ArgoCD GitOps** — currently `helm upgrade` from CI; ArgoCD adds drift detection + sync waves.
- **Backstage `catalog-info.yaml` + service scorecard** — surface service health to engineers other than the on-call.
- **PagerDuty integration** — monitors currently route to email; production would route via Datadog → PagerDuty.
- **External Secrets Operator** — Datadog API key currently in a Kubernetes Secret directly populated from Terraform.
- **Multi-AZ EKS** — single-AZ for cost in the demo; multi-AZ + spot fallback for production.
