#!/usr/bin/env bash
# Корень шары [torrent] — виртуальный, как «Файлы» в Torrent Service: downloads/ (свои) + shared/ (общие).
# На диске сервиса это два разных места (<downloads>/<логин>/downloads и <downloads>/shared), поэтому
# собираем каталог /var/home-service/torrent-view/<логин>/ с симлинками (см. smb_torrent.conf).
# Аргумент — %U (логин). Вызывается самбой как root preexec при каждом подключении; идемпотентен.
# Скриптом, а не одной строкой в smb.conf: самба вырезает из preexec &, ;, | и кавычки.
set -e
U="$1"
R=/var/home-service/torrent
V=/var/home-service/torrent-view/$U

mkdir -p -m 0755 "$V" "$R/$U/downloads"
# сервис работает с PUID=1000 — его каталоги должны принадлежать ему
chown 1000:1000 "$R/$U" "$R/$U/downloads"
ln -sfn "$R/$U/downloads" "$V/downloads"
ln -sfn "$R/shared"        "$V/shared"
