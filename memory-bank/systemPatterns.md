# System Patterns: Home Server

## System Architecture
Монолитный Docker Compose-стек на одном хосте. Ядро — домен Active Directory (Samba AD DC); файловый сервер — member домена; остальные сервисы независимы, связаны только через тома (volumes) в `folders/`.

```
docker-compose.yml
├── service_samba_addc      ← AD DC: DNS 53, Kerberos 88, RPC 135/49152, LDAP 389/636, GC 3268/3269
│     сеть: network_service (фикс. IP 172.28.0.53 — он же DNS для member'а и LAN)
│     состояние: folders/samba_addc/{etc,lib} (персистентно; при первом старте — provisioning домена)
├── service_samba_folder    ← member домена (security=ads, winbind, idmap rid), порт 445
│     join при каждом старте (net ads join --no-dns-updates)
│   ├── folders/users   -> /var/home-service/users   ([homes] доменных юзеров; внутри — симлинки torrents/ и hls/ на их загрузки, home_view.sh + ACL)
│   ├── folders/share   -> /var/home-service/share   (общая шара home_share)
│   ├── folders/hls_dl/downloads -> /var/home-service/hls     (шара [hls], force user = root — hls_dl пишет от root)
│   ├── folders/torrent_service/downloads -> /var/home-service/torrent (шара [torrent] = виртуальный корень /var/home-service/torrent-view/%U с симлинками downloads -> torrent/%U/downloads, shared -> torrent/shared; собирает torrent_view.sh из root preexec; wide links = Yes + unix extensions = No в run.sh; force user = ubuntu = uid 1000 = PUID сервиса)
│   └── services/samba_folder/config -> /etc/samba/smb.conf.d (секции шар)
├── media-стек (все в default-сети compose, связаны томами):
│     service_qbittorrent (8080 web UI, 6881 peer) → /downloads
│     service_radarr (7878) / service_sonarr (8989) / service_lidarr (8686) — импорт /downloads → /media/{movies,tv,music}
│     service_jellyfin (8096) — библиотеки из /media; service_plex и service_metube (→ /media/youtube) тоже подключены к folders/media
├── service_plex           (linuxserver/plex, порт 32400)
├── service_hls_dl         ← загрузчик видео (сборка из github), порт 8087; сеть: network_service (ради LDAP к DC); вход доменными учётками (AUTH_MODE=ad, LDAP-bind user@realm), загрузки folders/hls_dl/{downloads,data}
├── service_ldap_manager   ← web-менеджер каталога AD (сборка из github), порт 8088; без состояния (без томов); вход = pass-through bind к DC; сеть: network_service (ради LDAP к DC)
├── service_brave           ← браузер на сервере (linuxserver/brave, готовый образ), порт 3001 (https); default-сеть compose; профиль folders/brave; без входа (доверенная LAN)
├── service_dns           ← CoreDNS (готовый образ, services/dns/Corefile): AAAA → пусто, остальное → роутер; network_service 172.28.0.54; нужен qBittorrent (musl не переваривает REFUSED на пустые AAAA от DNS-прокси Keenetic)
├── #service_ace_stream    (ЗАКОММЕНТИРОВАН)
└── #service_ftp           (ЗАКОММЕНТИРОВАН)
```

Сеть: `network_service` (subnet 172.28.0.0/24, DC — 172.28.0.53). Media-стек/Plex вне этой сети (default-сеть compose). Исключения — service_hls_dl и service_ldap_manager: тоже в network_service (не-samba сервисы с интеграцией AD); service_dns — только в network_service (172.28.0.54); service_qbittorrent — в обеих сетях (default — чтобы *arr видели его по имени, network_service — ради service_dns).

