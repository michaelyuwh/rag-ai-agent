# =============================================================================
# Offline Multimodal RAG Agent — Makefile
# =============================================================================
# Convenience targets for common operations.
# Usage: make <target>
# =============================================================================

.PHONY: setup up down restart logs ps pull-models backup restore test clean help

# Default target
help: ## Show this help
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | sort | \
		awk 'BEGIN {FS = ":.*?## "}; {printf "\033[36m%-15s\033[0m %s\n", $$1, $$2}'

setup: ## Run auto-detection setup (generates .env and override)
	python3 setup.py

setup-auto: ## Run setup non-interactively (accept all defaults)
	python3 setup.py --auto

up: ## Start all containers
	docker compose up -d

down: ## Stop all containers
	docker compose down

restart: ## Restart all containers
	docker compose restart

logs: ## Follow logs from all containers
	docker compose logs -f

logs-ollama: ## Follow Ollama logs
	docker compose logs -f ollama

logs-webui: ## Follow Open WebUI logs
	docker compose logs -f open-webui

ps: ## Show container status and health
	docker compose ps

pull-models: ## Pull AI models into Ollama
	@bash scripts/pull-models.sh

backup: ## Backup Docker volumes
	@bash scripts/backup.sh

restore: ## Restore Docker volumes from backup
	@bash scripts/restore.sh

test: ## Run health checks and smoke tests
	@bash scripts/healthcheck.sh

update: ## Pull latest images and restart
	docker compose pull
	docker compose up -d

clean: ## Stop containers and remove volumes (DESTRUCTIVE)
	@echo "WARNING: This will delete all data (models, knowledge bases, chat history)!"
	@read -p "Are you sure? [y/N] " confirm && [ "$$confirm" = "y" ] || exit 1
	docker compose down -v
