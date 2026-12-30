# Tech Context: Home Server

## Technologies Used
- **Docker Compose** (version "3.9") — оркестрация всех сервисов
- **Samba AD DC** (custom build ubuntu:26.04 LTS) — Active Directory: DNS (SAMBA_INTERNAL), Kerberos KDC, LDAP/LDAPS, Global Catalog; домен HOME.ARPA
- **Samba member + winbind** (custom build ubuntu:26.04 LTS) — файловый сервер в домене, idmap rid, порт 445
- **Kerberos/krb5** — аутентификация (порты 88, 464)
- **Media-стек (linuxserver)** — qBittorrent (8080 web UI, 6881 tcp/udp peer), Radarr 7878, Sonarr 8989, Lidarr 8686, Jellyfin 8096; связаны общими томами /downloads (qBittorrent+*arr) и /media (*arr+Jellyfin) + default-сеть compose
- **Portainer** (portainer/portainer-ce) — web-UI Docker, порт 9443 (https), docker.sock монтируется (root-доступ к хосту — осознанно), данные folders/portainer
- **Watchtower** (nickfedor/watchtower:1.25.1 — продолжение архивированного containrrr/watchtower) — автообновление готовых образов media-стека и Plex (список в `command:`), `WATCHTOWER_SCHEDULE=0 0 5 * * *` (ежедневно 05:00 MSK; 6 полей: сек мин час день месяц нед), `WATCHTOWER_CLEANUP=true`, docker.sock монтируется, web-UI и данных нет; свои сборки из git не трогает
- **MeTube** (alexta69/metube, порт 8081) — yt-dlp web-UI, /downloads = folders/metube/downloads; **SearXNG** (searxng/searxng, 8888→8080) — метапоисковик, settings автогенерация при первом старте
- **Bazarr** (lscr.io/linuxserver/bazarr) — субтитры для media-стека, порт 6767, том /media; API Radarr/Sonarr через UI
- **Ace Stream Engine 3.2.11** — кастомная сборка (ubuntu:22.04 base + официальный тарбл download.acestream.media/linux; cp310 => только 22.04), порт 6878, multi-stage (builder: apsw/lxml/PyNaCl/pycryptodome/isodate), healthcheck get_version
- **Vaultwarden** (vaultwarden/server — официального образа у linuxserver.io нет, lscr.io-путь отвечал `denied` и валил весь make up) — пароли (Bitwarden-совместимый), порт 8222, sqlite; HTTP для нативных клиентов/расширения, web-vault требует HTTPS; SIGNUPS_ALLOWED/ADMIN_TOKEN из .env
- **registry:2** — Docker Registry, порт 5000, HTTP (клиентам нужен insecure-registries в daemon.json), данные в folders/registry, без аутентификации (доверенная LAN; Harbor отклонён как overkill)
- **tg-ws-proxy** (FlowSeal/tg-ws-proxy, MTProto over WebSocket) — Telegram-прокси, порт 1443; образ собирается из git-контекста с пином тега v1.11.4; секрет TG_WS_PROXY_SECRET в .env (пусто = random на каждый рестарт)
- **Plex Media Server** — образ `lscr.io/linuxserver/plex:latest`, порт 32400
- **Brave** (lscr.io/linuxserver/brave:latest, образ Selkies ~2.9 ГБ) — браузер на сервере: окно Brave транслируется в браузер любого устройства, порт 3001 (**https**, самоподписанный сертификат; https обязателен — WebCodecs для видео/звука; http-порт 3000 в образе только для reverse-proxy, не публикуется); `shm_size: 1gb`; без входа («access open» — доверенная LAN), basic-auth — пара `CUSTOM_USER`/`PASSWORD` (закомментирована); профиль — folders/brave; Watchtower не трогает (обновление — `make build`/`docker compose pull`); управление `make up-brave|down-brave|remove-brave`
- **HLS-DL** (BagmanovIlnar/hls_dl, сборка из github-контекста) — загрузчик видео (HLS/m3u8, headless chromium, yt-dlp), порт 8087, Rust/axum, встроенный ffmpeg+chromium+yt-dlp в образе; вход через AD (AUTH_MODE=ad, LDAP-bind user@realm к DC через network_service); сеть: network_service (не default — только ради AD DC). В AD-режиме администратор — член группы «Domain Admins» (env `ADMIN_GROUP`; при входе после bind ищется запись по sAMAccountName от DC=<домен> и читается memberOf, кэш вместе с проверкой пароля ~10 мин): видит все загрузки, Настройки и «Обновление»; остальные — только свой каталог. Репозиторий «Обновления» — константа в бинарнике (настройки `update_url` нет с 18.12.2026); «Загрузки» постранично (`GET /api/files?offset=&limit=&dirs=true` → `total`, 60 плиток/стр., адрес `/files?dir=…&page=N`); `/api/thumb` — кадр из 10–90 % длительности (seed = хеш пути, без ffprobe: длительность из баннера `ffmpeg -i`); после «Обновить» страница перезагружается и показывает «✓ Обновление завершено»; перетаскивание плиток игнорирует случайный сдвиг < 40 px и отпускание папки на самой себе, `/api/move` в самого себя → 400 с текстом (f6990f4); «Каталог» в «Новая закачка»/«Все видео актера» — комбобокс: поле пути + ▾ → ленивое дерево списком под полем, авторазворачивание до выбранного (cd40ce2); кнопки «↑ Вверх» в тулбаре нет — первая плитка списка «⬆ вверх» (`.tile.updir`), только если `canUp()` (f102388); «Каталог» в окнах — комбобокс `.dir.combo`: одно поле (CSS `.combo` — фон/рамка как у select), внутри input без рамки + кнопка `.t` ▾/▴, список — `.mtree` абсолютным выпаданием (d612f69); клик по плитке выделяет (`.tile.sel`, одно), двойной клик открывает — `tileClick(li, open)` (1d8a581); YouTube качает только yt-dlp (свой экстрактор закрыт: `docs/plan-own-youtube.md`, no-go — SABR/poToken), с `--check-formats` против 403/503 на AV1-форматах (bf678f1); в образе нет JS-рантайма — свежий yt-dlp предупреждает о deprecated-режиме, deno добавлять когда станет обязательным
- **LDAP Manager** (BagmanovIlnar/ldap_manager, сборка из github-контекста) — web-менеджер LDAP/AD-каталога (Rust, REST API + Swagger + web-UI), порт 8088; без состояния и томов — pass-through аутентификация (bind к DC от лица вошедшего), LDAP_BASE_DN из .env (AD_BASE_DN); сеть: network_service (только ради DC). Самообновление из браузера: `/api/version`, `/api/update/check|apply` (право — член группы ADMIN_GROUP/«Domain Admins»), CI-релиз = musl-бинарник с тегом = короткий sha; **интерфейс в release-сборке внутри бинарника** (`src/assets.rs`, `include_bytes!`; с диска — только debug-сборка или явный PUBLIC_DIR), поэтому кнопка «Обновить» меняет и UI
- **Ace Stream Proxy** (BagmanovIlnar/acestream-proxy, сборка из github-контекста) — прокси над движком Ace Stream со встроенным веб-интерфейсом (Rust/axum, native web-components + shadow DOM), порт 8085; без состояния и томов; ходит к движку по имени сервиса (`ACESTREAM_URI=service_acestream`); `restart: always`. Самообновление из браузера — те же эндпоинты, но без входа: запрос принимается только со страницы сервиса (Origin = Host), иначе 403; 409 = уже актуально. Интерфейс тоже внутри бинарника в release (`src/assets.rs`; `Cache-Control: no-cache` ставит сам раздачик — посредника no_cache здесь нет). docker-сборка: `rust:1-bookworm` (не trixie: glibc рантайма 2.36) → `debian:bookworm-slim` + ffmpeg. `index.html` отдаётся с `Clear-Site-Data: "cache"`: у клиентов, посещавших старые сборки (скрипты кэшировались эвристически), при первом открытии новый каркас сочетался со старыми модулями → пустые вкладки; теперь кэш сбрасывается сам, без жёсткой перезагрузки
- **vsftpd** (отключён), **Ace Stream** (отключён, образ не собирается)
- **Shell-скрипты** (POSIX sh) — управление доменными пользователями через samba-tool

