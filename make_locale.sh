#!/bin/bash
# Сборка ru_RU-словаря и раскладка по местам.
# Репозиторий: po/ru/LC_MESSAGES/ (bindtextdomain "$RealBin/po", asbru-cm строка 129)
# Система:     /usr/share/locale/ru/LC_MESSAGES/
set -e
cd "$(dirname "$0")"

mkdir -p po/ru/LC_MESSAGES
msgfmt -o po/ru/LC_MESSAGES/asbru-cm.mo po/ru_RU.po
cp po/ru/LC_MESSAGES/asbru-cm.mo asbru-cm.mo

if [ -w /usr/share/locale/ru/LC_MESSAGES ]; then
  cp po/ru/LC_MESSAGES/asbru-cm.mo /usr/share/locale/ru/LC_MESSAGES/asbru-cm.mo
else
  sudo cp po/ru/LC_MESSAGES/asbru-cm.mo /usr/share/locale/ru/LC_MESSAGES/asbru-cm.mo
fi

echo "Готово:"
md5sum po/ru/LC_MESSAGES/asbru-cm.mo /usr/share/locale/ru/LC_MESSAGES/asbru-cm.mo