## Key Technical Decisions
- **Active Directory на Samba AD DC** в отдельном контейнере + файловый сервер как member (security=ads + winbind + idmap rid 10000-999999). Домен HOME.ARPA (RFC 8375), NetBIOS HOME, DC dc1 — всё переопределяется в `.env`
- **Порт 445 опубликован только у файлового сервера** — DC без 445: работает join/логин/аутентификация, НЕ работают GPO/SYSVOL для Windows (осознанный компромисс домашней среды)
- **RPC dynamic ports зафиксирован на 49152** (`rpc server port`) + 135 — вместо публикации диапазона 49152-65535
- **Provisioning домена при первом старте** run.sh DC (проверка sam.ldb), база в volume → юзеры и машина переживают down/up
- **Member делает net ads join при каждом старте** (машинный секрет не персистентится) — штатно; DNS-обновления отключены (--no-dns-updates, чтобы не писать docker-IP в DNS)
- **Member использует DNS от DC** (`dns: 172.28.0.53`) — docker embedded DNS не умеет SRV; DC сам форвардит внешние запросы к AD_DNS_FORWARDER
- **Секреты в `.env`** (gitignore): AD_ADMIN_PASSWORD, AD_JOIN_PASSWORD; шаблон — `.env.example`
- **Готовые образы linuxserver.io** для qBittorrent, Radarr, Sonarr, Lidarr, Jellyfin, Plex; Samba-сервисы собираются кастомно из ubuntu:26.04 LTS
- **Конфиги шар Samba** — файлы в smb.conf.d, при старте run.sh генерирует [global] (домен) и приклеивает шары через cat (построчный while-read убран — манглил бэкслэши/пробелы)
- **Автосинк ФС ↔ AD (home_sync.sh)** — фоновый цикл в member-контейнере (SYNC_INTERVAL, по умолч. 60с): доменный юзер без каталога → создаётся users/<u> (chown u:domain users, 0700); каталог без юзера в AD → архивируется в users/.deleted/<u>_<ts> (не rm — защита от ложного срабатывания при недоступном DC; гарды wbinfo -P/-u). Работает независимо от способа создания юзера (make user-add / RSAT / samba-tool напрямую)
- **[homes] защищён** invalid users = root Administrator krbtgt Guest; встроенные учётки не получают шары
- **Данные отделены от контейнеров** — всё в `folders/`, каталог в `.gitignore`
- **Самообновление из браузера (hls_dl, LDAP Manager, Ace Stream Proxy)** — CI-релиз на каждый push в main с тегом = короткий sha, новизна = «sha сборки начинается с тега релиза» (docker-сборка без sha — по времени). **Версии semver/ручные теги отвергнуты 18.12.2026**: единственный потребитель релизов — свой сервер, sha информативнее номера, ручной тег = шаг, который забывается, после чего кнопка молчит. Пересмотреть, если сервисами начнут пользоваться другие люди

## Design Patterns in Use
- Declarative infrastructure-as-code (docker-compose)
- Volume-mounted configuration (конфиги подключаются с хоста)
- Admin-скрипты как «API поверх docker exec» (управление пользователями)

## Component Relationships
- AD DC ←join— Файловый сервер (аутентификация доменных юзеров на шарах через winbind)
- LAN-клиенты (Win/Mac/Linux) → DNS 53 сервера → SRV-записи → Kerberos/LDAP DC → вход в домен; шары → 445 файлового сервера (логин HOME\user)
- qBittorrent (/downloads) -> Radarr/Sonarr/Lidarr (автоимпорт) -> /media/{movies,tv,music} -> Jellyfin (и Plex вручную)
- Plex/media-стек с AD НЕ интегрируются (свои локальные аккаунты)

## Critical Implementation Paths
- `docker-compose.yml` — сервисы, порты, subnet 172.28.0.0/24, .env-переменные
- `services/samba_addc/run.sh` — provisioning домена при первом старте, `exec samba -i`
- `services/samba_folder/run.sh` — генерация krb5.conf/smb.conf (member), авто-join, winbind+smbd
- `bash/add_user.sh` / `del_user.sh` → ЗАМЕНЕНЫ на Makefile: цели user-add/user-del/user-pass/users + env/up/down/logs/ps
- `services/samba_folder/run.sh` — генерация krb5.conf/smb.conf (member), авто-join, winbind+smbd
- `.env` — секреты и параметры домена (НЕ коммитить)

## Известные проблемы / подводные камни
- DC без порта 445 → Windows-клиенты: вход в домен и логин работают, GPO/SYSVOL — нет
- Порт 53 на хосте должен быть свободен (DC DNS); конфликт с dnsmasq/AdGuard/Pi-hole
- LAN-клиенты должны использовать сервер как DNS (настройка DHCP роутера), иначе SRV-записи домена не найдутся
- Kerberos чувствителен к времени: NTP на хосте обязателен
- `services/ace-stream/Dockerfile` ссылается на отсутствующие файлы (`search.py`, `setup.cfg`, `default.conf`, `nginx.conf`) — образ не собирается
- qBittorrent: временный пароль в логе контейнера — сменить после первого входа; ports 8080/6881 только из доверенной LAN