## Development Setup
- Хост: Linux-сервер с Docker/Docker Compose (на Mac-рабочей копии docker нет — валидация yaml/скриптов сделана без запуска)
- Обязательно: `cp .env.example .env` и заполнить пароли (AD_ADMIN_PASSWORD, AD_JOIN_PASSWORD — сложные: 3 класса символов, от 7 символов)
- Запуск: `docker compose up -d --build`; логи домена: `docker compose logs -f service_samba_addc`
- Репозиторий: git; данные: `folders/` (gitignore), секреты: `.env` (gitignore)

## Technical Constraints
- Сеть `network_service` = 172.28.0.0/24; DC всегда 172.28.0.53 (на него завязаны dns: и extra_hosts у member'а), service_dns — 172.28.0.54 (на него ссылаются dns: у qBittorrent)
- Порт 53 хоста — только для DC DNS; порт 445 — только для файлового сервера (у DC не публикуется → GPO/SYSVOL недоступны с Windows)
- Клиенты домена (Win/Mac/Linux) должны получать DNS = IP сервера (настройка DHCP роутера) — иначе SRV-записи не резолвятся
- Kerberos требует точного времени: NTP на хосте обязателен (контейнеры наследуют часы хоста)
- Домен HOME.ARPA / NetBIOS HOME — смена через .env (переделать provisioning: удалить folders/samba_addc/lib)
- Контейнеры linuxserver: PUID=1000, PGID=1000, TZ=Europe/Moscow
- qBittorrent: временный пароль в логе контейнера при первом старте (сменить)
- DNS контейнеров: при `127.0.0.53` в `/etc/resolv.conf` хоста (systemd-resolved stub) Docker подставляет контейнерам `8.8.8.8` напрямую — из сети провайдера тот не резолвит трекеры («Host not found (non-authoritative)»). DNS роутера контейнерам напрямую тоже не годится: DNS-прокси Keenetic (upstream — XRay/XKeen, `ip name-server 192.168.1.1:1053`) отвечает `REFUSED` на любой пустой ответ upstream'а — в т.ч. AAAA для имён без IPv6 (A без записей тоже), а musl (все Alpine-образы) из-за одного отказного ответа считает имя неразрешённым целиком (glibc — нет). Поэтому `service_dns` (CoreDNS 172.28.0.54, `services/dns/Corefile`): AAAA → пустой NOERROR, остальное → роутер 192.168.1.1; qBittorrent использует его через `dns:`. **hls_dl тоже (`dns: [172.28.0.54]`, с 30.12.2026): его рабочий бинарник — статический musl (CI-ассет, ставится кнопкой «Обновить»), а musl падает целиком на REFUSED/SERVFAIL AAAA — иначе «GitHub недоступен: error sending request»; DNS из контейнера проверять musl-инструментом, `getent`/`curl` (glibc) дадут ложное «ок».** DNS хоста оставлять как есть. `1.1.1.1` из этой сети не отвечает вообще (дефолт `AD_DNS_FORWARDER=1.1.1.1` здесь не годится)
- Windows Home не входит в домен; Plex/Jellyfin/qBittorrent/*arr не поддерживают AD/LDAP

## Dependencies
- linuxserver/qbittorrent|radarr|sonarr|lidarr|jellyfin:latest (docker hub lscr.io)
- coredns/coredns:1.15.0 (service_dns — DNS-форвардер для musl-контейнеров)
- linuxserver/plex:latest (docker hub lscr.io)
- ubuntu:26.04 LTS (база для custom-сборок; обновлено с 22.04; проверено: samba-ad-provision, init.d smbd/winbind, rpc server port — всё на месте)
- vstavrinov/acestream-engine (для отключённого ace-stream; образ сейчас не собирается — отсутствуют файлы контекста)

## Tool Usage Patterns
- `make help` — справка; `make user-add U=<user> P=<pass>` — доменный юзер + домашний каталог (chown DOMAIN\user, 0700, с ожиданием видимости в winbind)
- `make user-del U=<user>` / `make user-pass U= P=` / `make users` — удаление/пароль/список
- `make env` / `up[-dc|nas|plex|media]` / `down[-...]` — запуск/остановка (всего стека или по сервису; down = только stop, данные живы)
- `make build[-dc|nas]` — сборка кастомных образов
- `make remove[-dc|nas|plex|media|acestream|...]` — ПОЛНОЕ удаление: контейнер + образ + анонимные volume + данные в folders/ (rm -rf с восстановлением git-заглушек .gitignore); подтверждение через read, обход — CONFIRM=yes; каждая remove-цель в конце чистит хвосты (PRUNE = docker image prune -f && docker builder prune -f) — docker prune не нужен; базовые образы остаются тегированными (убирает только ручной docker image prune -a)
- Управление руками: `docker compose ...`; при down/up member сам переjoin'ится — штатно
- Диагностика домена: `docker exec service_samba_addc samba-tool dns query localhost HOME.ARPA @ ALL -U administrator`
