# "bootstrap", "up" and "down" show the plan and wait for you to type "yes".
.DEFAULT_GOAL := help
SHELL := bash
.PHONY: help check bootstrap image deploy up down allow-ip kubeconfig argocd status leftovers

SETTINGS := source scripts/settings.sh
KUBECTL := $(SETTINGS) && kubectl --context "$$PROJECT"

help: ## List the available commands
	@awk -F ':.*## ' '/^[a-z-]+:.*## / {printf "%-10s %s\n", $$1, $$2}' $(MAKEFILE_LIST)

check: ## Check the Terraform and the Helm charts (no AWS access)
	terraform fmt -recursive -check infra
	for stack in bootstrap cluster; do \
		terraform -chdir=infra/$$stack init -backend=false -input=false >/dev/null && \
		terraform -chdir=infra/$$stack validate || exit 1; \
	done
	helm lint --strict charts/app -f charts/app/ci/test-values.yaml
	helm lint --strict gitops -f gitops/ci/test-values.yaml

bootstrap: ## Once: state bucket, image registry, certificate, GitHub roles, budget
	@scripts/terraform.sh bootstrap apply

image: ## Build, scan and push the app's images to ECR
	@scripts/push-images.sh

deploy: ## Release the newest images: commits their tag and pushes
	@scripts/set-image-tag.sh "$$(scripts/image-tag.sh)"

up: ## Create or update the cluster (COSTS MONEY until "make down")
	@scripts/terraform.sh cluster apply

down: ## Remove the app, destroy the cluster, then look for leftovers
	@scripts/remove-app.sh
	@scripts/terraform.sh cluster destroy
	@scripts/check-leftovers.sh

allow-ip: ## Let your current IP in again, if it changed since "make up"
	@$(SETTINGS) && ip="$$(curl -fsS -4 --max-time 10 https://checkip.amazonaws.com)" && \
		aws eks update-cluster-config --name "$$PROJECT" \
			--resources-vpc-config "publicAccessCidrs=$$ip/32" --query update.status --output text && \
		aws eks wait cluster-active --name "$$PROJECT"
	@echo 'The Kubernetes API is open to you again. Run "make up" to open the app too.'

kubeconfig: ## Point kubectl at the cluster
	@$(SETTINGS) && aws eks update-kubeconfig --name "$$PROJECT" --alias "$$PROJECT"

argocd: ## Open Argo CD on https://localhost:8443 (user "admin")
	@printf 'Password: '
	@$(KUBECTL) -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d; echo
	@$(KUBECTL) -n argocd port-forward svc/argocd-server 8443:443

status: ## Show the Argo CD apps and the load balancer's address
	@$(KUBECTL) -n argocd get applications
	@$(KUBECTL) -n app get ingress

leftovers: ## List anything from the cluster that still costs money
	@scripts/check-leftovers.sh
