#!/usr/bin/env python3
# -*- coding: utf-8 -*-
import re

path = 'po/ru_RU.po'
text = open(path, encoding='utf-8').read()

def unesc(s):
    return s.replace('\\"', '"').replace('\\n', '\n').replace('\\\\', '\\')

def esc(s):
    return s.replace('\\', '\\\\').replace('"', '\\"').replace('\n', '\\n')

EXACT = {
    # --- непереведённые ---
    'ERROR: Unable to create autostart directory [%s]\n': 'ОШИБКА: не удалось создать каталог автозапуска [%s]\n',
    'ERROR: Failed to register Gtk3 application': 'ОШИБКА: не удалось зарегистрировать приложение Gtk3',
    'ERROR: Could not create object': 'ОШИБКА: не удалось создать объект',
    'WARNING: There were errors reading remote file \'%s\' config file': 'ПРЕДУПРЕЖДЕНИЕ: ошибки при чтении удалённого файла конфигурации \'%s\'',
    'WARNING: There were errors reading \'%s\' config file': 'ПРЕДУПРЕЖДЕНИЕ: ошибки при чтении файла конфигурации \'%s\'',
    'WARNING: There were errors reading the \'%s\' config file': 'ПРЕДУПРЕЖДЕНИЕ: ошибки при чтении файла конфигурации \'%s\'',
    'ERROR: Could not copy pre v.3 cfg file': 'ОШИБКА: не удалось скопировать файл конфигурации версии ниже 3',
    'ERROR: Could not save Tree Config file': 'ОШИБКА: не удалось сохранить файл конфигурации дерева',
    'ERROR: Could not read Tree Config file': 'ОШИБКА: не удалось прочитать файл конфигурации дерева',
    'ERROR: Could not save GUI Config file': 'ОШИБКА: не удалось сохранить файл конфигурации интерфейса',
    'ERROR: Could not read GUI Config file': 'ОШИБКА: не удалось прочитать файл конфигурации интерфейса',
    'ERROR: Nothing to cut\n': 'ОШИБКА: нечего вырезать\n',
    'ERROR: Failed to copy-cut selected data\n': 'ОШИБКА: не удалось вырезать выбранные данные\n',
    'ERROR: No data to copy...\n': 'ОШИБКА: нет данных для копирования...\n',
    'ERROR: Cannot paste outside of root parent\n': 'ОШИБКА: нельзя вставить вне корневого узла\n',
    'ERROR: ': 'ОШИБКА: ',
    'Remove Screenshot file \'%s\'?': 'Удалить файл снимка экрана \'%s\'?',
    'ERROR: Could not retrieve output from command execution:': 'ОШИБКА: не удалось получить вывод выполненной команды:',
    'ERROR: Can\'t create socket': 'ОШИБКА: не удалось создать сокет',
    'ERROR: Can\'t change socket properties': 'ОШИБКА: не удалось изменить свойства сокета',
    'ERROR: Unknown host: %s': 'ОШИБКА: неизвестный узел: %s',
    'ERROR: Sockaddr_in failed': 'ОШИБКА: сбой sockaddr_in',
    'ERROR: Sending magic packet to %s (MAC: %s) failed:\n': 'ОШИБКА: не удалось отправить magic packet узлу %s (MAC: %s):\n',
    'ERROR: Could not open dir': 'ОШИБКА: не удалось открыть каталог',
    'WARNING: Same Remote Port %s defined more than once!': 'ПРЕДУПРЕЖДЕНИЕ: удалённый порт %s указан более одного раза!',
    # --- fuzzy: ставим правильные переводы ---
    'Are you sure you want to delete Auto Cluster <b>%s</b>?': 'Вы действительно хотите удалить автоматический кластер <b>%s</b>?',
    'ERROR: Could not load GLADE file \'%s\' (%s)': 'ОШИБКА: не удалось загрузить файл GLADE \'%s\' (%s)',
    'ERROR: Could not start terminal \'%s\':\n': 'ОШИБКА: не удалось запустить терминал \'%s\':\n',
    'ERROR: Could not save config file \'%s\':\n': 'ОШИБКА: не удалось сохранить файл конфигурации \'%s\':\n',
    'ERROR: Could not save config file \'%s\'': 'ОШИБКА: не удалось сохранить файл конфигурации \'%s\'',
    'ERROR: Could not save remote config file': 'ОШИБКА: не удалось сохранить удалённый файл конфигурации',
    'WARNING: Could not load config file \'%s\'': 'ПРЕДУПРЕЖДЕНИЕ: не удалось загрузить файл конфигурации \'%s\'',
    'ERROR: Could not save config file': 'ОШИБКА: не удалось сохранить файл конфигурации',
    'ERROR: Could not open for reading file': 'ОШИБКА: не удалось открыть файл для чтения',
    'ERROR: Could not load config file from \'%s\'': 'ОШИБКА: не удалось загрузить файл конфигурации из \'%s\'',
    'WARNING: Could not load vendor config file \'%s\'': 'ПРЕДУПРЕЖДЕНИЕ: не удалось загрузить вендорский файл конфигурации \'%s\'',
    'ERROR: Cannot cut the root node\n': 'ОШИБКА: нельзя вырезать корневой узел\n',
    'ERROR: Cannot cut a protected folder [%s]': 'ОШИБКА: нельзя вырезать защищённую папку [%s]',
    'ERROR: Cannot cut from a protected folder [%s]': 'ОШИБКА: нельзя вырезать из защищённой папки [%s]',
    'ERROR: Cannot paste into a protected folder [%s]': 'ОШИБКА: нельзя вставить в защищённую папку [%s]',
    'Cannot duplicate into a protected folder [%s]': 'Нельзя продублировать в защищённую папку [%s]',
    'Cannot duplicate the root folder.\n': 'Нельзя продублировать корневую папку.\n',
    'ERROR: Could not open directory \'%s\' for reading': 'ОШИБКА: не удалось открыть каталог \'%s\' для чтения',
    'ERROR: Could not save Ásbrú config file \'%s\'': 'ОШИБКА: не удалось сохранить файл конфигурации Ásbrú \'%s\'',
    'ERROR: VTE could not fork command \'%s %s %s %s %s\'!!': 'ОШИБКА: VTE не удалось запустить команду \'%s %s %s %s %s\'!!',
    'ERROR: Could not open file \'%s\' for reading!!': 'ОШИБКА: не удалось открыть файл \'%s\' для чтения!!',
    'ERROR: Could not open file \'%s\' for writting!!': 'ОШИБКА: не удалось открыть файл \'%s\' для записи!!',
    'Execute <b>\'%s\'</b> %s': 'Выполнить <b>\'%s\'</b> %s',
    'ERROR: Could not open file \'%s\'': 'ОШИБКА: не удалось открыть файл \'%s\'',
    'ERROR: Could not create tray icon: ': 'ОШИБКА: не удалось создать значок в трее: ',
    'ERROR: Could not open folder': 'ОШИБКА: не удалось открыть папку',
    'ERROR: Could not delete oldest log file': 'ОШИБКА: не удалось удалить самый старый файл журнала',
}

