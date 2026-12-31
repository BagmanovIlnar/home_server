# Home Server — управление (Docker Compose + домен AD)
#
# Первый запуск:   make env && make up   (не забудь пароли в .env)
# Пользователи:    make user-add U=ivan P='Str0ng_Pass!'
# Справка:         make help
#
# Примечание: в паролях избегай символа $ (make подставляет переменные)

DOMAIN := $(shell grep -E '^AD_DOMAIN=' .env 2>/dev/null | tail -1 | cut -d= -f2- | tr -d '"[:space:]')
ifeq ($(strip $(DOMAIN)),)
  DOMAIN := HOME
endif

DC   := service_samba_addc
NAS  := service_samba_folder
PLEX := service_plex
TG   := service_tg_ws_proxy
REG  := service_registry
VW   := service_vaultwarden
ACE  := service_acestream
ACEALL := $(ACE) service_acestream_proxy
MT   := service_metube
HLS  := service_hls_dl
TS   := service_torrent_service
LDAPM := service_ldap_manager
SXNG := service_searxng
PT   := service_portainer
WT   := service_watchtower
BRAVE := service_brave
# qBittorrent выводится из строя: make remove-qbittorrent (после импорта в Torrent Service). Пока его блок есть
# в compose — сервис участвует в списках ниже, после — выпадает из них сам
QBT := $(shell grep -qE '^  service_qbittorrent:' docker-compose.yml && echo service_qbittorrent)
QBT_DIRS := $(if $(QBT),folders/qbittorrent/config folders/qbittorrent/downloads )
MEDIA := service_dns $(QBT) service_radarr service_sonarr service_lidarr service_bazarr service_jellyfin
# хвосты после remove-*: dangling-образы старых сборок + build cache
# (базовые образы типа ubuntu остаются тегированными — их берёт только ручной docker image prune -a)
PRUNE := docker image prune -f && docker builder prune -f
# хвост после каждой пересборки/обновления (build-*/pull-*): образ, потерявший тег, удаляется сразу;
# кэш сборки не трогает
NOJUNK := && docker image prune -f

.DEFAULT_GOAL := help
.PHONY: help env \
  up up-dc up-nas up-plex up-media up-tg up-registry up-vaultwarden up-acestream up-metube up-hlsdl up-torrent up-ldapmanager up-searxng up-portainer up-watchtower up-brave \
  down down-dc down-nas down-plex down-media down-tg down-registry down-vaultwarden down-acestream down-metube down-hlsdl down-torrent down-ldapmanager down-searxng down-portainer down-watchtower down-brave \
  build build-dc build-nas build-plex build-media build-tg build-registry build-vaultwarden build-acestream build-metube build-hlsdl build-torrent build-ldapmanager build-searxng build-portainer build-watchtower \
  remove remove-dc remove-nas remove-plex remove-media remove-qbittorrent remove-tg remove-registry remove-vaultwarden remove-acestream remove-metube remove-hlsdl remove-torrent remove-ldapmanager remove-searxng remove-portainer remove-watchtower remove-brave \
  prune \
  logs ps users user-add user-del user-pass folders-link folders-unlink

