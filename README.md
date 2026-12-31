# Home Server

Домашний сервер на Docker Compose: **Active Directory (Samba AD DC)** + файловый сервер (Samba) + media-стек: **qBittorrent → Radarr/Sonarr/Lidarr (+Bazarr) → Jellyfin** + медиасервер **Plex**, Ace Stream, MeTube (видео с YouTube), HLS-DL (загрузчик видео с входом через домен), LDAP Manager (управление каталогом AD), Telegram-прокси, Docker Registry, Vaultwarden (пароли) и SearXNG (поиск).

Единая аутентификация для **Linux, Windows, macOS** через собственный домен `HOME.ARPA`.

## Сервисы

| Сервис | Назначение | Порты |
|---|---|---|
| `service_samba_addc` | Samba AD DC: DNS, Kerberos, LDAP, пользователи | 53, 88, 135, 389, 464, 636, 3268, 3269, 49152 |
| `service_samba_folder` | Файлы: шара `home_share`, домашние каталоги `[homes]` (внутри — ссылки `torrents` и `hls` на свои загрузки), шары загрузок `[hls]` и `[torrent]` | 445 |
| `service_qbittorrent` | Торрент-клиент (BitTorrent), web-UI | 8080, 6881 |
| `service_torrent_service` | Torrent Service — торрент-клиент на librqbit с API qBittorrent (для *arr), **вход через домен AD**; DNS через `service_dns` | 8280, 6882 |
| `service_dns` | DNS-форвардер для qBittorrent (Alpine/musl не дружит с отказами роутера на AAAA): AAAA → пусто, остальное — роутеру. Настроек не требует | — |
| `service_radarr` | Автозагрузка фильмов | 7878 |
| `service_sonarr` | Автозагрузка сериалов | 8989 |
| `service_lidarr` | Автозагрузка музыки | 8686 |
| `service_bazarr` | Субтитры для фильмов и сериалов | 6767 |
| `service_jellyfin` | Медиасервер | 8096 |
| `service_plex` | Медиасервер | 32400 |
| `service_tg_ws_proxy` | Telegram MTProto-прокси (WebSocket) | 1443 |
| `service_registry` | Docker Registry — хранилище собственных образов | 5000 |
| `service_vaultwarden` | Vaultwarden — пароли (Bitwarden-совместимый сервер) | 8222 |
| `service_acestream` | Ace Stream Engine 3.2.11 — p2p-стриминг | 6878 |
| `service_acestream_proxy` | Ace Stream Proxy — шаринг сессий движка, HLS/TS, транскод + веб-интерфейс | 8085 |
| `service_metube` | MeTube — загрузка видео с YouTube и 100+ сайтов (yt-dlp) → /media/youtube | 8081 |
| `service_hls_dl` | HLS-DL — загрузчик видео (HLS/m3u8, YouTube, сайты с плеерами), **вход через домен AD** | 8087 |
| `service_ldap_manager` | LDAP Manager — web-менеджер каталога AD (записи, группы, пароли), **вход через домен AD** | 8088 |
| `service_searxng` | SearXNG — приватный метапоисковик | 8888 |
| `service_portainer` | Portainer — web-UI управления Docker | 9443 |
| `service_watchtower` | Watchtower — автообновление образов media-стека и Plex (ежедневно в 05:00), без web-UI | — |
| `service_brave` | Brave — браузер на сервере: окно Brave в браузере любого устройства (**https**) | 3001 |
| ~~service_ftp~~ | Отключён (закомментирован) | — |

### Как связаны media-сервисы

Все сидят в общей сети compose и видят друг друга по именам; пути томов совпадают, поэтому Remote Path Mapping не нужен:

```
qBittorrent (/downloads) ──качает──▶ Radarr/Sonarr/Lidarr ──импортируют──▶ /media/{movies,tv,music} ──▶ Jellyfin (авто) + Plex (после п.4)
                                        └─ Bazarr: субтитры к /media/{movies,tv}
MeTube (:8081, yt-dlp) ──────────────────────────────────▶ /media/youtube ──▶ Jellyfin/Plex (после п.5)
```

Разовая настройка — в разделе «Настройка media-стека» ниже.

## Первый запуск

```bash
make env    # создаст .env из шаблона — пропиши пароли (3 класса символов, от 7)
make up     # сборка + запуск
make logs   # ждать "provisioned" у service_samba_addc и статуса healthy
```

Первый старт DC создаёт домен и пишет базу в `folders/samba_addc/` (персистентна). Файловый сервер сам вводится в домен при каждом старте — это штатно.

В `.env` есть и опциональные переменные (см. соответствующие разделы): `TG_WS_PROXY_SECRET` (Telegram-прокси), `SIGNUPS_ALLOWED` / `ADMIN_TOKEN` (Vaultwarden), `SEARXNG_BASE_URL` (SearXNG) — их можно заполнить позже.

## Управление и пользователи (make help — полная справка)

```bash
# запуск / остановка / сборка: весь стек или по группе
# (up-dc, up-nas, up-plex, up-media, up-tg, up-registry, up-vaultwarden, up-acestream, up-metube, up-hlsdl, up-torrent, up-searxng, up-portainer, up-watchtower)
make up / down / build            # весь стек (down = только остановка, данные живы)
make up-nas / down-nas / build-dc # конкретный сервис

# ПОЛНОЕ удаление: контейнер + образ + volume + ВСЕ данные сервиса (prune не нужен)
make remove                        # весь стек (образы, volume, сеть, все folders/)
make remove-dc                     # + база домена (все юзеры AD!)
make remove-nas                    # + все домашние каталоги и общая шара
make remove-media                  # + все загрузки и медиатека media-стека
make remove-tg                     # + Telegram-прокси (данных нет)
make remove-registry              # + ВСЕ образы в registry
make remove-vaultwarden           # + база паролей ВСЕХ пользователей!
make remove-acestream             # + кэш стримов (движок + Proxy)
make remove-metube                # + все загруженные видео
make remove-hlsdl                 # + все загрузки HLS-DL (folders/hls_dl)
make remove-torrent               # + все загрузки и state Torrent Service (folders/torrent_service)
make remove-ldapmanager           # LDAP Manager (данных нет — сервис без состояния)
make remove-searxng               # + настройки поиска
make remove-portainer             # + настройки и учётки Portainer
make remove-watchtower            # Watchtower (данных нет)
make remove-plex                   # + медиатека

# пользователи домена
make user-add U=ivan P='Str0ng_Pass!'
make user-del U=ivan
make user-pass U=ivan P='New_Pass!'
make users

make ps / logs
```

