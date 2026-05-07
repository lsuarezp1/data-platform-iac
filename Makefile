###############################################################################
# Makefile — data-platform-iac developer shortcuts
# Usage: make <target> ENV=dev|qa|prod
###############################################################################

ENV ?= dev
TF_DIR := environments/$(ENV)
TF := terraform -chdir=$(TF_DIR)

.PHONY: help bootstrap init validate plan apply destroy fmt lint clean

help: ## Show this help
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | \
		awk 'BEGIN {FS = ":.*?## "}; {printf "\033[36m%-20s\033[0m %s\n", $$1, $$2}'

# ─────────────────────────────────────────────────────────────────────────────
# Bootstrap (run once, no ENV needed)
# ─────────────────────────────────────────────────────────────────────────────
bootstrap-init: ## Init the bootstrap backend (run first)
	terraform -chdir=bootstrap init

bootstrap-apply: ## Apply the bootstrap backend
	terraform -chdir=bootstrap apply

# ─────────────────────────────────────────────────────────────────────────────
# Per-environment targets
# ─────────────────────────────────────────────────────────────────────────────
init: ## terraform init for ENV (default: dev)
	$(TF) init -upgrade

validate: init ## terraform validate for ENV
	$(TF) validate

fmt: ## Format all .tf files
	terraform fmt -recursive

lint: fmt validate ## fmt + validate

plan: init ## terraform plan for ENV
	$(TF) plan \
		-var="databricks_account_id=$(DATABRICKS_ACCOUNT_ID)" \
		-var="databricks_client_id=$(DATABRICKS_CLIENT_ID)" \
		-var="databricks_client_secret=$(DATABRICKS_CLIENT_SECRET)" \
		-out=$(TF_DIR)/tfplan

apply: init ## terraform apply for ENV (uses saved plan if present)
	@if [ -f $(TF_DIR)/tfplan ]; then \
		$(TF) apply $(TF_DIR)/tfplan; \
	else \
		$(TF) apply \
			-var="databricks_account_id=$(DATABRICKS_ACCOUNT_ID)" \
			-var="databricks_client_id=$(DATABRICKS_CLIENT_ID)" \
			-var="databricks_client_secret=$(DATABRICKS_CLIENT_SECRET)"; \
	fi

destroy: ## terraform destroy for ENV — DESTRUCTIVE
	@echo "⚠️  Destroying ENV=$(ENV). Press Ctrl+C to cancel..."
	@sleep 5
	$(TF) destroy \
		-var="databricks_account_id=$(DATABRICKS_ACCOUNT_ID)" \
		-var="databricks_client_id=$(DATABRICKS_CLIENT_ID)" \
		-var="databricks_client_secret=$(DATABRICKS_CLIENT_SECRET)"

output: init ## Show terraform outputs for ENV
	$(TF) output

state-list: init ## List all resources in the state for ENV
	$(TF) state list

# ─────────────────────────────────────────────────────────────────────────────
# Convenience targets: apply all envs in order
# ─────────────────────────────────────────────────────────────────────────────
apply-all: ## Apply dev → qa → prod sequentially
	@$(MAKE) apply ENV=dev
	@$(MAKE) apply ENV=qa
	@$(MAKE) apply ENV=prod

clean: ## Remove local .terraform dirs and plan files
	find . -name ".terraform" -type d -exec rm -rf {} + 2>/dev/null; true
	find . -name "tfplan" -exec rm -f {} + 2>/dev/null; true
	find . -name ".terraform.lock.hcl" -exec rm -f {} + 2>/dev/null; true
	@echo "Clean complete"
