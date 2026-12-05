.PHONY: all setup build up down stop start clean fclean re status ssh-remote debian-sandbox

.DEFAULT_GOAL	:=	all

NAME			:=	inception
SERVICES		:=	nginx mariadb wordpress
VOLUMES			:=	$(filter-out nginx, $(SERVICES))
BONUS_SERVICES	:=
COMPOSE			:=	docker compose -f ./srcs/docker-compose.yml

SERVICES_DIR	:=	$(addprefix ./srcs/requirements/, $(SERVICES))
DATA_DIR		:=	$(addprefix /home/$(USER)/data/, $(VOLUMES))

all: setup build up

srcs/.env:
	@printf '%s\n' \
		"LOGIN=$(USER)" \
		"DATA_PATH=/home/$(USER)/data" \
		"DOMAIN_NAME=$(USER).42.fr" \
		"MYSQL_DATABASE=wordpress" \
		"MYSQL_USER=wp_user" \
		"WP_TITLE=Inception" \
		"WP_ADMIN_USER=$(USER)_boss" \
		"WP_ADMIN_EMAIL=$(USER)@student.42.fr" \
		"WP_USER=student" \
		"WP_USER_EMAIL=student@student.42.fr" > $@

setup: srcs/.env
	@mkdir -p $(DATA_DIR)

build: srcs/.env
	@$(COMPOSE) build

up: setup
	@$(COMPOSE) up -d

down:
	@$(COMPOSE) down

stop:
	@$(COMPOSE) stop

start:
	@$(COMPOSE) start

clean: down
	@docker system prune -a --force

fclean:
	@$(COMPOSE) down -v --remove-orphans
	@docker system prune -a --force --volumes
	@sudo rm -rf $(DATA_DIR)

status:
	@$(COMPOSE) ps

re: fclean all

debian-sandbox:
	@docker run --rm -it debian:bookworm bash

ssh-remote:
	@ssh -p 2222 sklaokli@localhost
