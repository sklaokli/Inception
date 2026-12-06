.PHONY: all setup build help							# Setup & build
.PHONY: up info sites creds open down stop start			# Runtime control
.PHONY: status logs check clean fclean re				# Inspection & reset
.PHONY: $(SH_TARGETS) $(LOG_TARGETS)					# Per-service targets

.DEFAULT_GOAL	:=	all

NAME			:=	inception
SERVICES		:=	nginx mariadb wordpress
VOLUMES			:=	$(filter-out nginx, $(SERVICES))
SH_TARGETS		:=	$(addprefix sh-, $(SERVICES))
LOG_TARGETS		:=	$(addprefix logs-, $(SERVICES))
ENV				:=	./srcs/.env
COMPOSE			:=	docker compose -p $(NAME) --env-file $(ENV) -f ./srcs/docker-compose.yml

SECRETS_DIR		:=	./secrets
SECRET_FILES	:=	db_root_password.txt \
					db_password.txt \
					wp_admin_password.txt \
					wp_user_password.txt
SECRETS			:=	$(addprefix $(SECRETS_DIR)/, $(SECRET_FILES))

-include $(ENV)

DATA_PATH		?=	/home/$(USER)/data
DOMAIN_NAME		?=	$(USER).42.fr
DATA_DIR		:=	$(addprefix $(DATA_PATH)/, $(VOLUMES))

all: up

help: ## Show available commands
	@awk 'BEGIN {FS = ":.*##"; printf "Usage: make [target]\n\nTargets:\n"} \
		/^[a-zA-Z_-]+:.*?##/ { printf "  \033[36m%-14s\033[0m %s\n", $$1, $$2 }' \
		$(MAKEFILE_LIST)
	@printf "  \033[36m%-14s\033[0m  %s\n" "sh-<service>" "Open bash inside a container ($(SERVICES))"
	@printf "  \033[36m%-14s\033[0m  %s\n" "logs-<service>" "Stream logs for a service ($(SERVICES))"

$(ENV):
	@echo "Error: $(ENV) not found." >&2
	@echo "Run 'cp srcs/.env.example srcs/.env' and configure your settings first." >&2
	@exit 1

$(SECRETS_DIR):
	@mkdir -p $(SECRETS_DIR) && chmod 700 $(SECRETS_DIR)

$(SECRETS_DIR)/%.txt: | $(ENV) $(SECRETS_DIR)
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

up: build ## Build and start containers in background
	@$(COMPOSE) up -d
	@echo "Waiting for WordPress to be ready..."
	@for _ in $$(seq 1 30); do \
		if $(COMPOSE) exec -T wordpress bash -c 'wp core is-installed --path=/var/www/html --allow-root && exec 3<>/dev/tcp/127.0.0.1/9000' >/dev/null 2>&1; then \
			break; \
		fi; \
		sleep 1; \
	done
	@$(MAKE) --no-print-directory sites creds open

info: sites creds ## Show site URLs and credentials

sites: $(ENV) ## Show site URLs
	@echo ""
	@echo "Sites:"
	@echo "  Website : https://$(DOMAIN_NAME)"
	@echo "  WP Admin: https://$(DOMAIN_NAME)/wp-admin"

creds: $(ENV) ## Show passwords stored in secrets/
	@echo ""
	@echo "Credentials:"
	@printf "  WP Admin (%s): %s\n" "$(WP_ADMIN_USER)" "$$(cat $(SECRETS_DIR)/wp_admin_password.txt 2>/dev/null || echo missing)"
	@printf "  WP User  (%s): %s\n" "$(WP_USER)" "$$(cat $(SECRETS_DIR)/wp_user_password.txt 2>/dev/null || echo missing)"
	@printf "  DB User  (%s): %s\n" "$(MYSQL_USER)" "$$(cat $(SECRETS_DIR)/db_password.txt 2>/dev/null || echo missing)"
	@printf "  DB Root  (root): %s\n" "$$(cat $(SECRETS_DIR)/db_root_password.txt 2>/dev/null || echo missing)"

open: $(ENV) ## Open website in default browser
	@if [ -n "$$DISPLAY$$WAYLAND_DISPLAY" ] && command -v xdg-open >/dev/null 2>&1; then \
		xdg-open "https://$(DOMAIN_NAME)" >/dev/null 2>&1 & \
	fi

down: ## Stop and remove containers and network
	@$(COMPOSE) down

stop: ## Pause running containers
	@$(COMPOSE) stop

start: ## Resume stopped containers
	@$(COMPOSE) start

clean: ## Remove containers and project Docker images
	@$(COMPOSE) down --rmi local --remove-orphans

fclean: ## Full reset: wipe containers, images, volumes, data, and secrets
	@$(COMPOSE) down --volumes --remove-orphans
	@if [ -d "$(DATA_PATH)" ]; then \
		docker run --rm -v "$(DATA_PATH):/data" debian:bookworm-slim rm -rf $(addprefix /data/, $(VOLUMES)); \
		rmdir "$(DATA_PATH)" 2>/dev/null || true; \
	fi
	@$(COMPOSE) down --rmi all --volumes --remove-orphans
	@rm -f $(SECRETS)

status: ## Show container status
	@$(COMPOSE) ps

logs: ## Stream container logs in real time
	@$(COMPOSE) logs -f || true

check: status ## Show container status and recent logs
	@$(COMPOSE) logs --tail=30

$(SH_TARGETS): sh-%:
	@$(COMPOSE) exec $* bash || true

$(LOG_TARGETS): logs-%:
	@$(COMPOSE) logs -f $* || true

re: fclean all ## Full reset and rebuild from scratch
