SHELL := bash
.SHELLFLAGS := -eu -o pipefail -c

TF ?= terraform
BACKEND_CONFIG := ../../bootstrap.backend.hcl
TF_DIRS := bootstrap modules/iam-oidc modules/budgets modules/kms modules/vpc modules/security-baseline modules/audit-archive modules/audit-archive/examples/mcp-gateway modules/account-alerts live/foundation live/dev

.PHONY: fmt validate test lint docs plan-foundation apply-foundation plan-dev apply-dev destroy-dev

fmt:
	$(TF) fmt -recursive

validate:
	$(TF) fmt -check -recursive
	@for dir in $(TF_DIRS); do \
		echo "==> Validating $$dir"; \
		$(TF) -chdir="$$dir" init -backend=false -input=false -no-color >/dev/null; \
		$(TF) -chdir="$$dir" validate -no-color; \
	done

# Offline: the tests use fake credentials and never call AWS.
test:
	@for dir in bootstrap modules/iam-oidc modules/audit-archive modules/account-alerts live/foundation; do \
		echo "==> Testing $$dir"; \
		$(TF) -chdir="$$dir" init -backend=false -input=false -no-color >/dev/null; \
		$(TF) -chdir="$$dir" test -no-color; \
	done
	python3 -m unittest discover tools/github-roles/tests
	python3 modules/account-alerts/tests/events/test.py
	python3 tools/readme-examples/check.py

# The tables of inputs and outputs in the README of each module.
docs:
	@for dir in modules/*/; do terraform-docs -c .terraform-docs.yml "$$dir"; done

lint:
	tflint --init
	tflint --recursive

plan-foundation:
	$(TF) -chdir=live/foundation init -input=false -reconfigure -backend-config="$(BACKEND_CONFIG)"
	$(TF) -chdir=live/foundation plan -input=false -out=foundation.tfplan

apply-foundation:
	$(TF) -chdir=live/foundation apply -input=false foundation.tfplan

plan-dev:
	$(TF) -chdir=live/dev init -input=false -reconfigure -backend-config="$(BACKEND_CONFIG)"
	$(TF) -chdir=live/dev plan -input=false -out=dev.tfplan

apply-dev:
	$(TF) -chdir=live/dev apply -input=false dev.tfplan

destroy-dev:
	bash scripts/teardown-dev.sh
