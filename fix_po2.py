#!/usr/bin/env python3
# -*- coding: utf-8 -*-
import re

path = 'po/ru_RU.po'
t = open(path, encoding='utf-8').read()
out = []
for b in t.split('\n\n'):
    if 'Could not signal process' in b:
        b = b.replace('msgstr ""',
            'msgstr ""\n'
            '"ОШИБКА: не удалось отправить сигнал процессу \'%s\'\\n"\n'
            '"Состояние несогласовано!\\n"\n'
            '"Пожалуйста, перезапустите PAC!!"', 1)
    elif 'AppIndicator is missing' in b:
        b = b.replace('msgstr ""',
            'msgstr ""\n'
            '"ПРЕДУПРЕЖДЕНИЕ: отсутствует AppIndicator — значок может не "\n'
            '"появиться в области уведомлений при работе в Unity!\\n"', 1)
    elif '#, fuzzy' in b and 'Ásrbú Config file' in b:
        b = b.replace('#, fuzzy, perl-format', '#, perl-format')
        b = b.split('msgstr ""')[0] + \
            'msgstr ""\n"ОШИБКА: не удалось сохранить файл конфигурации Ásbrú \'%s\':\\n\\n"'
    elif '#, fuzzy' in b and "Could not save config file '%s':" in b:
        b = b.replace('#, fuzzy, perl-format', '#, perl-format')
        b = b.split('msgstr ""')[0] + \
            'msgstr ""\n"ОШИБКА: не удалось сохранить файл конфигурации \'%s\':\\n\\n"'
    out.append(b)
t = '\n\n'.join(out)
if not t.endswith('\n'):
    t += '\n'
open(path, 'w', encoding='utf-8').write(t)
print('готово')
