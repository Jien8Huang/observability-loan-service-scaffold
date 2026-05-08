# HANDOFF — What you need to do before this submission ships

> The repo is fully scaffolded. Everything that an AI agent could write is in place. This document lists the **manual steps only you can do**: external account setup, deploys that need real AWS credentials, the Loom recording, and the submission email.
>
> Time estimate end-to-end: **~6–8 hours of focused work** if all prerequisites already exist; **~12 hours** including account creation. The order below is the critical path from `docs/plans/2026-05-08-001-...-plan.md`.

---

## 0. One-time prerequisites (1–2 hours, can be done while waiting)

### 0.1 AWS account

- [ ] Sign in to root or create an AWS account.
- [ ] Create an IAM admin user (or use SSO equivalent) — DO NOT use root for everyday operations.
- [ ] Set a billing budget alarm at £200 in `eu-west-2`. Console → Billing → Budgets.
- [ ] `aws configure` locally with the IAM admin user's keys, region `eu-west-2`.
- [ ] Verify: `aws sts get-caller-identity` returns your account ID.

### 0.2 Route53-hosted domain

- [ ] Buy a domain via Route53 (~£10) or confirm you already own one in Route53.
- [ ] Console → Route53 → Registered domains → Register domain. Use a 1-year `.com`, `.io`, or `.dev`.
- [ ] After registration completes (~15 min), confirm the hosted zone exists in Route53 → Hosted zones.
- [ ] Pick a subdomain like `youlend-takehome.<your-domain>` for the live URL. Note the zone ID.

> **Why Route53-only:** external registrars require NS-delegation propagation (up to 24h). The plan's feasibility review flagged this as a Day-2 risk-eliminator. Spend the £10.

### 0.3 Auth0 tenant + Management M2M app

