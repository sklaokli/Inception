.DEFAULT_GOAL	:=	all

NAME			:=	inception
SERVICES		:=	nginx mariadb wordpress adminer goaccess static redis
VOLUMES			:=	mariadb wordpress
SH_TARGETS		:=	$(addprefix sh-, $(SERVICES))
LOG_TARGETS		:=	$(addprefix logs-, $(SERVICES))
ENV				:=	./srcs/.env
COMPOSE			:=	docker compose -p $(NAME) --env-file $(ENV) -f ./srcs/docker-compose.yml

SECRET_DIR		:=	./secrets
SECRET_FILES	:=	db_root_password.txt \
					db_password.txt \
					wp_admin_password.txt \
					wp_user_password.txt \
					wp_redis_password.txt
SECRETS			:=	$(addprefix $(SECRET_DIR)/, $(SECRET_FILES))

-include $(ENV)

DOMAIN_NAME		?=	$(USER).42.fr
DATA_PATH		:=	/home/$(USER)/data
DATA_DIR		:=	$(addprefix $(DATA_PATH)/, $(VOLUMES))

export DATA_PATH

.PHONY: all setup build help						# Setup & build
.PHONY: up info sandbox down stop start				# Runtime contro
.PHONY: status logs cache-flush clean fclean re					# Inspection & rese
.PHONY: $(SH_TARGETS) $(LOG_TARGETS)				# Per-service target

all: build up

help: ## Show available commands
	@awk 'BEGIN {FS = ":.*##"; printf "Usage: make [target]\n\nTargets:\n"} \
		/^[a-zA-Z_-]+:.*?##/ { printf "  \033[36m%-14s\033[0m %s\n", $$1, $$2 }' \
		$(MAKEFILE_LIST)
	@printf "  \033[36m%-14s\033[0m  %s\n" "sh-<service>" "Open bash inside a container ($(SERVICES))"
	@printf "  \033[36m%-14s\033[0m  %s\n" "logs-<service>" "Show recent logs for a service ($(SERVICES))"

$(ENV):
	@echo "Error: $(ENV) not found." >&2
	@echo "Run 'cp srcs/.env.example srcs/.env' and configure your settings first." >&2
	@exit 1;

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

setup: $(ENV) $(SECRETS) ## Generate secrets, check .env, and create data dirs
	@mkdir -p $(DATA_DIR)

build: setup ## Build Docker images
	@$(COMPOSE) build

up: setup ## Start containers in background (builds missing images)
	@$(COMPOSE) up -d
	@echo ""
	@$(MAKE) --no-print-directory info

info: $(ENV) ## Show site URLs and credentials
	@echo "Sites:"
	@echo "  Website : https://$(DOMAIN_NAME)"
	@echo "  WP Admin: https://$(DOMAIN_NAME)/wp-admin"
	@echo "  Adminer : https://$(DOMAIN_NAME)/adminer"
	@echo "  GoAccess: https://$(DOMAIN_NAME)/goaccess"
	@echo "  Static  : https://$(DOMAIN_NAME)/popcat"
	@echo ""
	@echo "Credentials:"
	@printf "  WP User  (%s): %s\n" "$(WP_USER)" "$$(cat $(SECRET_DIR)/wp_user_password.txt 2>/dev/null || echo missing)"
	@printf "  WP Admin (%s): %s\n" "$(WP_ADMIN_USER)" "$$(cat $(SECRET_DIR)/wp_admin_password.txt 2>/dev/null || echo missing)"
	@printf "  WP Redis (%s): %s\n" "$${WP_REDIS_USER:-default}" "$$(cat $(SECRET_DIR)/wp_redis_password.txt 2>/dev/null || echo missing)"
	@printf "  DB User  (%s): %s\n" "$(MYSQL_USER)" "$$(cat $(SECRET_DIR)/db_password.txt 2>/dev/null || echo missing)"
	@printf "  DB Root  (root): %s\n" "$$(cat $(SECRET_DIR)/db_root_password.txt 2>/dev/null || echo missing)"

down: ## Stop and remove containers and network
	@$(COMPOSE) down

stop: ## Pause running containers
	@$(COMPOSE) stop

start: ## Resume stopped containers
	@$(COMPOSE) start

clean: ## Remove containers and project Docker images
	@$(COMPOSE) down --rmi local --remove-orphans

fclean: ## Full reset: wipe containers, images, volumes, data, and secrets
	@$(COMPOSE) down --volumes --rmi local --remove-orphans
	@if [ -d "$(DATA_PATH)" ]; then \
		docker run --rm -v "$(DATA_PATH):/data" debian:bookworm-slim rm -rf $(addprefix /data/, $(VOLUMES)); \
		rmdir "$(DATA_PATH)" 2>/dev/null || true; \
	fi
	@rm -f $(SECRETS)

sandbox: ## Create a disposable debian container
	@docker run -it --rm debian:bookworm-slim bash

status: ## Show container status
	@$(COMPOSE) ps

logs: ## Show recent container logs
	@$(COMPOSE) logs --tail=50

$(SH_TARGETS): sh-%:
	@$(COMPOSE) exec $* bash || true

$(LOG_TARGETS): logs-%:
	@$(COMPOSE) logs --tail=50 $*

cache-flush: ## Flush WordPress Redis object cache
	@$(COMPOSE) exec wordpress wp cache flush --path=/var/www/html --allow-root

re: fclean all ## Full reset and rebuild from scratch
