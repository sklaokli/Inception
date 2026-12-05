.PHONY: all setup build help			# Setup & build
.PHONY: up down stop start status logs	# Runtime control
.PHONY: clean fclean re					# Teardown & reset

.DEFAULT_GOAL	:=	all

NAME			:=	inception
SERVICES		:=	nginx mariadb wordpress
VOLUMES			:=	$(filter-out nginx, $(SERVICES))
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
export DATA_PATH
DATA_DIR		:=	$(addprefix $(DATA_PATH)/, $(VOLUMES))

all: up

help: ## Show available commands
	@awk 'BEGIN {FS = ":.*##"; printf "Usage: make [target]\n\nTargets:\n"} \
		/^[a-zA-Z_-]+:.*?##/ { printf "  \033[36m%-10s\033[0m %s\n", $$1, $$2 }' \
		$(MAKEFILE_LIST)

$(SECRETS_DIR):
	@mkdir -p $(SECRETS_DIR) && chmod 700 $(SECRETS_DIR)

$(SECRETS_DIR)/%.txt: | $(SECRETS_DIR)
	@openssl rand -base64 48 | tr -dc 'A-Za-z0-9' | head -c 32 > $@
	@chmod 600 $@
	@echo "Generated secret: $@"

setup: $(SECRETS) ## Generate secrets, check .env, and create data dirs
	@if [ ! -f "$(ENV)" ]; then \
		echo "Error: $(ENV) not found." >&2; \
		echo "Run 'cp srcs/.env.example srcs/.env' and configure your settings first." >&2; \
		exit 1; \
	fi
	@mkdir -p $(DATA_DIR)

build: setup ## Build Docker images
	@$(COMPOSE) build

up: build ## Build and start containers in background
	@$(COMPOSE) up -d

down: ## Stop and remove containers and network
	@$(COMPOSE) down

stop: ## Pause running containers
	@$(COMPOSE) stop

start: ## Resume stopped containers
	@$(COMPOSE) start

clean: down ## Remove containers and project Docker images
	@$(COMPOSE) down --rmi local --remove-orphans

fclean: ## Full reset: wipe containers, images, volumes, data, and secrets
	@$(COMPOSE) down --rmi all --volumes --remove-orphans
	@sudo rm -rf $(DATA_DIR)
	@rm -f $(SECRETS)

status: ## Show container status
	@$(COMPOSE) ps

logs: ## Stream container logs in real time
	@$(COMPOSE) logs -f

re: fclean all ## Full reset and rebuild from scratch