⚠️ `remove-*` запрашивает подтверждение (обойти: `make remove-<x> CONFIRM=yes`) и удаляет данные БЕЗВОЗВРАТНО — образ, контейнер, анонимные volume и соответствующие каталоги в `folders/`.

**Данные на большом диске**: `make folders-link BIG=/mnt/big/home_server/folders` — один раз: останавливает стек, копирует `folders/` туда (диск должен быть в ext4/xfs — Samba нужны права и xattr; NTFS/exFAT не подойдут), заменяет каталог символической ссылкой и запускает стек обратно. Compose монтирует пути через ссылку, после перезагрузки ничего делать не нужно; git ссылку и заглушки не видит (`folders` в `.gitignore`, заглушкам ставится `skip-worktree`). Если на большом диске нужен только один подкаталог (например, медиатека) — ссылку на него делай вручную (`folders/media` → каталог на диске), стоп/старт стека тот же. Отмена — `make folders-unlink` (копирует обратно и убирает ссылку; копия на диске остаётся — удали вручную после проверки).

⚠️ После `make remove-plex` сервер придётся заново привязать к plex.tv (Настройки → Удалённый доступ; при необходимости раскомментировать `PLEX_CLAIM` в docker-compose.yml с новым кодом с plex.tv/claim) и пересобрать библиотеки. Удалённый доступ извне LAN требует проброса порта 32400 на роутере.

Доступ к персональной шаре: `\\<IP-сервера>\ivan`, логин `HOME\ivan`.
Загрузки сервисов — те же файлы, что видят сами сервисы, ничего никуда не копируется: `\\<IP-сервера>\hls` = `folders/hls_dl/downloads` целиком (каталоги по логинам hls_dl, кэш `.preview` скрыт; rw для всех). Torrent Service — как в его «Файлах» (`downloads/` + `shared/`): `\\<IP-сервера>\torrent` показывает `downloads/` — **свои** загрузки (`folders/torrent_service/downloads/<логин>/downloads`, rw; каталог создаётся при первом подключении) и рядом `shared/` — общую раздачу («Расшарить всем», rw для всех: самба не знает владельца, политика «пишет владелец/админ» — только в вебе сервиса). Логин в вебе сервиса вводи в том же виде, что доменный (папка называется как логин). Внутри самба работает от uid сервиса (hls_dl — root, torrent — 1000), поэтому удалённое из шары пропадает и для сервиса, и наоборот. После `make remove-hlsdl` / `remove-torrent` перезапусти NAS (`make up-nas`) — шара будет держать старый пустой каталог.

Свои загрузки — и в домашней шаре, рядом с остальным: `\<IP-сервера>\<логин>\torrents` (загрузки Torrent Service, то же, что `[torrent]` → `downloads`) и `\<IP-сервера>\<логин>\hls` (личный каталог в HLS-DL; админы hls_dl видят весь каталог в `[hls]`). Это ссылки на каталоги сервисов, создаются автоматически при подключении к дому (`home_view.sh`), права на запись подливаются при подключении и раз в минуту (`home_sync.sh`) — новое, что сервис скачал при смонтированной шаре, станет доступно на запись в течение минуты (или после переподключения). Файлы, созданные через эти ссылки, принадлежат сервису (`inherit owner`), поэтому маски в доме — `0660`/`0770` вместо `0600`/`0700`; снаружи каталог дома по-прежнему `0700`.
Смена пароля Administrator: правь `AD_ADMIN_PASSWORD` в `.env` и рестартни DC (`docker compose restart service_samba_addc`) — при старте пароль синхронизируется с доменом автоматически.

## Настройка media-стека (разовая, после первого `make up`)

Все адреса: `http://<IP-сервера>:<порт>` — qBittorrent `8080`, Radarr `7878`, Sonarr `8989`, Lidarr `8686`, Bazarr `6767`, Jellyfin `8096`.

### Шаг 1. qBittorrent — задать свой пароль

1. Пока постоянный пароль не задан, контейнер при каждом старте печатает в лог новый временный пароль:
   ```bash
   docker compose logs service_qbittorrent | grep -i password
   ```
2. Войди в web-UI `:8080` — логин `admin`, пароль из лога.
3. Меню ⚙ → Web UI → Authentication: укажи свои логин/пароль → Save. После этого временные пароли больше не генерируются.
4. Больше ничего настраивать не нужно: путь сохранения уже `/downloads`, peer-порт `6881` уже проброшен.
5. Трекеры и DNS. Если в колонке *Status* у трекеров `Host not found` — контейнер не смог разрешить адрес трекера. Две причины сходятся в одну: (а) при `127.0.0.53` в `/etc/resolv.conf` хоста Docker подставляет контейнерам `8.8.8.8` напрямую, а провайдер из своей сети трекеры не отдаёт; (б) просто указать контейнеру DNS роутера нельзя — DNS-прокси Keenetic (его upstream — XRay из XKeen) отвечает `REFUSED` на любой пустой ответ upstream'а, в том числе на AAAA для имён без IPv6-адреса (большинство сайтов), а Alpine-контейнеры (libc musl) из-за этого считают имя неразрешённым. Поэтому в стеке есть `service_dns` (CoreDNS): на AAAA он отвечает «пусто», всё остальное пересылает роутеру (через туннель, мимо провайдера), и qBittorrent использует его через `dns:` в compose. Ничего настраивать не нужно, DNS хоста менять тоже не нужно. Проверка:
   ```bash
   docker exec service_qbittorrent nslookup bt.piratbit.club     # должен вернуть IP трекера
   docker compose logs service_dns                                # кто что спрашивал, ошибки форвардинга
   ```
   Проверка, что роутер перестал так делать (другая прошивка/другой роутер): `dig AAAA github.com @192.168.1.1` → `NOERROR` — тогда `service_dns`, `dns:` и `networks:` у qBittorrent можно просто удалить.
   Оранжевый значок «нет входящих» — не ошибка: чтобы принимать входящие соединения, на роутере нужен проброс tcp/udp `6881` → IP сервера.

