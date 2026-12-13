# Common tasks. Cloud-side targets (deploy/backup/restore/health) run on the
# k3s node (SSM session or the self-hosted runner), where kubectl and the
# instance role are available.
SHELL := /bin/bash
PREFIX ?= dv-s23067305-2124
TF_DIR ?= infra/envs/prod
TAG ?= $(shell git rev-parse --short=7 HEAD)
VENV ?= .venv

.PHONY: help venv test lint fmt build up down logs shellcheck tf-init tf-plan tf-apply \
        deploy rollback backup restore health password-check

help: ## list targets
	@grep -E '^[a-z-]+:.*##' $(MAKEFILE_LIST) | awk -F':.*## ' '{printf "  %-16s %s\n", $$1, $$2}'

venv: ## create .venv with dev dependencies
	python3.12 -m venv $(VENV) && $(VENV)/bin/pip install -r requirements-dev.txt

test: ## run pytest
	$(VENV)/bin/pytest -q

lint: ## ruff lint + format check + shellcheck
	$(VENV)/bin/ruff check . && $(VENV)/bin/ruff format --check .
	@$(MAKE) --no-print-directory shellcheck

shellcheck: ## bash -n + shellcheck on every *.sh
	@for f in $$(git ls-files '*.sh'); do bash -n "$$f" || exit 1; done
	shellcheck -x -P SCRIPTDIR:ops $$(git ls-files '*.sh')

fmt: ## auto-format
	$(VENV)/bin/ruff format . && $(VENV)/bin/ruff check --fix .
	terraform fmt -recursive infra

build: ## build the image tagged with the git SHA (never latest)
	docker build -t campus-app:$(TAG) .

up: ## local stack: app + MySQL 8.4
	docker compose --profile mysql up --build -d

down:
	docker compose --profile mysql down

logs:
	docker compose logs -f app

password-check: ## run the password policy gate against a local app
	scripts/check_password_policy.sh http://localhost:8000

tf-init: ## terraform init with the S3 backend (backend.hcl from bootstrap-state.sh)
	terraform -chdir=$(TF_DIR) init -backend-config=backend.hcl

tf-plan: ## terraform plan
	terraform -chdir=$(TF_DIR) plan -out=tfplan

tf-apply: ## apply the reviewed plan
	terraform -chdir=$(TF_DIR) apply tfplan

deploy: ## deploy TAG=<sha7|vX.Y.Z> to k3s
	ops/deploy.sh $(TAG)

rollback: ## roll back (TAG= empty -> previous revision)
	ops/rollback.sh $(ROLLBACK_TAG)

backup: ## trigger the backup CronJob now and wait for it
	kubectl -n $(PREFIX) create job --from=cronjob/mysql-backup backup-manual-$$(date +%s) -o name \
	  | xargs -I{} kubectl -n $(PREFIX) wait --for=condition=complete {} --timeout=300s

restore: ## restore latest backup into campus_restore_test
	ops/restore.sh -l -d campus_restore_test

health: ## platform health check
	ops/healthcheck.sh
