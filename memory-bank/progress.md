# Progress: Home Server

## What Works
- ✅ **Развёртывание с нуля проверено на сервере (2026-12-13): полный стек** — после полной очистки сервера `make up` поднял все 20 сервисов (~45 мин), домен спровиженен, NAS ввёлся в домен, все порты отвечают, e2e-тест LDAP Manager зелёный. Ранее (2026-12-12) проверялось на подмножестве из 6 сервисов: чистая Ubuntu 26.04 → clone в ~/home_server → .env → `docker compose up -d --build` для DC + hls_dl + ldap_manager + acestream(+proxy+web) — всё поднялось, домен спровиженен, LDAP-bind по .env-паролю работает с LAN (подробности в activeContext)
- ✅ **Samba AD DC** (service_samba_addc): новый сервис — домен-контроллер (DNS+Kerberos+LDAP+GC), provisioning при первом старте, база персистентна в folders/samba_addc/, healthcheck через SRV-запрос; ФИЗИЧЕСКИ НЕ РАЗВЁРНУТ на сервере — код написан, ждёт docker compose up
- ✅ **Файловый сервер в домене** (service_samba_folder): РАЗВЁРНУТ, введён в домен; в образ добавлен `libnss-winbind` (в 26.04 без него доменные юзеры не видны системе → домашние каталоги оставались root; fix e4d06e2), автосинк домашних каталогов проверен на живом домене (создание testq:domain users 0700 за ~60 с, архивация в .deleted после удаления); шары home_share + [homes] для доменных юзеров; АВТОСИНК домашних каталогов с AD (home_sync.sh): создание при появлении юзера, архивация в .deleted при удалении
- ✅ **Управление (Makefile)**: user-add/user-del/user-pass/users + env/up/down/logs/ps (заменили bash/*.sh)
- ~~✅ Управление пользователями: `bash/add_user.sh` (useradd + smbpasswd + каталог с правами 775), `bash/del_user.sh`~~ → заменено на доменные учётки через samba-tool
- ~~✅ **Transmission** (linuxserver): web-UI на 9091 без авторизации, peer-порт 51413, watch-папка~~ → ЗАМЕНЁН на qBittorrent
- ✅ **Media-стек** (linuxserver): qBittorrent (8080, peer 6881) + Radarr (7878) + Sonarr (8989) + Lidarr (8686) + Jellyfin (8096); связь через общие тома /downloads и /media + default-сеть compose; код написан, ждёт docker compose up
- ✅ **Portainer** service_portainer (9443, web-UI Docker, docker.sock): ждёт docker compose up
- ✅ **MeTube** service_metube (8081, yt-dlp web-UI, загрузки сразу в folders/media/youtube → Jellyfin/Plex) и **SearXNG** service_searxng (8888, метапоисковик): ждут docker compose up
- ✅ **Bazarr** service_bazarr (6767, субтитры): в группе MEDIA, ждёт docker compose up
- ✅ **Ace Stream Engine** service_acestream: 3.2.11, сборка из ubuntu:22.04 + официальный тарбл, порт 6878 (HTTP API/web-плеер); ждёт docker compose up
- ✅ **folders/ на большом диске (2026-12-16, a3136ab, запушено и выполнено на сервере: `folders → /mnt/disk1/home_server`):** `make folders-link BIG=/путь` — стек стоп, `folders/` копируется на большой диск и заменяется symlink (compose монтирует через ссылку), заглушкам `.gitignore` — `skip-worktree` (git не ходит по symlink к отслеживаемым файлам), ссылка скрыта `.gitignore`; старт только работавших сервисов (фикс после падения на отсутствующем контейнере service_acestream — локально, не закоммичен). Отмена — `make folders-unlink` (возвращает данные в каталог, копия на диске остаётся). Защита «диск не смонтирован» по `df -P`. Диск — ext4/xfs.
- ✅ **Ace Stream Proxy** service_acestream_proxy (:8085, шаринг сессий движка, HLS/TS, транскод, Swagger + **встроенный веб-интерфейс** `http://<IP>:8085/`); сборка из github BagmanovIlnar/acestream-proxy, управление через make *-acestream (движок + proxy разом); движок — по имени сервиса (ACESTREAM_URI=service_acestream), работает на сервере. ~~service_acestream_web (:8086, nginx-интерфейс)~~ — удалён 2026-12-16: веб-интерфейс объединён с прокси. **Вид как в hls_dl (2026-12-16, acestream-proxy 3486bcb, локально — ждёт git push):** тёмная тема, сайдбар с меню вместо шапки с «пилюлями», плоские кнопки/поля/карточки; состояние движка — внизу сайдбара; проверено скриншотами headless-Brave с моком API; на сервере пока прежний образ
- ✅ **Vaultwarden** service_vaultwarden (порт 8222, sqlite в folders/vaultwarden/config): Bitwarden-совместимый сервер паролей; клиенты по HTTP, web-vault требует HTTPS; ждёт docker compose up
- ✅ **Docker Registry** service_registry (registry:2, порт 5000): хранилище собственных образов, без аутентификации (доверенная LAN); вместо Harbor (overkill). Ждёт docker compose up
- ✅ **Telegram-прокси** service_tg_ws_proxy (FlowSeal/tg-ws-proxy v1.11.4, MTProto/WS, порт 1443): сборка из GitHub-контекста, секрет в .env; ждёт docker compose up
- ✅ **HLS-DL** service_hls_dl (порт 8087, сборка из github BagmanovIlnar/hls_dl): загрузчик видео HLS/m3u8 + headless-chromium для «сложных» плееров + yt-dlp; **вход доменными учётками** (AUTH_MODE=ad, LDAP-bind к service_samba_addc:389 из network_service); логин в любом виде — `ilnar`, `ilnar@home.arpa`, `HOME\ilnar`, полный DN (commit hls_dl 09653f8, на сервере развёрнут); fMP4-HLS + формат MP4 больше не даёт ложную «ошибку» (7542837); в Загрузках кнопка ✎ «переименовать» (86ba12c, тот же /api/move); кнопки плитки единым видом (.ghost для <a>), перенос по ширине (6db4726); персональные каталоги downloads/<логин>, WebDAV /dav; загрузки в folders/hls_dl; ⚠️ EXT-X-BYTERANGE-плейлисты не поддерживаются (не исправлено)
- ✅ **LDAP Manager** service_ldap_manager (порт 8088, сборка из github BagmanovIlnar/ldap_manager): web-менеджер каталога AD — дерево, правка записей, группы, смена паролей; **вход доменными учётками** (pass-through bind к service_samba_addc:389, в форме — полный DN вида CN=Administrator,CN=Users,DC=home,DC=arpa), без состояния — томов/данных нет; **развёрнут на сервере, работает** (192.168.1.37:8088); strong-auth-фикс проверен снаружи (LDAP 8 ушёл)
- ✅ **LDAP Manager UI (2026-12-13, v=23, всё запушено на GitHub и собрано на сервере из GitHub):** вкладка «Пользователи» (все user каталога, блокировка, + Пользователь), «Группы» (+ Группа), «Дерево» первым и по умолчанию, «+» — блок с условием отображения (тип + подстрока имени), переименование/перемещение, модальные окна ошибок; системные учётки защищены; полный прогон e2e на живом домене OK; пароль в AD задаётся из программы (unicodePwd по ldaps); в README описано дерево каталога AD и где что создавать
- ✅ **LDAP Manager: создание пользователя с паролем — одна операция (2026-12-16, ldap_manager 205db01, v=24, локально — ждёт git push; на сервере развёрнуто):** слабый пароль AD больше не оставляет учётку без пароля — `POST /api/entry {dn, attrs, password}` сам ставит `unicodePwd` в `add` по ldaps (иначе `userPassword`), при отказе «Запись не создана. LDAP 19: …», диалог остаётся открытым. Проверено API-скриптом и e2e в headless-Brave на живом DC.
- ✅ **LDAP Manager: вид как в hls_dl (2026-12-16, ldap_manager 1d51fe4, v=25, локально — ждёт git push):** тёмная тема, сайдбар с брендом и меню вместо шапки с вкладками, экран входа и диалоги в стиле hls_dl (`.lcard`/`.mbox`); менялись только `base.css` (CSS-переменные), каркас `index.html` и `wc-login.js`, компоненты без изменений. Проверено скриншотами headless-Brave с моком API; на сервере пока старый образ.
- ✅ **Plex** (linuxserver): порт 32400, библиотека/фильмы/сериалы в `folders/plex_media_server/`, активирован (PLEX_CLAIM больше не нужен)
- ✅ Все сервисы с `restart: always`, данные персистятся в `folders/`
- ✅ README со ссылкой на решение проблемы авторизации Plex

## What's Left to Build / потенциальные задачи
- ⬜ Развёртывание AD на сервере (.env, up, DNS роутера на сервер, пересоздание юзеров, join клиентов Win/Mac/Linux)
- ⬜ Проверка ограничений: GPO/SYSVOL с Windows недоступны (нет 445 у DC) — подтвердить, что для семьи это не критично
- ⬜ Решение по ace_stream: образ не собирается (в Dockerfile отсутствуют `search.py`, `setup.cfg`, `default.conf`, `nginx.conf`), сервис закомментирован
- ⬜ Решение по FTP (vsftpd): полностью готов (Dockerfile, run.sh, vsftpd.conf), но закомментирован в compose; помечен как service_ftp1
- ⬜ Бэкапы конфигураций и библиотек Plex
- ⬜ Безопасность: пароль Transmission, firewall-правила

## Known Issues and Limitations
- ⚠️ AD DC не публикует порт 445 (его занимает файловый сервер): Windows-клиенты не получают GPO/SYSVOL; вход/логин/аутентификация работают
- ⚠️ Порт 53 хоста должен быть свободен для DC DNS (конфликт с dnsmasq/AdGuard/Pi-hole)
- ⚠️ Локальные юзеры старого standalone-samba НЕ мигрировали в AD — пересоздать через make user-add
- ⚠️ Windows Home в домен не входит (нужна Pro/Enterprise); Plex/Transmission AD не поддерживают
- ⚠️ Plex: после remove-plex — повторная привязка к plex.tv (PLEX_CLAIM) и пересоздание библиотек; для удалённого доступа нужен проброс 32400 на роутере; образ :latest (непиненный)
- ⚠️ Transmission web-UI без аутентификации — безопасно только в доверенной LAN
- ⚠️ Лишние/мёртвые файлы: Dockerfile+run.sh для plex и transmission не используются (compose берёт linuxserver-образы); старая закомментированная секция в ace-stream Dockerfile
- ⚠️ Общая шара `home_share` с `guest ok = yes` и масками 0777 — любой в LAN может писать/читать
- ⚠️ `.idea/` частично в git (в .gitignore только верхоуровневая запись, история коммитила)

## Evolution of Project Decisions
- 2024+: добавлен Samba AD DC для единой аутентификации Linux/Windows/macOS; файловый сервер стал member домена; локальные юзеры smbpasswd заменены на samba-tool
- Сначала подход «всё собираем сами из ubuntu:22.04» (Dockerfile'ы для samba, ftp, transmission, plex, ace-stream); 2024+: база всех custom-образов поднята до ubuntu:26.04 LTS (в DC добавлен пакет samba-ad-provision), проверено по файллистам/доке samba
- Затем переход на готовые образы linuxserver для Transmission и Plex (собственные Dockerfile'ы остались как артефакты)
- Ace Stream: первая версия (HTTPAceProxy + acestream 3.1.74 на ubuntu:18.04, python2) была заброшена и закомментирована; вторая попытка на базе `vstavrinov/acestream-engine` тоже не доведена до конца
- FTP-сервис был рабочей альтернативой файлового доступа, но вытеснен Samba и отключён
- 2024+: Убрана авторизация Transmission для удобства в домашней сети
- 2025: Vaultwarden переведён на официальный образ vaultwarden/server (lscr.io/linuxserver/vaultwarden не существует — `denied` из registry валил весь make up); атрибут `version` удалён из docker-compose.yml
- 2025: фикс crash-loop DC: `--server-role` в run.sh заменён `active-directory-domain-controller` → `dc` (валидные choice: domain controller/dc/member server/member/standalone)
- 2026: DC: пароль Administrator синкается с .env при каждом старте (run.sh фоновая задача + samba-tool setpassword) — «первый вход» после запуска контейнера всегда паролем из .env; README/.env.example: формат логина LDAP Manager (UPN/DN, не голое имя), смена пароля только через .env + рестарт DC
- 2026: FIX LDAP bind по 389: Samba AD отклоняет simple-bind без TLS («BindSimple: Transport encryption required», LDAP code 8) — run.sh DC вписывает `ldap server require strong auth = No` в [global] smb.conf идемпотентно при каждом старте (provision и existing domain); ldap_manager и hls_dl работают по plaintext-389 без ручных команд
- 2025: DC в docker: финальный фикс provisioning — cap_add SYS_ADMIN (security.NTACL xattr EPERM), пакет samba-ad-dc (демон вынесен из samba в 26.04), очистка пакетного smb.conf и resolv.conf в run.sh. Вся цепочка проверена локально на samba 4.23.6
