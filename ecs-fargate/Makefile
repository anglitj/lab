# "bootstrap", "up" and "down" show the plan and wait for you to type "yes".
.DEFAULT_GOAL := help
SHELL := bash
.PHONY: help check bootstrap image up test status logs down

SETTINGS := source scripts/settings.sh

help: ## List the available commands
	@awk -F ':.*## ' '/^[a-z-]+:.*## / {printf "%-10s %s\n", $$1, $$2}' $(MAKEFILE_LIST)

check: ## Check the Terraform (no AWS access)
	terraform fmt -recursive -check infra
	for stack in bootstrap app; do \
		terraform -chdir=infra/$$stack init -backend=false -input=false >/dev/null && \
		terraform -chdir=infra/$$stack validate || exit 1; \
	done

bootstrap: ## Once: image registries and certificate
	@scripts/terraform.sh bootstrap apply

image: ## Build, scan and push the app's images to ECR
	@scripts/push-images.sh

up: image ## Create the app or release a new version (COSTS MONEY until "make down")
	@scripts/terraform.sh app apply

test: ## Check that the running app works, from the page to the worker
	@scripts/smoke-test.sh

status: ## Show how many tasks each service runs, and its latest events
	@$(SETTINGS) && aws ecs describe-services --cluster "$$PROJECT" --services frontend backend worker \
		--query 'services[].{service:serviceName,wanted:desiredCount,running:runningCount,latest:events[0].message}' --output table

logs: ## Follow the logs of every container
	@$(SETTINGS) && aws logs tail "/ecs/$$PROJECT" --follow

down: ## Remove the app and its database
	@scripts/terraform.sh app destroy