help: ## показать эту справку
	@grep -E '^[a-zA-Z_-]+:.*?## ' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-16s\033[0m %s\n", $$1, $$2}'

env: ## создать .env из шаблона (если ещё нет)
	@test -f .env && echo ".env уже существует" || (cp .env.example .env && echo "Создан .env — пропиши пароли и запусти make up")

# ---------- ЗАПУСК ----------

up: ## запустить весь стек (сборка + старт)
	@test -f .env || { echo "ОШИБКА: нет .env — сначала: make env  (затем пропиши пароли в .env)"; exit 1; }
	docker compose up -d --build $(NOJUNK)
up-dc: ## запустить только домен-контроллер
	docker compose up -d $(DC)
up-nas: ## запустить только файловый сервер (потребует DC)
	docker compose up -d $(NAS)
up-portainer: ## запустить Portainer (web-UI для Docker)
	docker compose up -d $(PT)
up-brave: ## запустить Brave (браузер на сервере — https://<IP>:3001)
	docker compose up -d $(BRAVE)
up-watchtower: ## запустить Watchtower (автообновление образов media-стека и Plex в 05:00)
	docker compose up -d $(WT)
up-metube: ## запустить MeTube (загрузка видео с YouTube и др.)
	docker compose up -d $(MT)
up-hlsdl: ## запустить HLS-DL — загрузчик видео с входом через домен (первый запуск — сборка ~5 мин)
	docker compose up -d $(HLS)
up-torrent: ## запустить Torrent Service — торрент-клиент с входом через домен (первый запуск — сборка ~8 мин)
	docker compose up -d $(TS)
up-ldapmanager: ## запустить LDAP Manager — web-менеджер каталога AD (первый запуск — сборка ~5 мин)
	docker compose up -d $(LDAPM)
up-searxng: ## запустить SearXNG (приватный поиск)
	docker compose up -d $(SXNG)
up-acestream: ## запустить Ace Stream: движок + Proxy с веб-интерфейсом (первый запуск — сборка ~5 мин)
	docker compose up -d $(ACEALL)
up-vaultwarden: ## запустить Vaultwarden (пароли)
	docker compose up -d $(VW)
up-registry: ## запустить Docker Registry (хранилище образов)
	docker compose up -d $(REG)
up-tg: ## запустить Telegram-прокси (сборка из github при первом запуске)
	docker compose up -d $(TG)
up-media: ## запустить media-стек (Radarr/Sonarr/Lidarr + Bazarr + Jellyfin + DNS; qBittorrent — пока не выведен)
	docker compose up -d $(MEDIA)
up-plex: ## запустить только Plex
	docker compose up -d $(PLEX)

# ---------- ОСТАНОВКА (данные и контейнеры остаются) ----------

down: ## остановить весь стек
	docker compose stop
down-dc: ## остановить домен-контроллер
	docker compose stop $(DC)
down-nas: ## остановить файловый сервер
	docker compose stop $(NAS)
down-portainer: ## остановить Portainer
	docker compose stop $(PT)
down-brave: ## остановить Brave (профиль и вкладки остаются)
	docker compose stop $(BRAVE)
down-watchtower: ## остановить Watchtower (автообновление образов)
	docker compose stop $(WT)
down-metube: ## остановить MeTube
	docker compose stop $(MT)
down-hlsdl: ## остановить HLS-DL
	docker compose stop $(HLS)
down-torrent: ## остановить Torrent Service
	docker compose stop $(TS)
down-ldapmanager: ## остановить LDAP Manager
	docker compose stop $(LDAPM)
down-searxng: ## остановить SearXNG
	docker compose stop $(SXNG)
down-acestream: ## остановить Ace Stream (движок + Proxy)
	docker compose stop $(ACEALL)
down-vaultwarden: ## остановить Vaultwarden
	docker compose stop $(VW)
down-registry: ## остановить Docker Registry
	docker compose stop $(REG)
down-tg: ## остановить Telegram-прокси
	docker compose stop $(TG)
down-media: ## остановить media-стек
	docker compose stop $(MEDIA)
down-plex: ## остановить Plex
	docker compose stop $(PLEX)

# ---------- СБОРКА ----------

build: ## собрать кастомные образы (dc, nas, tg) и обновить готовые (pull)
	docker compose build
	docker compose pull $(MEDIA) $(PLEX) $(VW) $(REG) $(MT) $(SXNG) $(PT) $(WT) $(BRAVE) $(NOJUNK)
build-dc: ## собрать образ домен-контроллера
	docker compose build $(DC) $(NOJUNK)
build-nas: ## собрать образ файлового сервера
	docker compose build $(NAS) $(NOJUNK)
build-plex: ## скачать/обновить готовый образ Plex (pull)
	docker compose pull $(PLEX) $(NOJUNK)
build-portainer: ## скачать/обновить образ Portainer
	docker compose pull $(PT) $(NOJUNK)
build-watchtower: ## скачать/обновить образ Watchtower
	docker compose pull $(WT) $(NOJUNK)
build-metube: ## скачать/обновить образ MeTube
	docker compose pull $(MT) $(NOJUNK)
build-hlsdl: ## пересобрать образ HLS-DL из github
	docker compose build $(HLS) $(NOJUNK)
build-torrent: ## пересобрать образ Torrent Service из github (старый образ удаляется)
	docker compose build $(TS) $(NOJUNK)
build-ldapmanager: ## пересобрать образ LDAP Manager из github
	docker compose build $(LDAPM) $(NOJUNK)
build-searxng: ## скачать/обновить образ SearXNG
	docker compose pull $(SXNG) $(NOJUNK)
build-acestream: ## пересобрать образы Ace Stream (движок: версия — ACESTREAM_URL; proxy: обновление из github)
	docker compose build $(ACEALL) $(NOJUNK)
build-vaultwarden: ## скачать/обновить образ Vaultwarden
	docker compose pull $(VW) $(NOJUNK)
build-registry: ## скачать/обновить образ registry
	docker compose pull $(REG) $(NOJUNK)
build-tg: ## пересобрать образ Telegram-прокси из github
	docker compose build $(TG) $(NOJUNK)
build-media: ## скачать/обновить готовые образы media-стека (pull)
	docker compose pull $(MEDIA) $(NOJUNK)

# ---------- ДАННЫЕ НА БОЛЬШОМ ДИСКЕ ----------
# folders/ целиком копируется на большой диск и заменяется символической ссылкой: compose монтирует пути
# через ссылку, после перезагрузки ничего делать не нужно. Git ссылку не видит (folders в .gitignore),
# а отслеживаемые заглушки folders/**/.gitignore git за symlink не ходит смотреть (показал бы "удалены") —
# им выставляется skip-worktree, локально, без коммита.
BIG ?=
folders-link: ## перенести folders/ на большой диск и заменить ссылкой: make folders-link BIG=/путь/на/большом/диске (стек на время останавливается)
	@test -n "$(BIG)" || { echo "Укажи путь на большом диске: make folders-link BIG=/mnt/big/home_server/folders"; exit 1; }; \
	if [ -L folders ]; then echo "folders/ уже ссылка → $$(readlink folders)"; exit 0; fi; \
	test -d folders || { echo "folders/ не найдена"; exit 1; }; \
	mkdir -p $(BIG); \
	test "$$(df -P $(BIG) | awk 'NR==2{print $$1}')" != "$$(df -P . | awk 'NR==2{print $$1}')" || { echo "$(BIG) на том же диске, что и репозиторий — диск смонтирован?"; exit 1; }; \
	printf "Скопировать folders/ в $(BIG)/ и заменить папку ссылкой? [y/N] "; read a; [ "$$a" = y ] || { echo "ОТМЕНЕНО"; exit 1; }; \
	Running="$$(docker compose ps --services)"; docker compose stop && sudo cp -a folders/. $(BIG)/ && sudo rm -rf folders && ln -s $(BIG) folders \
	  && git ls-files -z folders | xargs -0 -r git update-index --skip-worktree \
	  && echo "$$Running" | xargs -r docker compose start && echo "Готово: folders/ → $(BIG)"

folders-unlink: ## отмена folders-link: вернуть folders/ с большого диска в каталог репозитория (копия на диске остаётся)
	@if [ ! -L folders ]; then echo "folders/ — не ссылка, отменять нечего"; exit 0; fi; \
	T="$$(readlink folders)"; test -d "$$T" || { echo "Цель ссылки $$T не найдена"; exit 1; }; \
	printf "Скопировать $$T/ обратно в folders/ и убрать ссылку? [y/N] "; read a; [ "$$a" = y ] || { echo "ОТМЕНЕНО"; exit 1; }; \
	Running="$$(docker compose ps --services)"; docker compose stop && rm folders && mkdir folders && sudo cp -a "$$T/." folders/ \
	  && git ls-files -z folders | xargs -0 -r git update-index --no-skip-worktree \
	  && echo "$$Running" | xargs -r docker compose start && echo "Готово: folders/ — каталог. Копия осталась в $$T — удали вручную после проверки"

# ---------- ПОЛНОЕ УДАЛЕНИЕ (контейнер + образ + volume + данные) ----------
# Удаляется ВСЁ, что связано с сервисом: контейнер, образ, анонимные volume,
# данные в folders/. Подтверждение обходится: make remove-<x> CONFIRM=yes

remove: ## !!! удалить ВЕСЬ стек: контейнеры, образы, volume, сеть, ВСЕ данные
	@if [ "$(CONFIRM)" != "yes" ]; then printf "Удалить ВЕСЬ стек БЕЗВОЗВРАТНО (контейнеры, образы, volume, данные)? Введите yes: "; read a; [ "$$a" = "yes" ] || { echo "ОТМЕНЕНО"; exit 1; }; fi
	docker compose down --rmi all --volumes --remove-orphans
	sudo rm -rf folders/samba_addc folders/users folders/share folders/transmission folders/plex_media_server \
	  $(if $(QBT),folders/qbittorrent )folders/radarr folders/sonarr folders/lidarr folders/bazarr folders/jellyfin folders/media folders/registry folders/vaultwarden folders/acestream folders/hls_dl folders/torrent_service folders/searxng folders/portainer folders/brave
	mkdir -p folders/samba_addc/etc folders/samba_addc/lib folders/users folders/share \
	  folders/plex_media_server/library folders/plex_media_server/movies folders/plex_media_server/tvseries \
	  $(QBT_DIRS)folders/radarr/config folders/sonarr/config \
	  folders/lidarr/config folders/bazarr/config folders/jellyfin/config folders/media/movies folders/media/tv folders/media/music folders/media/youtube \
	  folders/registry folders/vaultwarden/config folders/acestream folders/hls_dl/downloads folders/hls_dl/data folders/torrent_service/downloads folders/torrent_service/state folders/torrent_service/keytab folders/searxng folders/portainer
	@$(PRUNE)
	@echo "OK: стек удалён полностью (контейнеры, образы, volume, сеть, данные, build cache)"

remove-dc: ## !!! удалить DC полностью: контейнер, образ, volume, БАЗУ ДОМЕНА (folders/samba_addc)
	@if [ "$(CONFIRM)" != "yes" ]; then printf "Удалить $(DC) БЕЗВОЗВРАТНО (контейнер, образ, volume, базу домена — ВСЕ пользователи AD)? Введите yes: "; read a; [ "$$a" = "yes" ] || { echo "ОТМЕНЕНО"; exit 1; }; fi
	@img=$$(docker compose images -q $(DC) 2>/dev/null); \
	docker compose rm -sfv $(DC); \
	if [ -n "$$img" ]; then docker rmi $$img || true; fi; \
	sudo rm -rf folders/samba_addc; \
	mkdir -p folders/samba_addc/etc folders/samba_addc/lib; \
	echo "OK: $(DC) удалён полностью (контейнер, образ, volume, база домена). NAS без DC неработоспособен!"
	@$(PRUNE)

remove-nas: ## !!! удалить файловый сервер полностью: контейнер, образ, volume, ВСЕ шары и каталоги юзеров
	@if [ "$(CONFIRM)" != "yes" ]; then printf "Удалить $(NAS) БЕЗВОЗВРАТНО (контейнер, образ, volume, все домашние каталоги и общую шару)? Введите yes: "; read a; [ "$$a" = "yes" ] || { echo "ОТМЕНЕНО"; exit 1; }; fi
	@img=$$(docker compose images -q $(NAS) 2>/dev/null); \
	docker compose rm -sfv $(NAS); \
	if [ -n "$$img" ]; then docker rmi $$img || true; fi; \
	sudo rm -rf folders/users folders/share; \
	mkdir -p folders/users folders/share; \
	echo "OK: $(NAS) удалён полностью (контейнер, образ, volume, файлы пользователей)"
	@$(PRUNE)

remove-media: ## !!! удалить весь media-стек: контейнеры, образы, volume, ВСЕ загрузки и медиатеку
	@if [ "$(CONFIRM)" != "yes" ]; then printf "Удалить media-стек ($(if $(QBT),qBittorrent, )Radarr, Sonarr, Lidarr, Bazarr, Jellyfin) БЕЗВОЗВРАТНО (контейнеры, образы, volume, ВСЕ загрузки и медиатеку)? Введите yes: "; read a; [ "$$a" = "yes" ] || { echo "ОТМЕНЕНО"; exit 1; }; fi
	@imgs=$$(docker compose images -q $(MEDIA) 2>/dev/null); \
	docker compose rm -sfv $(MEDIA); \
	for i in $$imgs; do docker rmi $$i || true; done; \
	sudo rm -rf $(if $(QBT),folders/qbittorrent )folders/radarr folders/sonarr folders/lidarr folders/bazarr folders/jellyfin folders/media; \
	mkdir -p $(QBT_DIRS)folders/radarr/config folders/sonarr/config \
	  folders/lidarr/config folders/bazarr/config folders/jellyfin/config folders/media/movies folders/media/tv folders/media/music; \
	echo "OK: media-стек удалён полностью (контейнеры, образы, volume, загрузки и медиатека)"
	@$(PRUNE)

ifeq ($(QBT),)
remove-qbittorrent:
	@echo "qBittorrent уже выведен из compose — нечего удалять"
else
remove-qbittorrent: ## !!! вывести qBittorrent из строя (после импорта в Torrent Service): контейнер, образ, config и ВСЕ загрузки folders/qbittorrent; compose — блок удаляется, *arr переключаются на загрузки Torrent Service (проверить git diff, закоммитить)
	@if [ "$(CONFIRM)" != "yes" ]; then printf "Удалить qBittorrent БЕЗВОЗВРАТНО (контейнер, образ, config и ВСЕ загрузки в folders/qbittorrent)? Импорт в Torrent Service должен быть завершён, проверка хэшей пройдена. Введите yes: "; read a; [ "$$a" = "yes" ] || { echo "ОТМЕНЕНО"; exit 1; }; fi
	@if [ -z "$$(ls -A folders/torrent_service/downloads 2>/dev/null)" ]; then echo "ОТМЕНЕНО: folders/torrent_service/downloads пуста — сначала импортируй торренты в Torrent Service (⇩ qBittorrent в шапке) и дождись проверки хэшей"; exit 1; fi
	@img=$$(docker compose images -q $(QBT) 2>/dev/null); \
	docker compose rm -sfv $(QBT); \
	if [ -n "$$img" ]; then docker rmi $$img || true; fi; \
	sudo rm -rf folders/qbittorrent; \
	perl -0pi -e 's/\n\n  service_qbittorrent:.*?\n\n/\n/s' docker-compose.yml; \
	sed -i -e 's#\./folders/qbittorrent/downloads:/downloads$$#./folders/torrent_service/downloads:/downloads#' \
	  -e '/\.\/folders\/qbittorrent\/downloads:\/qbittorrent:ro$$/d' -e '/# папка qBittorrent (read-only)/d' -e '/QBT_COPY_FROM/d' \
	  -e 's/ service_qbittorrent service_radarr/ service_radarr/' -e '\#Порты 8280/6882: 8080/6881 заняты qBittorrent#d' \
	  -e 's/^\(  # Media-стек: \)qBittorrent/\1Torrent Service/' -e 's/напр\. service_qbittorrent:8080/напр. service_torrent_service:8280/' \
	  -e 's/связь qBittorrent <-> \*arr/связь Torrent Service <-> *arr/' -e 's/# Исключение — qBittorrent: он/# Исключение — Torrent Service: он/' \
	  -e 's/качает через qBittorrent/качает через Torrent Service/' docker-compose.yml; \
	docker compose config -q && echo "compose: OK" || { echo "compose: ОШИБКА после правки — смотри git diff docker-compose.yml"; exit 1; }; \
	echo "OK: qBittorrent удалён (контейнер, образ, config, загрузки). Дальше:"; \
	echo "  1. git diff docker-compose.yml — проверить, закоммитить"; \
	echo "  2. Radarr/Sonarr/Lidarr → Settings → Download Clients → qBittorrent: Host service_torrent_service, Port 8280, логин/пароль Torrent Service"; \
	echo "  3. make up-media — пересоздать *arr с загрузками Torrent Service"; \
	$(PRUNE)
endif

remove-plex: ## !!! удалить Plex полностью: контейнер, образ, volume, библиотеку и медиа
	@if [ "$(CONFIRM)" != "yes" ]; then printf "Удалить $(PLEX) БЕЗВОЗВРАТНО (контейнер, образ, volume, библиотеку и ВСЁ медиа)? Введите yes: "; read a; [ "$$a" = "yes" ] || { echo "ОТМЕНЕНО"; exit 1; }; fi
	@img=$$(docker compose images -q $(PLEX) 2>/dev/null); \
	docker compose rm -sfv $(PLEX); \
	if [ -n "$$img" ]; then docker rmi $$img || true; fi; \
	sudo rm -rf folders/plex_media_server; \
	mkdir -p folders/plex_media_server/library folders/plex_media_server/movies folders/plex_media_server/tvseries; \
	echo "OK: $(PLEX) удалён полностью (контейнер, образ, volume, медиатека)"
	@$(PRUNE)

remove-tg: ## !!! удалить Telegram-прокси полностью: контейнер + образ (данных нет)
	@if [ "$(CONFIRM)" != "yes" ]; then printf "Удалить $(TG) (контейнер + образ)? Введите yes: "; read a; [ "$$a" = "yes" ] || { echo "ОТМЕНЕНО"; exit 1; }; fi
	@img=$$(docker compose images -q $(TG) 2>/dev/null); \
	docker compose rm -sfv $(TG); \
	if [ -n "$$img" ]; then docker rmi $$img || true; fi; \
	echo "OK: $(TG) удалён (контейнер, образ)"
	@$(PRUNE)

remove-registry: ## !!! удалить Docker Registry полностью: контейнер, образ, ВСЕ образы в folders/registry
	@if [ "$(CONFIRM)" != "yes" ]; then printf "Удалить $(REG) БЕЗВОЗВРАТНО (контейнер, образ, ВСЕ хранимые образы)? Введите yes: "; read a; [ "$$a" = "yes" ] || { echo "ОТМЕНЕНО"; exit 1; }; fi
	@img=$$(docker compose images -q $(REG) 2>/dev/null); \
	docker compose rm -sfv $(REG); \
	if [ -n "$$img" ]; then docker rmi $$img || true; fi; \
	sudo rm -rf folders/registry; \
	mkdir -p folders/registry; \
	echo "OK: $(REG) удалён полностью (контейнер, образ, хранимые образы)"
	@$(PRUNE)

remove-vaultwarden: ## !!! удалить Vaultwarden полностью: контейнер, образ, ВСЕ пароли (folders/vaultwarden)
	@if [ "$(CONFIRM)" != "yes" ]; then printf "Удалить $(VW) БЕЗВОЗВРАТНО (контейнер, образ, база паролей ВСЕХ пользователей)? Введите yes: "; read a; [ "$$a" = "yes" ] || { echo "ОТМЕНЕНО"; exit 1; }; fi
	@img=$$(docker compose images -q $(VW) 2>/dev/null); \
	docker compose rm -sfv $(VW); \
	if [ -n "$$img" ]; then docker rmi $$img || true; fi; \
	sudo rm -rf folders/vaultwarden; \
	mkdir -p folders/vaultwarden/config; \
	echo "OK: $(VW) удалён полностью (контейнер, образ, база паролей)"
	@$(PRUNE)

remove-acestream: ## !!! удалить Ace Stream полностью (движок + Proxy): контейнеры, образы, кэш (folders/acestream)
	@if [ "$(CONFIRM)" != "yes" ]; then printf "Удалить $(ACEALL) БЕЗВОЗВРАТНО (контейнеры, образы, кэш стримов)? Введите yes: "; read a; [ "$$a" = "yes" ] || { echo "ОТМЕНЕНО"; exit 1; }; fi
	@for s in $(ACEALL); do \
		img=$$(docker compose images -q $$s 2>/dev/null); \
		docker compose rm -sfv $$s; \
		if [ -n "$$img" ]; then docker rmi $$img || true; fi; \
	done; \
	sudo rm -rf folders/acestream; \
	mkdir -p folders/acestream; \
	echo "OK: $(ACEALL) удалены полностью (контейнеры, образы, кэш)"
	@$(PRUNE)

remove-metube: ## !!! удалить MeTube полностью: контейнер, образ, ВСЕ загруженные видео (/media/youtube)
	@if [ "$(CONFIRM)" != "yes" ]; then printf "Удалить $(MT) БЕЗВОЗВРАТНО (контейнер, образ, ВСЕ видео в folders/media/youtube)? Введите yes: "; read a; [ "$$a" = "yes" ] || { echo "ОТМЕНЕНО"; exit 1; }; fi
	@img=$$(docker compose images -q $(MT) 2>/dev/null); \
	docker compose rm -sfv $(MT); \
	if [ -n "$$img" ]; then docker rmi $$img || true; fi; \
	sudo rm -rf folders/media/youtube; \
	mkdir -p folders/media/youtube; \
	echo "OK: $(MT) удалён полностью (контейнер, образ, видео)"
	@$(PRUNE)

remove-hlsdl: ## !!! удалить HLS-DL полностью: контейнер, образ, ВСЕ загрузки (folders/hls_dl)
	@if [ "$(CONFIRM)" != "yes" ]; then printf "Удалить $(HLS) БЕЗВОЗВРАТНО (контейнер, образ, ВСЕ загрузки в folders/hls_dl)? Введите yes: "; read a; [ "$$a" = "yes" ] || { echo "ОТМЕНЕНО"; exit 1; }; fi
	@img=$$(docker compose images -q $(HLS) 2>/dev/null); \
	docker compose rm -sfv $(HLS); \
	if [ -n "$$img" ]; then docker rmi $$img || true; fi; \
	sudo rm -rf folders/hls_dl; \
	mkdir -p folders/hls_dl/downloads folders/hls_dl/data; \
	echo "OK: $(HLS) удалён полностью (контейнер, образ, загрузки)"
	@$(PRUNE)

remove-torrent: ## !!! удалить Torrent Service полностью: контейнер, образ, ВСЕ загрузки и состояние (folders/torrent_service)
	@if [ "$(CONFIRM)" != "yes" ]; then printf "Удалить $(TS) БЕЗВОЗВРАТНО (контейнер, образ, ВСЕ загрузки и state в folders/torrent_service)? Введите yes: "; read a; [ "$$a" = "yes" ] || { echo "ОТМЕНЕНО"; exit 1; }; fi
	@img=$$(docker compose images -q $(TS) 2>/dev/null); \
	docker compose rm -sfv $(TS); \
	if [ -n "$$img" ]; then docker rmi $$img || true; fi; \
	sudo rm -rf folders/torrent_service; \
	mkdir -p folders/torrent_service/downloads folders/torrent_service/state folders/torrent_service/keytab; \
	echo "OK: $(TS) удалён полностью (контейнер, образ, загрузки, state)"
	@$(PRUNE)

remove-ldapmanager: ## !!! удалить LDAP Manager полностью: контейнер + образ (данных нет — сервис без состояния)
	@if [ "$(CONFIRM)" != "yes" ]; then printf "Удалить $(LDAPM) (контейнер + образ)? Введите yes: "; read a; [ "$$a" = "yes" ] || { echo "ОТМЕНЕНО"; exit 1; }; fi
	@img=$$(docker compose images -q $(LDAPM) 2>/dev/null); \
	docker compose rm -sfv $(LDAPM); \
	if [ -n "$$img" ]; then docker rmi $$img || true; fi; \
	echo "OK: $(LDAPM) удалён (контейнер, образ)"
	@$(PRUNE)

remove-searxng: ## !!! удалить SearXNG полностью: контейнер, образ, настройки
	@if [ "$(CONFIRM)" != "yes" ]; then printf "Удалить $(SXNG) (контейнер, образ, настройки)? Введите yes: "; read a; [ "$$a" = "yes" ] || { echo "ОТМЕНЕНО"; exit 1; }; fi
	@img=$$(docker compose images -q $(SXNG) 2>/dev/null); \
	docker compose rm -sfv $(SXNG); \
	if [ -n "$$img" ]; then docker rmi $$img || true; fi; \
	sudo rm -rf folders/searxng; \
	echo "OK: $(SXNG) удалён (контейнер, образ, настройки)"
	@$(PRUNE)

remove-portainer: ## !!! удалить Portainer полностью: контейнер, образ, настройки и пользователей (folders/portainer)
	@if [ "$(CONFIRM)" != "yes" ]; then printf "Удалить $(PT) БЕЗВОЗВРАТНО (контейнер, образ, настройки и учётки Portainer)? Введите yes: "; read a; [ "$$a" = "yes" ] || { echo "ОТМЕНЕНО"; exit 1; }; fi
	@img=$$(docker compose images -q $(PT) 2>/dev/null); \
	docker compose rm -sfv $(PT); \
	if [ -n "$$img" ]; then docker rmi $$img || true; fi; \
	sudo rm -rf folders/portainer; \
	mkdir -p folders/portainer; \
	echo "OK: $(PT) удалён полностью (контейнер, образ, настройки)"
	@$(PRUNE)

remove-brave: ## !!! удалить Brave полностью: контейнер, образ, профиль браузера (folders/brave: закладки, пароли, сессии)
	@if [ "$(CONFIRM)" != "yes" ]; then printf "Удалить $(BRAVE) БЕЗВОЗВРАТНО (контейнер, образ, профиль браузера — закладки, пароли, сессии)? Введите yes: "; read a; [ "$$a" = "yes" ] || { echo "ОТМЕНЕНО"; exit 1; }; fi
	@img=$$(docker compose images -q $(BRAVE) 2>/dev/null); \
	docker compose rm -sfv $(BRAVE); \
	if [ -n "$$img" ]; then docker rmi $$img || true; fi; \
	sudo rm -rf folders/brave; \
	echo "OK: $(BRAVE) удалён (контейнер, образ, профиль)"
	@$(PRUNE)

remove-watchtower: ## !!! удалить Watchtower полностью: контейнер + образ (данных нет)
	@if [ "$(CONFIRM)" != "yes" ]; then printf "Удалить $(WT) (контейнер + образ)? Введите yes: "; read a; [ "$$a" = "yes" ] || { echo "ОТМЕНЕНО"; exit 1; }; fi
	@img=$$(docker compose images -q $(WT) 2>/dev/null); \
	docker compose rm -sfv $(WT); \
	if [ -n "$$img" ]; then docker rmi $$img || true; fi; \
	echo "OK: $(WT) удалён (контейнер, образ)"
	@$(PRUNE)

# ---------- ЧИСТКА (данные и кэш сборки остаются) ----------

prune: ## убрать мусор от пересборок: старые образы без тега и остановленные контейнеры. Кэш сборки (cargo registry/target) НЕ трогаем — он и даёт «~1 мин вместо ~8»
	@docker image prune -f
	@docker container prune -f

# ---------- СТАТУС / ЛОГИ ----------

logs: ## живые логи всех сервисов
	docker compose logs -f
ps: ## статус сервисов
	docker compose ps

# ---------- ПОЛЬЗОВАТЕЛИ ДОМЕНА ----------

users: ## список пользователей домена
	docker exec $(DC) samba-tool user list

user-add: ## создать юзера AD + домашний каталог: make user-add U=ivan P='Str0ng_Pass!'
	@test -n "$(U)" && test -n "$(P)" || { echo "Usage: make user-add U=<user> P=<password>"; exit 2; }
	docker exec $(DC) samba-tool user create "$(U)" "$(P)"
	i=0; while :; do \
		docker exec $(NAS) wbinfo -n "$(U)" >/dev/null 2>&1 && break; \
		i=$$((i+1)); if [ $$i -ge 10 ]; then echo "Юзер создан в AD, каталог доделает автосинк (~60 сек)"; exit 0; fi; \
		sleep 3; \
	done
	docker exec $(NAS) mkdir -p /var/home-service/users/$(U)
	docker exec $(NAS) chown "$(DOMAIN)\\$(U):domain users" /var/home-service/users/$(U)
	docker exec $(NAS) chmod 700 /var/home-service/users/$(U)
	@echo "OK: $(DOMAIN)\\$(U) создан, домашний каталог готов"

user-del: ## удалить юзера AD и его каталог: make user-del U=ivan
	@test -n "$(U)" || { echo "Usage: make user-del U=<user>"; exit 2; }
	docker exec $(DC) samba-tool user delete "$(U)"
	docker exec $(NAS) rm -rf /var/home-service/users/$(U)
	@echo "OK: $(U) удалён (AD + домашний каталог)"

user-pass: ## сменить пароль юзера: make user-pass U=ivan P='New_Pass!'
	@test -n "$(U)" && test -n "$(P)" || { echo "Usage: make user-pass U=<user> P=<password>"; exit 2; }
	docker exec $(DC) samba-tool user setpassword "$(U)" --newpassword="$(P)"
	@echo "OK: пароль $(U) изменён"