# msgid, обрезанные в выводе: маттим по префиксу
PREFIX = {
    'ERROR: Could not signal process \'%s\'\n': 'ОШИБКА: не удалось отправить сигнал процессу \'%s\'\n',
    'WARNING: AppIndicator is missing --> there might be no icon showing up in': 'ПРЕДУПРЕЖДЕНИЕ: отсутствует AppIndicator — значок может не появиться в области уведомлений\n',
    'ERROR: Could not save Ásrbú Config file \'%s\':\n': 'ОШИБКА: не удалось сохранить файл конфигурации Ásbrú \'%s\':\n',
}

lines = text.split('\n')
out = []
i = 0
fixed = 0
while i < len(lines):
    block = []
    while i < len(lines) and lines[i] != '':
        block.append(lines[i]); i += 1
    while i < len(lines) and lines[i] == '':
        block.append(''); i += 1
    if any(l.startswith('#~') for l in block) or any(l.startswith('msgid_plural') for l in block):
        out.extend(block)
        continue
    mode = None
    pieces = []
    for l in block:
        if l.startswith('msgid'):
            mode = 'm'; pieces.append(l[5:].strip())
        elif l.startswith('msgstr'):
            break
        elif mode == 'm' and l.startswith('"'):
            pieces.append(l.strip())
    raw = ''.join(pieces)
    key = unesc(raw[1:-1]) if raw.startswith('"') else unesc(raw)
    repl = EXACT.get(key)
    if repl is None:
        for p, v in PREFIX.items():
            if key.startswith(p):
                repl = v
                break
    if repl is not None:
        fixed += 1
        for l in block:
            if l.startswith('#'):
                m = re.match(r'^#,\s*(.*)$', l)
                if m:
                    rest = [f for f in m.group(1).split(',') if f.strip() and f.strip() != 'fuzzy']
                    l = ('#, ' + ', '.join(rest)) if rest else '#,'
                out.append(l)
            elif l.startswith('msgid') or (mode == 'm' and l.startswith('"')):
                out.append(l)
                if not l.startswith('msgid'):
                    pass
                if l.startswith('msgid'):
                    mode = 'm'
            elif l.startswith('msgstr'):
                out.append('msgstr "%s"' % esc(repl))
                break
    else:
        out.extend(block)
open(path, 'w', encoding='utf-8').write('\n'.join(out))
print('обновлено записей:', fixed)
