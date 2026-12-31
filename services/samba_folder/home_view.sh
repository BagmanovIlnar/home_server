#!/usr/bin/env bash
# В домашнем каталоге пользователя — ссылки на его загрузки, чтобы всё «своё» было в одном месте:
#   \\<server>\<логин>\torrents  -> Torrent Service: <downloads>/<логин>/downloads   (то же, что шара [torrent])
#   \\<server>\<логин>\hls       -> HLS-DL:      downloads/<логин>                    (личный каталог не-админа)
# На диске это каталоги других сервисов, поэтому — симлинки (они ведут вне пути шары: wide links в smb_home.conf).
# Аргумент — %S (логин). Вызывается самбой как root preexec шары [homes] при каждом подключении; идемпотентен.
U="$1"
H=/var/home-service/users/$U
[ -d "$H" ] || exit 0

# Torrent Service работает с PUID=1000 — его корень принадлежит ему (иначе сервис не запишет)
TR=/var/home-service/torrent/$U
mkdir -p -m 0755 "$TR/downloads" && chown 1000:1000 "$TR" "$TR/downloads"
HL=/var/home-service/hls/$U
mkdir -p -m 0755 "$HL"

[ -L "$H/torrents" ] && [ -L "$H/hls" ] || echo "[home_view] links for $U created"
ln -sfn "$TR/downloads" "$H/torrents"
ln -sfn "$HL" "$H/hls"

# Запись через [homes]: самба ходит от доменного пользователя (uid 10000+), а файлы в загрузках создают
# сервисы (uid 1000 / root) с umask 022. Default-ACL не выручает (маска режется правами mkdir), поэтому
# подливаем ACL рекурсивно при подключении; новое, что сервисы создадут пока шарa смонтирована,
# подливает home_sync.sh раз в минуту.
uid=$(id -u "$U" 2>/dev/null) || exit 0
setfacl -R -m "u:$uid:rwX,d:u:$uid:rwX" "$TR/downloads/" "$HL/" 2>/dev/null
exit 0
