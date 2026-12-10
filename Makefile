.DEFAULT_GOAL := all

# Project
NAME            := inception
SERVICES        := nginx mariadb wordpress adminer goaccess static redis ftp
VOLUMES         := mariadb wordpress

# Docker Compose
ENV             := ./srcs/.env
COMPOSE         := docker compose -p $(NAME) --env-file $(ENV) -f ./srcs/docker-compose.yml

# Per-service targets
SH_TARGETS      := $(addprefix sh-, $(SERVICES))
LOG_TARGETS     := $(addprefix logs-, $(SERVICES))

# Secrets
SECRET_DIR      := ./secrets
SECRET_FILES    := db_root_password.txt \
                   db_password.txt \
                   wp_admin_password.txt \
                   wp_user_password.txt \
                   wp_redis_password.txt \
		   ftp_password.txt
SECRETS         := $(addprefix $(SECRET_DIR)/, $(SECRET_FILES))

# Environment
-include $(ENV)

DOMAIN_NAME     ?= $(USER).42.fr
DATA_PATH       := /home/$(USER)/data
DATA_DIR        := $(addprefix $(DATA_PATH)/, $(VOLUMES))

export DATA_PATH

# Phony targets
.PHONY: all setup build help
.PHONY: up down stop start sandbox
.PHONY: services credentials ps logs cache-flush
.PHONY: clean fclean re
.PHONY: $(SH_TARGETS) $(LOG_TARGETS)

# Setup and build

all: build
	@$(MAKE) --no-print-directory up

help: ## Show available commands
	@awk 'BEGIN {FS = ":.*##"; printf "Usage: make [target]\n\nTargets:\n"} \
		/^[a-zA-Z_-]+:.*##/ { printf "  \033[36m%-14s\033[0m %s\n", $$1, $$2 }' \
		$(MAKEFILE_LIST)
	@printf "  \033[36m%-14s\033[0m  %s\n" "sh-<service>" "Open bash inside a container ($(SERVICES))"
	@printf "  \033[36m%-14s\033[0m  %s\n" "logs-<service>" "Show recent logs for a service ($(SERVICES))"

$(ENV):
	@echo "Error: $(ENV) not found." >&2
	@echo "Run 'cp srcs/.env.example srcs/.env' and configure your settings first." >&2
	@exit 1

$(SECRET_DIR):
	@mkdir -p $(SECRET_DIR) && chmod 700 $(SECRET_DIR)

$(SECRET_DIR)/%.txt: | $(ENV) $(SECRET_DIR)
	@if [ -d "$(DATA_PATH)/mariadb" ] || [ -d "$(DATA_PATH)/wordpress" ]; then \
		echo "Error: $(DATA_PATH) already exists, but $@ is missing." >&2; \
		echo "Restore $@ or run 'make fclean' first so secrets and data stay in sync." >&2; \
		exit 1; \
	fi
	@openssl rand -base64 64 | tr -dc 'A-Za-z0-9' | head -c 32 > $@
	@chmod 600 $@
	@echo "Generated secret: $@"

setup: $(ENV) $(SECRETS) ## Generate secrets, check .env, and create data directories
	@mkdir -p $(DATA_DIR)

build: setup ## Build Docker images
	@$(COMPOSE) build

# Runtime control

up: setup ## Start containers in the background
	@$(COMPOSE) up -d
	@echo ""
	@$(MAKE) --no-print-directory services

down: ## Stop and remove containers and network
	@$(COMPOSE) down

stop: ## Stop running containers
	@$(COMPOSE) stop

start: ## Start stopped containers
	@$(COMPOSE) start

sandbox: ## Create a disposable Debian container
	@docker run -it --rm debian:bookworm-slim bash

# Information and inspection

services: $(ENV) ## Show service addresses
	@echo "Services:"
	@echo "  Wordpress : https://$(DOMAIN_NAME)"
	@echo "  Adminer   : https://adminer.$(DOMAIN_NAME)"
	@echo "  GoAccess  : https://goaccess.$(DOMAIN_NAME)"
	@echo "  Static    : https://popcat.$(DOMAIN_NAME)"
	@echo "  FTP       : ftp://127.0.0.1:21"

credentials: $(ENV) ## Show service credentials
	@echo "Credentials:"
	@printf "  WP User  (%s): %s\n" "$(WP_USER)" "$$(cat $(SECRET_DIR)/wp_user_password.txt 2>/dev/null || echo missing)"
	@printf "  WP Admin (%s): %s\n" "$(WP_ADMIN_USER)" "$$(cat $(SECRET_DIR)/wp_admin_password.txt 2>/dev/null || echo missing)"
	@printf "  Redis    (default): %s\n" "$$(cat $(SECRET_DIR)/wp_redis_password.txt 2>/dev/null || echo missing)"
	@printf "  DB User  (%s): %s\n" "$(MYSQL_USER)" "$$(cat $(SECRET_DIR)/db_password.txt 2>/dev/null || echo missing)"
	@printf "  DB Root  (root): %s\n" "$$(cat $(SECRET_DIR)/db_root_password.txt 2>/dev/null || echo missing)"
	@printf "  FTP      (%s): %s\n" "$(FTP_USER)" "$$(cat $(SECRET_DIR)/ftp_password.txt 2>/dev/null || echo missing)"

ps: ## Show container processes
	@$(COMPOSE) ps

logs: ## Show recent container logs
	@$(COMPOSE) logs --tail=50

# Per-service commands

$(SH_TARGETS): sh-%:
	@$(COMPOSE) exec $* bash || true

$(LOG_TARGETS): logs-%:
	@$(COMPOSE) logs --tail=50 $*

cache-flush: ## Flush WordPress Redis object cache
	@$(COMPOSE) exec wordpress wp cache flush --path=/var/www/html --allow-root

# Cleanup and rebuild

clean: ## Remove containers and project Docker images
	@$(COMPOSE) down --rmi local --remove-orphans

fclean: ## Full reset: wipe containers, images, volumes, data, and secrets
	@$(COMPOSE) down --volumes --rmi local --remove-orphans
	@if [ -d "$(DATA_PATH)" ]; then \
		docker run --rm -v "$(DATA_PATH):/data" debian:bookworm-slim rm -rf $(addprefix /data/, $(VOLUMES)); \
		rmdir "$(DATA_PATH)" 2>/dev/null || true; \
	fi
	@rm -f $(SECRETS)

re: fclean ## Full reset and rebuild from scratch
	@$(MAKE) --no-print-directory all