⚠️ Пароль из шага 1.3 понадобится в шаге 2 — его указывают в каждом *arr.

### Шаг 2. Radarr / Sonarr / Lidarr — одинаковая настройка (повторить в каждом)

**2.1. Защита входа (первый экран после установки):**
Settings → General → Authentication Method:
- `Forms (Login Page)` + свой пароль — если в LAN есть посторонние;
- `No Authentication` — упрощение для доверенной домашней сети.

**2.2. Клиент загрузок — qBittorrent:**
Settings → Download Clients → `+` → qBittorrent:

| Поле | Значение |
|---|---|
| Name | qBittorrent |
| Host | `service_qbittorrent` (имя сервиса в compose — контейнеры видят друг друга по нему) |
| Port | `8080` |
| Username / Password | логин/пароль из шага 1.3 |
| Category | необязательно: `radarr` / `sonarr` / `lidarr` — чтобы загрузки не перемешивались в `/downloads` |

→ `Test` (должно быть зелёное) → `Save`.

**2.3. Корневая папка (куда импортируется медиа):**
Settings → Media Management → Root Folders → `+`:
- Radarr: `/media/movies`
- Sonarr: `/media/tv`
- Lidarr: `/media/music`

**2.4. Индексеры (торрент-поиск) — без них *arr не находит релизы:**
Settings → Indexers → `+` → выбери доступные торрент-трекеры из списка (для приватных нужны логин/API-ключ, публичные добавляются сразу).

**2.5. Проверка:** Movie/Series/Artist → Search → добавь что-нибудь → *arr сам поставит задачу в qBittorrent (`:8080` → Transfers), после скачивания импортирует файл в корневую папку и удалит торрент.

**2.6. Bazarr — субтитры (порт 6767):**
Settings → Providers настроить язык (Russian) и провайдеров субтитров, затем подключить библиотеки:
- Settings → Radarr → Enabled, Host `service_radarr`, Port `7878`, API Key (Radarr: Settings → General → API Key)
- Settings → Sonarr → Enabled, Host `service_sonarr`, Port `8989`, API Key (Sonarr: Settings → General → API Key)

Пути совпадают (`/media` в обоих) — Bazarr сам подпишет сериалы/фильмы субтитрами и будет держать их актуальными при апгрейдах качества.

### Шаг 3. Jellyfin — библиотеки

1. Мастер первого входа `:8096`: язык → создать пользователя с паролем.
2. Добавить библиотеки (Dashboard → Libraries → `+` Add Media Library):

| Путь | Тип контента |
|---|---|
| `/media/movies` | Movies |
| `/media/tv` | Shows |
| `/media/music` | Music |

3. В каждой библиотеке Preferred metadata language: `Russian`.
4. Новые файлы *arr подхватываются автоматически (планровщик сканирует библиотеки; форс — Dashboard → Libraries → Scan All Libraries).
5. Аппаратное транскодирование (Intel QuickSync): раскомментируй `devices: /dev/dri:/dev/dri` в docker-compose.yml → `make up-media` → Dashboard → Playback → Transcoding → Hardware acceleration: Intel QuickSync.

### Шаг 4. Plex — те же библиотеки media-стека (опционально)

Plex подключён к той же медиатеке (`/media` = `folders/media`). После старта Plex (`:32400`):
1. Настройки → Медиатеки → Добавить библиотеку:
   - Фильмы → папка `/media/movies`
   - Сериалы → папка `/media/tv`
   - Музыка → папка `/media/music`
2. Включи «Сканировать медиатеку периодически» — новые файлы *arr будут подхватываться сами.

(Старые каталоги `/movies`, `/tv` из `folders/plex_media_server/` остаются подключёнными как есть.)

### Шаг 5. MeTube — видео с YouTube в той же медиатеке

MeTube уже пишет в `/media/youtube`. Добавь библиотеку в Jellyfin (и при желании в Plex): тип контента **Home Videos**, папка `/media/youtube` — случайные названия с YouTube не будут портиться метаданными.

## Docker Registry (хранилище собственных образов)