- [ ] Sign up at https://auth0.com. Free tier is enough.
- [ ] Pick the EU region during signup (matches `datadoghq.eu` and `eu-west-2`).
- [ ] **Create a Management M2M application** (this is the one Terraform-can't-bootstrap step):
  1. Auth0 Dashboard → Applications → Applications → Create Application.
  2. Type: **Machine to Machine**. Name: `YouLend Take-home Terraform`.
  3. Authorize the **Auth0 Management API**. Grant scopes: `read:clients`, `create:clients`, `update:clients`, `delete:clients`, `read:branding`, `update:branding`.
  4. Copy the Domain (e.g. `youlend-takehome.eu.auth0.com`), Client ID, Client Secret.
- [ ] You'll paste these into `terraform.tfvars` in step 1.

### 0.4 Datadog free trial — **do this on Day 4, not Day 0**

The 14-day trial starts the moment you sign up. Signing up Day 4 maximises the post-submission reviewer window before the account drops to free tier (where APM and log management stop).

For now, just earmark it. Step 5 will tell you when to do it.

---

## 1. Configure Terraform (30 min)

```bash
cd infra/terraform
cp terraform.tfvars.example terraform.tfvars
```

Edit `terraform.tfvars`:

- [ ] `live_domain` — `youlend-takehome.<your-domain>`.
- [ ] `route53_zone_id` — leave empty for auto-discovery, or paste from step 0.2.
- [ ] `github_org` + `github_repo` — your GitHub org/user and repo name (you'll create the repo in step 2).
- [ ] `auth0_domain` — from step 0.3.
- [ ] `auth0_management_client_id` — from step 0.3.
- [ ] `auth0_management_client_secret` — from step 0.3 (set as env: `export TF_VAR_auth0_management_client_secret=...` to keep out of the file).
- [ ] `datadog_*` — leave empty for now; fill in step 5.

```bash
make tf-init
make tf-plan       # confirm the plan looks sane (~80 resources)
```

---

## 2. Create the GitHub repo + push code (15 min)

```bash
# From repo root
git add -A
git commit -m "feat: initial scaffold of YouLend take-home submission"
gh repo create <your-org>/youlend-loan-takehome --public --source=. --remote=origin --push
```

(Or use the GitHub web UI → create repo → push existing.)

---

## 3. First Terraform apply (~30 min wall-clock; ~25 of which is EKS provisioning)

```bash
make tf-apply
```

This brings up:
- VPC + subnets + NAT + VPC endpoints (~3 min)
- 2× ECR repositories (instant)
- IAM OIDC identity provider for GitHub Actions (instant)
- EKS cluster + managed node group (~18–25 min)
- AWS Load Balancer Controller IRSA + Helm release (~3 min)
- ACM certificate + DNS-01 validation (~10 min once Route53 records propagate)
- Auth0 SPA application (instant)
- chaos-mesh Helm release (~2 min)

> ⏱ **Cluster brings up while you make tea.** Leave it running. Come back in 30 min.

After it completes:

```bash
make kubeconfig
kubectl get nodes        # should show 2 Ready nodes
kubectl get pods -A      # coredns, kube-proxy, ALB controller, chaos-mesh all Ready
make tf-output           # capture cluster_name, ECR registry, Auth0 client ID
```

- [ ] Note the **Auth0 client ID** (`auth0_client_id` output) — paste it into `infra/helm/youlend-loan/values.prod.yaml` (`web.config.auth0ClientId`).
- [ ] Note the **ACM certificate ARN** (in AWS Console → ACM) — paste it into `values.prod.yaml` (`ingress.certificateArn`).
- [ ] Note the **ECR registry** (`ecr_registry` output) — paste prefixes into `values.prod.yaml` (`api.image.repository` and `web.image.repository`).
- [ ] Update `values.prod.yaml` `ingress.host` and `api.env.allowedOrigin` to your `live_domain`.

---

## 4. First deploy to EKS (15 min)

### 4.1 Build + push images locally (one-time, before CI is wired)

```bash
ECR_REGISTRY=$(cd infra/terraform && terraform output -raw ecr_registry)
SHA=$(git rev-parse --short=8 HEAD)

aws ecr get-login-password --region eu-west-2 | \
  docker login --username AWS --password-stdin "${ECR_REGISTRY}"

docker build -t "${ECR_REGISTRY}/youlend/loan-api:${SHA}" -t "${ECR_REGISTRY}/youlend/loan-api:latest" ./api
docker build -t "${ECR_REGISTRY}/youlend/loan-web:${SHA}" -t "${ECR_REGISTRY}/youlend/loan-web:latest" ./web

docker push "${ECR_REGISTRY}/youlend/loan-api:${SHA}" && docker push "${ECR_REGISTRY}/youlend/loan-api:latest"
docker push "${ECR_REGISTRY}/youlend/loan-web:${SHA}" && docker push "${ECR_REGISTRY}/youlend/loan-web:latest"
```

### 4.2 Helm release

```bash
make deploy IMAGE_TAG=${SHA}
kubectl get pods -n default       # both api + web pods Ready
kubectl get ingress -n default    # ALB DNS appears in ADDRESS
```

### 4.3 Second-pass Terraform apply for the Route53 alias

```bash
ALB_DNS=$(kubectl get ingress youlend-loan -n default -o jsonpath='{.status.loadBalancer.ingress[0].hostname}')
cd infra/terraform
terraform apply -var="alb_dns_name=${ALB_DNS}"   # adds Route53 A-record alias
```

DNS propagates in ~60s. Then:

```bash
make smoke-prod        # GET /api/health → 200; GET / → 200
```

✅ **Day 2 milestone reached.** Live URL works.

---

## 5. Sign up for Datadog + finish observability (Day 4)

### 5.1 Datadog free trial

- [ ] Sign up at https://www.datadoghq.com/free-datadog-trial/. Pick the **EU site** (`datadoghq.eu`).
- [ ] Note the trial start date — it determines your URL takedown date (sign up day + 14 days).
- [ ] Generate an API key + APP key. Console → Organization Settings → API Keys / Application Keys.

### 5.2 Add keys to Terraform

```bash
# One option: env vars (recommended — keeps tfvars clean)
export TF_VAR_datadog_api_key=<your-api-key>
export TF_VAR_datadog_app_key=<your-app-key>

cd infra/terraform
terraform apply
```

This brings up:
- Datadog Agent DaemonSet (with OTLP receiver enabled)
- Fluent Bit DaemonSet (JSON log shipping with `dd.trace_id` correlation)
- Datadog dashboard (RED metrics + K8s health)
- Datadog monitors (high 5xx rate, p95 latency)

### 5.3 Verify trace↔log correlation

This is the most-likely-to-fail piece. Verify it works **before** running the chaos experiment.

1. Generate one request: `curl -fsS https://${LIVE_DOMAIN}/api/health`.
2. Wait ~60 seconds.
3. Open Datadog APM → Services → `youlend-loan-api`. The trace appears.
4. Click the trace → expand a span → click "View related logs".
5. **If logs appear**: ✅ correlation works.
6. **If logs are empty**: read `RUNBOOK.md` → "Trace ↔ Log correlation troubleshooting" decision tree. Most likely fix is the trace_id format toggle in `api/src/Logging/DatadogTraceEnricher.cs`.

### 5.4 Update README + RUNBOOK with real URLs

```bash
DASHBOARD_URL=$(cd infra/terraform && terraform output -raw dashboard_url)
# Replace placeholders in README.md and RUNBOOK.md
```

✅ **Day 4 milestone reached.** Observability stack is live.

---

## 6. Run the chaos experiment + write the chaos report (Day 5 morning)

```bash
make chaos-experiment    # ~8 min total
```

While it runs, capture screenshots from the Datadog dashboard at the moments listed in `chaos/README.md` ("Capturing the chaos report"). Save to `docs/screenshots/`.

After the run:

- [ ] Open `docs/chaos-report.md` and replace every `<…>` placeholder with observed values from your Datadog dashboard.
- [ ] Pull the MTTR from the Datadog event timeline for the `loan-api-high-5xx-rate` monitor.
- [ ] Commit + push: `git add docs/chaos-report.md docs/screenshots/ && git commit -m "docs: chaos experiment results"`

---

## 7. CI/CD wiring (15 min)

### 7.1 Add the deploy role ARN to GitHub repo secrets

```bash
ROLE_ARN=$(cd infra/terraform && terraform output -raw github_actions_role_arn)
gh secret set AWS_DEPLOY_ROLE_ARN --body "${ROLE_ARN}"
gh variable set LIVE_DOMAIN --body "${LIVE_DOMAIN}"
```

### 7.2 Trigger the deploy workflow

```bash
git commit --allow-empty -m "ci: trigger deploy workflow"
git push origin main
gh run watch        # confirm green pipeline
```

✅ Pipeline green; pods restart with the new SHA tag. CI is self-sustaining from here.

---

## 8. Record the Loom (Day 5 afternoon, ~3–4 hours including takes)

Pre-flight (do this before you hit Record):

- [ ] Live URL works (`make smoke-prod`).
- [ ] Datadog dashboard has fresh traffic (run `make chaos-experiment` once more if needed).
- [ ] Browser tabs pre-arranged: live URL, Datadog dashboard, Datadog APM, GitHub repo.
- [ ] Loom desktop app or browser extension ready. Audio levels checked.

Recording (3–5 min target — most candidates re-record 2–4 times):

1. **(0:00–0:30)** Intro: who you are, what this is, repo URL, live URL, takedown date.
2. **(0:30–1:30)** Live URL demo: login flow, create a loan, list, delete. Show the in-memory state — note "this is intentional per the brief".
3. **(1:30–2:30)** Datadog APM: pick a recent trace, expand a span, demonstrate "View related logs" populating. **This is the headline moment for the SRE narrative.**
4. **(2:30–3:30)** Run `make chaos-experiment` (or replay a pre-recorded run since 8 min is too long for a 5-min Loom). Show monitor going to ALERT, dashboard reflecting chaos, monitor recovering.
5. **(3:30–4:00)** Outro: README + RUNBOOK + chaos report walkthrough preview. Close on takedown date.

- [ ] Trim, add captions if useful, generate the share URL.
- [ ] Replace `<loom-url>` in `README.md` and commit.

---

## 9. Submit (15 min)

### 9.1 Final repo polish

- [ ] Walk the README cold (or have a friend walk it). Goal: clone → live URL demo step in <10 minutes.
- [ ] Replace every `<live_domain>`, `<takedown_date>`, `<loom-url>`, `<dashboard-url>` placeholder in README.md, RUNBOOK.md, chaos-report.md.
- [ ] Confirm `git status` is clean and main branch is pushed.

### 9.2 Submission email

To: `omar.din@youlend.com`, `charlotte.rodrigues@youlend.com`
Subject: `Take-home submission — <Your Name>`
Body (template):

```
Hi Omar and Charlotte,

Take-home submission for the Observability Platform Engineer role:

  Repo:      https://github.com/<your-org>/youlend-loan-takehome
  Live URL:  https://<live_domain>/  (active until <takedown_date>)
  Loom:      <loom-url>  (~4 min walkthrough)

The README is the entry point — it links to the RUNBOOK, chaos report,
and Datadog dashboard. Happy to share read-only Datadog access on request.

Thanks for the time — looking forward to the technical interview.

— <Your Name>
<your phone or LinkedIn>
```

✅ **Submission complete.** Set a calendar reminder to run `make destroy` on `<takedown_date + 1>`.

---

## What's NOT in the repo (intentional gaps)

These are explicit non-goals from the requirements doc. Mention them in the interview if asked:

- **No JWT validation on the API itself** — Auth0 protects the SPA only. Production: add JWT bearer middleware. (Documented in RUNBOOK.md "Production hardening".)
- **No persistent storage** — in-memory store, lost on pod restart. Per the brief's bonus 2.
- **No multi-AZ failover** — single-AZ for cost. Production: multi-AZ + Karpenter spot fallback.
- **No External Secrets Operator** — Datadog API key in a Kubernetes Secret directly. Production: AWS Secrets Manager + ESO.
- **No automated alert routing** — monitors route to email. Production: PagerDuty integration.
- **No automatic rollback on regression** — `helm upgrade --atomic` rolls back on failed deploys, but not on increased 5xx after a successful deploy. Production: Argo Rollouts.
- **No Backstage `catalog-info.yaml`** — listed as stretch in the plan; cut for time.
- **No formal SLO + burn-rate alerts** — listed as stretch in the plan. The 5-minute monitor is the minimum-viable substitute.

---

## If you hit a blocker

The four most likely failure modes during execution (in order of probability):

1. **Datadog Agent OTLP receiver not reachable from API pods.** Fix: confirm `datadog.otlp.receiver.protocols.http.enabled: true` in the Helm values (`observability/datadog-agent/values.yaml`). Test reachability: `kubectl exec <api-pod> -- wget -qO- http://$HOST_IP:4318/`.

2. **Trace↔log correlation not linking in UI.** Fix: see RUNBOOK.md "Trace ↔ Log correlation troubleshooting" decision tree. Trace_id format mismatch is the #1 cause.

3. **GHA OIDC `sub` claim mismatch.** Symptom: `aws-actions/configure-aws-credentials` step fails with auth error. Fix: confirm the `sub` claim in `infra/terraform/github-oidc.tf` matches `repo:<your-org>/<your-repo>:ref:refs/heads/main` exactly. Re-apply Terraform after editing.

4. **ACM certificate stuck in `PENDING_VALIDATION`.** Fix: confirm Route53 records for `_acme-challenge.<live_domain>` exist. They are created automatically by `acm.tf`; if not, check zone delegation. Wait up to 15 min before assuming failure.

For anything else, the RUNBOOK's diagnostic queries are the right starting point.
