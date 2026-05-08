# YouLend Loan Service — task runner.
#
# `make help` shows all targets. Three layers:
#   1. Local dev: docker-compose (`up`) or KinD (`up-kind`)
#   2. AWS deploy: terraform + helm (`tf-apply`, `deploy`)
#   3. Demo: chaos experiment, smoke test, tear-down

SHELL := /usr/bin/env bash
.SHELLFLAGS := -euo pipefail -c
.DEFAULT_GOAL := help

# Override via environment or `make VAR=value`.
LIVE_DOMAIN ?= $(shell grep -E '^live_domain' infra/terraform/terraform.tfvars 2>/dev/null | sed 's/.*= *"\(.*\)"/\1/' || echo "REPLACE_ME.example.com")
AWS_REGION  ?= eu-west-2
CLUSTER     ?= youlend-takehome
NAMESPACE   ?= default
RELEASE     ?= youlend-loan
IMAGE_TAG   ?= dev

############################
# Help
############################

.PHONY: help
help: ## Show this help.
	@awk 'BEGIN { FS = ":.*?## "; printf "\nUsage: make \033[36m<target>\033[0m\n\nTargets:\n" } /^[a-zA-Z0-9_-]+:.*?## / { printf "  \033[36m%-20s\033[0m %s\n", $$1, $$2 }' $(MAKEFILE_LIST)

############################
# Local dev — docker-compose
############################

.PHONY: up
up: ## Bring up API + SPA locally via docker-compose (port 5000 + 4200).
	docker compose up --build

.PHONY: down
down: ## Stop local docker-compose stack.
	docker compose down -v

############################
# Local dev — KinD
############################

.PHONY: up-kind
up-kind: ## Create KinD cluster + deploy chart with values.dev.yaml.
	kind create cluster --name $(CLUSTER) --config kind/kind-config.yaml || echo "KinD cluster $(CLUSTER) already exists"
	kubectl cluster-info --context kind-$(CLUSTER)
	@echo "Building images and loading into KinD…"
	docker build -t youlend/loan-api:$(IMAGE_TAG) ./api
	docker build -t youlend/loan-web:$(IMAGE_TAG) ./web
	kind load docker-image youlend/loan-api:$(IMAGE_TAG) --name $(CLUSTER)
	kind load docker-image youlend/loan-web:$(IMAGE_TAG) --name $(CLUSTER)
	helm upgrade --install $(RELEASE) infra/helm/youlend-loan \
	  -f infra/helm/youlend-loan/values.dev.yaml \
	  --set api.image.repository=youlend/loan-api \
	  --set api.image.tag=$(IMAGE_TAG) \
	  --set web.image.repository=youlend/loan-web \
	  --set web.image.tag=$(IMAGE_TAG) \
	  --namespace $(NAMESPACE) --create-namespace
	@echo ""
	@echo "Run: kubectl port-forward svc/$(RELEASE)-web 8080:8080"
	@echo "Then: open http://localhost:8080"

.PHONY: down-kind
down-kind: ## Delete the KinD cluster.
	kind delete cluster --name $(CLUSTER)

############################
# AWS — Terraform
############################

.PHONY: tf-init
tf-init: ## Initialize Terraform.
	cd infra/terraform && terraform init

.PHONY: tf-plan
tf-plan: ## Plan Terraform changes.
	cd infra/terraform && terraform plan

.PHONY: tf-apply
tf-apply: ## Apply Terraform (kicks off VPC + EKS + ECR + ALB + Auth0; ~20 min first run).
	cd infra/terraform && terraform apply

.PHONY: tf-destroy
tf-destroy: ## Tear down all AWS infra.
	cd infra/terraform && terraform destroy

.PHONY: tf-output
tf-output: ## Print Terraform outputs (live URL, cluster name, ECR registry, etc).
	cd infra/terraform && terraform output

############################
# AWS — Helm deploy
############################

.PHONY: kubeconfig
kubeconfig: ## Update local kubeconfig for the EKS cluster.
	aws eks update-kubeconfig --region $(AWS_REGION) --name $(CLUSTER)

.PHONY: deploy
deploy: ## Deploy the loan service to EKS via Helm.
	helm upgrade --install $(RELEASE) infra/helm/youlend-loan \
	  -f infra/helm/youlend-loan/values.prod.yaml \
	  --set api.image.tag=$(IMAGE_TAG) \
	  --set web.image.tag=$(IMAGE_TAG) \
	  --namespace $(NAMESPACE) --create-namespace \
	  --atomic --timeout 5m

.PHONY: undeploy
undeploy: ## Uninstall the Helm release (keeps AWS infra).
	helm uninstall $(RELEASE) --namespace $(NAMESPACE)

############################
# Smoke + chaos
############################

.PHONY: smoke-prod
smoke-prod: ## Smoke-test the live URL (SPA root + API health via SPA proxy).
	@echo "Smoke-testing https://$(LIVE_DOMAIN)/"
	@curl -fsS -o /dev/null -w "GET /            → %{http_code}\n" "https://$(LIVE_DOMAIN)/"
	@curl -fsS -o /dev/null -w "GET /api/health  → %{http_code}\n" "https://$(LIVE_DOMAIN)/api/health"

.PHONY: chaos-experiment
chaos-experiment: ## Run the full chaos experiment (load + 5×pod-kill + report). See scripts/chaos-experiment.sh.
	./scripts/chaos-experiment.sh

.PHONY: fill-placeholders
fill-placeholders: ## Fill README/RUNBOOK placeholders (LIVE_DOMAIN, TAKEDOWN_DATE, LOOM_URL, DASHBOARD_URL).
	chmod +x ./scripts/fill-placeholders.sh
	./scripts/fill-placeholders.sh

############################
# CI helpers
############################

.PHONY: test
test: test-api test-web ## Run all unit tests.

.PHONY: test-api
test-api: ## Run .NET API tests.
	cd api && dotnet test --logger "console;verbosity=normal"

.PHONY: test-web
test-web: ## Run Angular smoke tests.
	cd web && npm ci && npm test

.PHONY: lint
lint: ## Lint Terraform + Helm.
	cd infra/terraform && terraform fmt -check && terraform validate
	helm lint infra/helm/youlend-loan

############################
# Tear-down (run before submission deadline ends)
############################

.PHONY: destroy
destroy: undeploy tf-destroy ## Full tear-down — Helm uninstall + Terraform destroy.
	@echo "Tear-down complete. Datadog org and Auth0 application persist; clean up manually if no longer needed."