Поднят `registry:2` (порт 5000, данные в `folders/registry/`) — вместо тяжёлого Harbor: тот требует ~10 контейнеров (БД, redis, trivy), свой установщик и HTTPS-сертификаты. Если понадобятся UI/сканирование/репликация — Harbor ставится отдельным проектом по [официальной инструкции](https://goharbor.io/docs/2.12.0/install-config/).

### Использование

Registry работает по HTTP — на каждом docker-хосте-клиенте разреши insecure-registry и перезапусти docker:

```json
// /etc/docker/daemon.json (или Docker Desktop → Settings → Docker Engine)
{ "insecure-registries": ["<IP-сервера>:5000"] }
```

Сборка и хранение своего образа:

```bash
docker build -t myapp .
docker tag myapp <IP-сервера>:5000/myapp:latest
docker push <IP-сервера>:5000/myapp:latest

docker pull <IP-сервера>:5000/myapp:latest
curl http://<IP-сервера>:5000/v2/_catalog    # что лежит в registry
curl http://<IP-сервера>:5000/v2/myapp/tags/list
```

На сервере-хосте это уже настроено не будет автоматически — добавь `"insecure-registries": ["localhost:5000"]` в daemon.json и там, если хочешь push/pull с самого хоста.

⚠️ Без аутентификации — только доверенная LAN. Включается htpasswd-переменными `REGISTRY_AUTH*` при необходимости.

## Vaultwarden (хранение паролей)

Bitwarden-совместимый сервер (`vaultwarden/server`; у linuxserver.io такого образа нет), порт `8222`, база sqlite + вложения в `folders/vaultwarden/config`.

### Подключение клиентов

В каждом клиенте Bitwarden перед входом укажи self-hosted сервер `http://<IP-сервера>:8222`:

- **Desktop / мобильные приложения:** Настройки аккаунта → «Сервер» → Self-hosted → URL сервера `http://<IP-сервера>:8222` → зарегистрируйся (Создать учётную запись).
- **Расширение браузера:** значок шестерёнки → Self-hosted → тот же URL.
- ⚠️ **Web-vault в браузере требует HTTPS** (Web Crypto API работает только в secure context) — по HTTP из LAN пользуйся приложениями/расширением. Понадобится web-vault — ставь reverse-proxy с TLS.

### После регистрации всех членов семьи

Запрети новые регистрации: в `.env` → `SIGNUPS_ALLOWED=false` → `make up-vaultwarden`.

### Админ-панель и бэкап

- `/admin` доступен только если задан `ADMIN_TOKEN` в `.env` (argon2-хэш: `docker run --rm -it vaultwarden/server /vaultwarden hash`).
- ⚠️ **Бэкап обязателен**: потеря `folders/vaultwarden/config` = потеря всех паролей. Клиенты Bitwarden держат зашифрованную копию, пока устройство живо — но полагаться только на это нельзя. Хотя бы раз скопируй `folders/vaultwarden` на другой носитель.

## Ace Stream Engine (p2p-стриминг)

Движок **3.2.11** (последняя версия), собирается из базового `ubuntu:22.04` + официальный тарбл `download.acestream.media` (см. `services/acestream/Dockerfile`; база 22.04 обязательна — движок бинарно привязан к python 3.10). Первый `make up-acestream` собирает ~5 минут.

### Использование

- **Встроенный web-плеер:** `http://<IP-сервера>:6878/webui/player/` — вставляешь `acestream://`-ссылку или content-id, играется прямо в браузере.
- **HTTP API (VLC/mplayers):** `http://<IP-сервера>:6878/ace/getstream?id=<content-id>` — отдает прямой поток (hls: `/ace/getstream/…?format=hls`).
- Проверка живости: `curl 'http://<IP>:6878/webui/api/service?method=get_version'` (он же — healthcheck в compose).
- Кэш и настройки — `folders/acestream/` (переживают рестарт).

Обновление версии: поменять `ACESTREAM_URL` в `services/acestream/Dockerfile` на свежий тарбл с [download.acestream.media/linux](https://download.acestream.media/linux/) → `make build-acestream && make up-acestream`.

## Ace Stream Proxy (мультиэкранный просмотр)

Сервис поверх движка (собирается из github: [acestream-proxy](https://github.com/BagmanovIlnar/acestream-proxy)) — прокси со **встроенным веб-интерфейсом** (отдельный web-ui на :8086 удалён, интерфейс объединён с прокси):

- `service_acestream_proxy` (:8085) — шаринг сессий движка (N устройств на одной трансляции = 1 сессия), TS/HLS-раздача для VLC/ТВ, транскод в h264+aac для браузера, плейлист `http://<IP>:8085/playlist.m3u`, REST API + Swagger: `http://<IP>:8085/swagger-ui`.
- Веб-интерфейс: `http://<IP>:8085/` — список каналов, активные стримы, плеер в браузере (same-origin, без отдельного nginx).

Связь: `proxy → http://service_acestream:6878` (ACESTREAM_URI) — по имени сервиса в общей сети compose.

```bash
make up-acestream        # запуск связки: движок + Proxy с веб-интерфейсом (первый — сборка)
```

**Плейлист каналов**: не настроен — каналы запускаются вручную (content-id / `acestream://`-ссылка в Web UI). Понадобится список каналов — верни одну строку в environment сервиса: `ACESTREAM_PLAYLIST_URL=file:///data/playlist.m3u` (+ том `./folders/acestream:/data:ro`) или url провайдера `http(s)://...`.

**Обновление из браузера:** вкладка «Обновление» — «Проверить обновления», «Обновить»; при открытии страницы сервис сам сверяет сборку с последним релизом GitHub и, если он новее, показывает уведомление справа вверху. «Обновить» скачивает бинарник релиза, сверяет sha256, подменяет файл и перезапускает контейнер (`restart: always`) — идущие трансляции при этом остановятся. Входа у сервиса нет, поэтому обновить может любой, кто открыл страницу (запрос с чужого сайта отклоняется). Первый раз — как раньше: `make build-acestream && make up-acestream`, дальше — кнопкой. Устройства, открывавшие старый интерфейс, после пересборки достаточно перезагрузить страницу: страница велит браузеру забыть кэш старых скриптов (`Clear-Site-Data`), жёсткая перезагрузка не нужна.

## MeTube (загрузка видео)

Web-UI для yt-dlp (`alexta69/metube`), порт `8081`. Вставляешь ссылку с YouTube/[сотен сайтов](https://github.com/yt-dlp/yt-dlp/blob/master/supportedsites.md) — видео качается **сразу в общую медиатеку** `folders/media/youtube`.

Чтобы видео появились в Jellyfin: Dashboard → Libraries → добавить библиотеку `/media/youtube` с типом контента **Home Videos** (заодно в Plex — `/media/youtube`). Дальше новые загрузки подхватываются автоматическим сканом, ничего вручную.

Basic-авторизация (если в LAN есть посторонние): раскомментируй `USER`/`PASS` в docker-compose.yml → `make up-metube`.

## HLS-DL (загрузчик видео с входом через домен)

Файлы также доступны по SMB: `\\<IP-сервера>\hls` (каталоги по логинам пользователей hls_dl).

Web-UI ([BagmanovIlnar/hls_dl](https://github.com/BagmanovIlnar/hls_dl), сборка из github), порт `8087`. Качает HLS/m3u8-потоки, видео с сайтов со «сложными» плеерами (headless chromium выуживает прямые ссылки) и YouTube (yt-dlp). Внутри — файловый менеджер (файлы в «Загрузках» — постранично, 60 плиток на страницу; у видео плитка — кадр из середины файла, свой для каждого), загрузка файлов и WebDAV (`http://<IP>:8087/dav/`).

**Вход — доменной учёткой:** `AUTH_MODE=ad`, сервер делает LDAP-bind к `service_samba_addc:389`. Логин — в любом виде, как и в LDAP Manager: просто `ivan`, UPN `ivan@home.arpa`, `HOME\ivan` или полный DN `CN=ivan,CN=Users,DC=home,DC=arpa` (голому имени сервис сам добавляет `@HOME.ARPA`); пароль доменный, регистр важен. При ошибке форма показывает одно «Неверный логин или пароль» и на неверный пароль, и на неверный вид логина. Кэш успешной проверки ~10 минут, дальше сессия на неделю. В этом режиме админ-панели «Пользователи» нет — состав юзеров задаёт AD; **администраторы — члены группы «Domain Admins»** (env `ADMIN_GROUP`): видят все загрузки, Настройки и «Обновление». Каждому остальному доменному юзеру при входе создаётся свой каталог `downloads/<логин>` (для DN — по значению CN), чужие не видны. Состав группы читается при входе и кэшируется те же ~10 минут: добавил пользователя в группу — перезайди.

Сервис подключён к `network_service` (сеть AD DC) — именно оттуда доступ к LDAP; загрузки хранятся в `folders/hls_dl/downloads` (отдельно от медиатеки; при желании смонтируй в `folders/media/youtube` — появятся в Jellyfin).

**Обновление из браузера:** Настройки → «Обновление» (ссылка на репозиторий GitHub, «Проверить обновления», «Обновить») — только администраторам, остальным блока нет. При первом входе за заход админ видит уведомление справа вверху, если на GitHub есть релиз новее. «Обновить» скачивает бинарник, сверяет sha256, подменяет файл и перезапускает контейнер (`restart: always`) — скачиванные файлы и настройки в `folders/hls_dl/` не трогаются, очередь в интерфейсе при этом очищается. Пока сервис перезапускается, в уведомлении идёт отсчёт секунд; когда отвечает уже новая сборка, страница перезагружается сама и показывает «✓ Обновление завершено — установлена сборка от …» (закрывается ✕). Репозиторий обновления зашит в бинарник, полем его не поменять — иначе любой администратор загрузчика смог бы поставить на сервер чужой бинарник. Первый раз — `make build-hlsdl && make up-hlsdl`, дальше — кнопкой.

## LDAP Manager (управление каталогом AD через браузер)

Web-UI ([BagmanovIlnar/ldap_manager](https://github.com/BagmanovIlnar/ldap_manager), сборка из github), порт `8088` + Swagger на `:8088/swagger-ui`. Дерево каталога, просмотр/правка записей, создание/удаление, группы (с составом и типами AD security/distribution), переименование и перемещение записей, смена паролей (в AD — по шифрованному каналу `ldaps:636`) — всё, что умеет LDAP, без RSAT и командной строки.

**Вход — доменной учёткой:** pass-through — сервис делает bind к `service_samba_addc:389` с введёнными данными, ничего не хранит. Поле логина — UPN или полный DN: **`administrator@home.arpa`** (или `CN=Administrator,CN=Users,DC=home,DC=arpa`); голое `administrator` не резолвится. **Первый вход — паролем `AD_ADMIN_PASSWORD` из `.env`**: при старте DC пароль Administrator сбрасывается к `.env` автоматически (источник правды — меняй пароль там + рестарт DC). Права — ровно те, что домен даёт учётке. Сервис в `network_service` (сеть AD DC), корневой DN — `AD_BASE_DN` из `.env`.

⚠ Пользователи, созданные через UI, получают запись в AD и пароль (поле «Пароль» в форме), но **без домашнего каталога** на файловом сервере — для каталога и шары `\<IP>\<логин>` (внутри — `torrents\` и `hls\` со своими загрузками) используй `make user-add`.

⚠ После смены пароля **предыдущий** пароль продолжает приниматься доменом до следующей смены (задел на репликацию, так ведёт себя любой AD). Нужно сразу перекрыть доступ — жми «Блокировать» в списке пользователей.

**Обновление из браузера:** пункт меню «Обновление» — при первом входе за заход проверяет последний релиз на GitHub и, если он новее, показывает уведомление справа вверху с кнопкой «Обновить». Она скачивает бинарник релиза, сверяет sha256, подменяет свой файл и перезапускает контейнер (`restart: always`); данных у сервиса нет, терять нечего. Только для членов группы «Domain Admins». Первый раз — как раньше: `make build-ldapmanager && make up-ldapmanager`, дальше — кнопкой (интерфейс у обоих сервисов внутри бинарника — обновляется вместе с ним).

### Дерево каталога: что создано по умолчанию и где что создавать

Домен — это база в виде дерева. Корень — `DC=home,DC=arpa` (сам домен home.arpa). Ветки (`CN=…`, `OU=…`) — «папки», внутри — записи: учётки, группы, компьютеры, настройки. Когда домен создаётся, контроллер сам заводит служебные ветки — они повторяют устройство Windows Active Directory, и без них домен не работает. В LDAP Manager всё это видно на вкладке «Дерево».

**Короткое правило:** всё своё (пользователи, группы) создаём в **`CN=Users`**. Компьютеры попадают в `CN=Computers` сами при вводе в домен. Остальные ветки — служебные: **не удалять, не переименовывать, не перемещать**.

#### Ветки, с которыми работаешь

| Ветка | Что там | Что делать |
|---|---|---|
| `CN=Users` | Пользователи и группы домена. Встроенные: `Administrator`, `Guest`, `krbtgt` и группы `Domain Admins`, `Domain Users`, `Schema Admins`… Сюда же попадает всё созданное через `make user-add`, «+ Пользователь» и «+ Группа» | **Здесь создаём пользователей и группы.** Встроенные записи не удалять |
| `CN=Builtin` | 21 встроенная группа (`Administrators`, `Users`, `Guests`, `Backup Operators`…) — системные права: кто администратор, кто обычный пользователь | Своих групп здесь не создавать, встроенные не менять |
| `OU=Domain Controllers` | Контроллеры домена; сейчас один — `DC1`, то есть сам сервер | Не трогать |
| `CN=Computers` | Компьютеры, введённые в домен. Сейчас пусто | Вручную ничего не создавать — попадёт само |

#### Служебные ветки (созданы автоматически, в работе не участвуют)

| Ветка | За что отвечает |
|---|---|
| `CN=System` | Настройки домена, самая большая служебная ветка. Внутри (см. ниже) |
| `CN=System` → `CN=Policies` | Политика домена: `Default Domain Policy` (в т.ч. требования к паролям) и её файлы в `Domain System Volume` |
| `CN=System` → `CN=MicrosoftDNS` | `RootDNSServers` — 13 корневых DNS-серверов интернета, подсказка для встроенного DNS |
| `CN=System` → `CN=DomainUpdates` → `CN=Operations` | ≈90 записей — журнал «операций обновления домена» из Windows. Совместимость, не используется |
| `CN=System` → `CN=RpcServices` → `CN=ypServ30` | ≈50 записей — карты `passwd`, `group`, `hosts`… для старых Unix-систем (NIS). Совместимость, не используется |
| `CN=System` → `CN=IP Security` | 21 запись — шаблоны политик IPsec из Windows. Не используется |
| `CN=System` → `RID Manager$` | Выдаёт номера новым учёткам и группам (из номера собирается SID — неизменяемый идентификатор записи) |
| `CN=System` → `AdminSDHolder` | Шаблон прав, который домен применяет к учёткам администраторов |
| `CN=System` → `File Replication Service`, `DFSR-GlobalSettings`, `Topology` | Обмен между несколькими контроллерами. Пока контроллер один — молчит |
| `CN=System` → `Password Settings Container` | Отдельные политики паролей для отдельных групп. Пусто |
| `CN=System` → `WMIPolicy`, `WinsockServices`, `FileLinks` и др. | Прочие ветки совместимости с Windows. Не используются |
| `CN=ForeignSecurityPrincipals` | Заглушки для «внешних» идентификаторов: `S-1-5-11` (все авторизованные), `S-1-5-17` (система)… |
| `CN=Keys`, `CN=Infrastructure`, `CN=LostAndFound`, `CN=TPM Devices`, `CN=NTDS Quotas`, `CN=Managed Service Accounts`, `CN=Program Data` | Стандартные «системные папки» AD; Samba создаёт их для совместимости, внутри пусто |

Чего в дереве **нет**, хотя оно есть в домене: записей DNS-зоны `home.arpa` (лежат в отдельных разделах `DomainDnsZones` / `ForestDnsZones`), схемы (описания типов записей) и `CN=Configuration` (настройки леса) — LDAP Manager показывает только ветку `DC=home,DC=arpa`.

#### Что и куда создавать

| Нужно | Где | Как |
|---|---|---|
| Пользователь | `CN=Users` | **«+ Пользователь» в LDAP Manager** — учётка и пароль (поле «Пароль»). Если нужен домашний каталог с личной шарой `\\<IP>\<логин>` на файловом сервере — `make user-add U=логин P='пароль'` (каталог через UI не появится) |
| Группа | `CN=Users` | «+ Группа» на вкладке «Группы» (или `docker exec service_samba_addc samba-tool group add имя`). Участники добавляются в карточке группы |
| Пароль | — | В карточке пользователя → «🔑 Пароль…» (или правой кнопкой в дереве → «Изменить пароль»), либо `make user-pass U=логин P='пароль'`. Требования: не меньше 7 знаков, 3 из 4 типов символов (строчные, заглавные, цифры, знаки). Administrator/Guest/krbtgt — только через `.env` и `make` |
| Компьютер | `CN=Computers` | Сам, при вводе в домен (`HOME\логин`, пароль пользователя) |
| Папка для порядка (`OU=…`) | где угодно под корнем | По желанию: в дереве правой кнопкой по ветке → «Добавить под-запись» (по пустому месту — в корень), в форме DN `OU=имя,DC=home,DC=arpa` и `objectClass` = `organizationalUnit`. Записи переносятся кнопкой «Имя / папка…» в карточке записи. `make user-add` всегда создаёт в `CN=Users` |

Искать записи удобнее не в дереве, а на вкладках «Пользователи» и «Группы»: там все записи каталога одним списком, независимо от того в какой папке они лежат — все, включая служебные `Guest` и `krbtgt`.

## Torrent Service (второй торрент-клиент, вход через домен)

Web-UI ([BagmanovIlnar/TorrentService](https://github.com/BagmanovIlnar/TorrentService), движок librqbit), порт `8280`, peer-порт `6882` (8080/6881 заняты qBittorrent). Говорит по API qBittorrent v2 — в Radarr/Sonarr/Lidarr подключается как Download Client (host `service_torrent_service`, port 8280). Вход — доменной учёткой (LDAP-bind к `service_samba_addc:389`, `AUTH_MODE=ad`); админы — `ADMINS` в `.env`. Загрузки — `folders/torrent_service/downloads` (отдельно от `/downloads` qBittorrent; чтобы *arr импортировали, смонтируй этот каталог в *arr тем же путём). Подробности, Kerberos SSO (keytab в `folders/torrent_service/keytab`) — в README репозитория.

Файлы также доступны по SMB: `\\<IP-сервера>\torrent` — как в «Файлах» сервиса: `downloads/` (свои, rw) и `shared/` (общая раздача, rw; см. «Управление и пользователи»). Сборка прямо из github (как HLS-DL и LDAP Manager), в репозитории home_server исходников нет. Запуск: `make up-torrent` (первая сборка ~8 мин). Ничего в `.env` задавать не обязательно: вход — доменом, ключ сессий сервис генерирует сам и хранит в `folders/torrent_service/state`; при желании `ADMINS=<доменные логины через запятую>`.

**DNS = `service_dns` (172.28.0.54), как у qBittorrent и HLS-DL.** Образ собирается на glibc, но кнопка «Обновить» в вебе подменяет бинарник статическим musl-ассетом CI, а musl целиком падает на REFUSED/SERVFAIL AAAA роутера — без этого трекеры «Host not found», обновление «GitHub недоступен». Сервис в обеих сетях: `default` (чтобы *arr видели его по имени) и `network_service` (DC + service_dns).

### Замена qBittorrent на Torrent Service

qBittorrent выводится из строя после переноса всех раздач:

1. В Torrent Service (шапка ⇩ qBittorrent): WebUI `http://192.168.1.37:8080`, логин/пароль qBittorrent, пути пустые, «Категории → папки» снять → Импортировать. Данных нет в загрузках — скопируются из папки qBittorrent (`/qbittorrent`, read-only), есть — останутся на месте; хэши перепроверяются без скачивания. В итоге «Пропущено: 0» (иначе — разобрать список).
2. Дождаться конца проверки, затем `make remove-qbittorrent`: контейнер, образ, config и загрузки qBittorrent удаляются, compose правится сам (блок удалён, *arr переключены на `folders/torrent_service/downloads`) — проверить `git diff` и закоммитить.
3. В Radarr/Sonarr/Lidarr: Settings → Download Clients → qBittorrent → Host `service_torrent_service`, Port `8280`, логин/пароль Torrent Service → `make up-media`.

## SearXNG (приватный поиск)

Метапоисковик (`searxng/searxng`), порт `8888` — агрегирует Google/Bing/DuckDuckGo и др., без трекинга и рекламы. Просто открой `http://<IP-сервера>:8888` и укажи адрес как поисковую систему в браузере (открой `:8888/preferences` → «Ваш браузер» — там готовые ссылки-подсказки).

- Настройки: `folders/searxng/settings.yml` (создаётся автоматически при первом старте, включая секретный ключ — каталог уже не переноси с чужими ключами между инсталляциями).
- В `.env` можно задать `SEARXNG_BASE_URL=http://<IP-сервера>:8888/` — чтобы ссылки «поделиться» были правильными.

## Portainer (управление Docker через браузер)

`portainer/portainer-ce`, порт `9443` (**https** с самоподписанным сертификатом — браузер предупредит, это нормально). Данные и учётки — `folders/portainer/`.

Первый вход: `https://<IP-сервера>:9443` → создать администратора. ⚠️ У Portainer есть таймаут: если не создать админа в течение ~10 минут после старта, контейнер уходит в protected — перезапусти: `make down-portainer && make up-portainer`.

Дальше: Get Started → локальное окружение (local) — контейнеры/образы/тома/сети/логи/консоли всего стека в браузере. По сути это GUI поверх того же docker compose, стеки в `docker-compose.yml` оно не заменяет.

## Watchtower (автообновление образов)

Готовые образы media-стека и Plex обновляются сами: ежедневно в **05:00** Watchtower тянет свежий тег и, если он изменился, пересоздаёт контейнер (настройки в `folders/` не трогаются). На это время раздачи и воспроизведение прерываются — поэтому время ночное.

- Что обновляется: qBittorrent, Radarr, Sonarr, Lidarr, Bazarr, Jellyfin, Plex — список в `command:` сервиса `service_watchtower` (добавить сервис — дописать имя).
- Что нет: свои сборки из git (HLS-DL, LDAP Manager, Ace Stream, Telegram-прокси) — их пересобирают `make build-*`; остальные готовые образы — вручную `docker compose pull <сервис>`.
- Не смог скачать (например, lscr.io недоступен) — пишет ошибку в лог и пробует на следующий день, контейнер не трогает: `docker compose logs service_watchtower`.
- Сам себя не обновляет: `make build-watchtower && make up-watchtower` (версия закреплена в compose; оригинал `containrrr/watchtower` архивирован, образ — его продолжение `nickfedor/watchtower`).

## Brave (браузер на сервере)

`lscr.io/linuxserver/brave`, порт `3001` (**https** с самоподписанным сертификатом — браузер предупредит: «Дополнительно → Продолжить»; https обязателен, без него в трансляции нет звука и видео). Открывается из браузера любого устройства — телефон, планшет, приставка: на экране окно Brave с сервера, профиль один на всех.

- Профиль (закладки, пароли, сессии, расширения) — `folders/brave/`, переживает пересоздание контейнера.
- Входа **нет**: браузер доступен любому в LAN, через него видна вся сеть. Нужен пароль — раскомментируй пару `CUSTOM_USER`/`PASSWORD` в compose и `make up-brave`.
- Управление: `make up-brave` / `down-brave` / `remove-brave` (удаляет и профиль). Обновление образа — `make build` (Watchtower его не трогает).

## Telegram-прокси (tg-ws-proxy)

[FlowSeal/tg-ws-proxy](https://github.com/FlowSeal/tg-ws-proxy) — MTProto-прокси (WebSocket), чтобы Telegram работал в домашней сети. Образ собирается из GitHub при первом `make up-tg` (пин тега в docker-compose.yml).

### Настройка (разовая)

1. В `.env` задай фиксированный секрет (иначе при каждом пересоздании контейнера генерируется новый — придётся заново настраивать клиентов):
   ```bash
   openssl rand -hex 16   # результат — в .env: TG_WS_PROXY_SECRET=...
   make up-tg
   ```
2. Получи ссылку подключения:
   ```bash
   docker compose logs service_tg_ws_proxy | grep 'tg://proxy'
   ```
3. Telegram-клиенты (Desktop / мобильные из LAN): Настройки → Продвинутые → Тип подключения → Прокси → добавить вручную:
   - **Тип:** MTProto
   - **Сервер:** `<IP-сервера>`
   - **Порт:** `1443`
   - **Secret:** значение `TG_WS_PROXY_SECRET` из `.env`

   (на мобильных достаточно открыть `tg://proxy?...` из логов по ссылке с сервера). Telegram Desktop также поддерживает импорт такой ссылки через «Импорт по ссылке».

## Решение проблем

### make up падает: «address already in use» на порту 53

Причина: DNS-заглушка systemd-resolved занимает порт 53 (слушает 127.0.0.53 и 127.0.0.54). Docker биндит 0.0.0.0:53, а wildcard-бинд конфликтует с любым занятым адресом на этом порту, даже loopback-адресом. Диагностика:

```bash
sudo ss -tlnp | grep ':53 '    # systemd-resolve = тот самый случай
```

**Лечение (один раз на хосте):**

```bash
# 1. Отключаем DNS-заглушку (падают оба слушателя .53 и .54)
sudo mkdir -p /etc/systemd/resolved.conf.d
printf '[Resolve]\nDNSStubListener=no\n' | sudo tee /etc/systemd/resolved.conf.d/no-stub.conf

# 2. Хост должен резолвить мимо заглушки — переключаем resolv.conf на реальные upstream-DNS
sudo ln -sf /run/systemd/resolve/resolv.conf /etc/resolv.conf

# 3. Перезапуск и проверка
sudo systemctl restart systemd-resolved
ss -tlnp | grep ':53 '    # должно быть пусто
make up
```

Если после этого хост не резолвит имена (в `/run/systemd/resolve/resolv.conf` нет серверов при статической конфигурации):

```bash
sudo rm /etc/resolv.conf
echo "nameserver 192.168.1.1" | sudo tee /etc/resolv.conf    # IP твоего роутера
```

**Другие случаи занятого порта 53:**
- `dnsmasq` — `sudo systemctl disable --now dnsmasq`
- libvirt (если виртуалки не нужны) — `sudo virsh net-destroy default && sudo virsh net-autostart --disable default`
- AdGuard Home / Pi-hole / bind9 — НЕ отключать вслепую: они раздают DNS сети; вместо этого настроить форвард зоны `home.arpa` на IP сервера

### Прочее

| Симптом | Лечение |
|---|---|
| `make up`: «нет .env» | `make env` + пропиши пароли в `.env` (шаблон `.env.example`) |
| provisioning падает: `PASSWORD_POLICIES` | пароль сложнее: 3 класса символов из 4, от 7 символов |
| «address already in use» на 445 | на хосте другой SMB-сервер (samba/nas) — остановить его |
| Windows: «домен не найден» | в DHCP роутера указать DNS = IP сервера (SRV-записи) |

## Подключение клиентов

**Обязательно:** клиенты должны использовать DNS домена — в роутере (DHCP) укажи DNS = IP этого сервера (порт 53).

- **Windows 10/11 Pro/Enterprise:** Параметры → Учётные записи → Доступ к уч. записи места работы → Подключить → `home.arpa`, логин `HOME\administrator`. *(Windows Home в домен не входит.)*
- **macOS:** Утилита каталогов → Active Directory → домен `HOME.ARPA` → Bind → `administrator`.
- **Linux (SSSD):** `apt install realmd sssd oddjob-mkhomedir adcli && realm join home.arpa -U administrator` (в `/etc/resolv.conf` DNS сервера).

## Ограничения (осознанные решения)

- **Порт 445 занят файловым сервером**, DC его не публикует → Windows-клиенты не получают GPO/SYSVOL (групповые политики). Вход в домен, логин, аутентификация — работают. Если нужны GPO — переноси шары на DC.
- **Порт 53 на хосте** должен быть свободен (конфликт с dnsmasq/AdGuard/Pi-hole, systemd-resolved обычно не мешает).
- Все сервисы вне Samba (Plex, Jellyfin, qBittorrent, *arr, Vaultwarden, registry, Telegram-прокси, Ace Stream, MeTube, SearXNG) **не интегрируются с AD** — у них свои локальные аккаунты или их нет. Исключения — HLS-DL и LDAP Manager: вход доменными учётками (LDAP-bind к DC).
- Машина-аккаунт файлового сервера пересоздаётся при `docker compose down/up` (автоматически, штатно).
- **Бэкапить**: `folders/samba_addc/` (домен) и `folders/vaultwarden/` (все пароли) — потеря безвозвратна.

## Помощь ИИ-агентам

Контекст проекта для ИИ (Cursor, Claude, Codex, Kilo): `memory-bank/`, вход — `AGENTS.md`.

Полезное: [Plex: «не авторизован, нет доступа к серверу»](https://itmemo.su/page/ne-avtorizovan-u-vas-net-dostupa-k-etomu-serveru)
