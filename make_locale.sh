#!/bin/bash
# Сборка словарей и раскладка по местам.
# Репозиторий: po/<lang>/LC_MESSAGES/ (bindtextdomain "$RealBin/po", asbru-cm строка 129)
# Система:     /usr/share/locale/<lang>/LC_MESSAGES/
#
# Режимы:
#   ./make_locale.sh           — собрать .mo для ru_RU и уложить (старое поведение)
#   ./make_locale.sh pot       — пересобрать шаблон asbru-cm.pot из кода
#   ./make_locale.sh ru_RU     — обновить словарь из шаблона (msgmerge) + статистика
set -e
cd "$(dirname "$0")"

# --- rebuild template / merge mode ---
if [ "${1:-}" = "pot" ]; then
  xgettext --from-code=UTF-8 -L Perl --keyword=__t --keyword=__t_desc \
    --package-name=asbru-cm --package-version=6.4.2 \
    --msgid-bugs-address=https://github.com/asbru-cm/asbru-cm/issues \
    -o asbru-cm.pot lib/*.pm lib/edit/*.pm lib/method/*.pm
  echo "Шаблон собран: asbru-cm.pot ($(grep -c '^msgid' asbru-cm.pot) строк)"
  exit 0
fi

LANG_CODE="${1:-}"
if [ -n "$LANG_CODE" ]; then
  PO_FILE="po/${LANG_CODE}.po"
  [ -f "$PO_FILE" ] || { echo "Нет файла $PO_FILE"; exit 1; }
  [ -f asbru-cm.pot ] || { echo "Сначала соберите шаблон: ./make_locale.sh pot"; exit 1; }
  msgmerge -U "$PO_FILE" asbru-cm.pot
  msgfmt --statistics "$PO_FILE"
fi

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
