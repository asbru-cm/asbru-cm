# README Patch: Локализация Ásbrú Connection Manager

## Содержание
* [Введение](#введение)
* [Установка зависимостей](#установка-зависимостей)
* [Сборка локализации](#сборка-локализации)
* [Запуск программы](#запуск-программы)
* [Важные замечания](#важные-замечания)
* [Устранение проблем](#устранение-проблем)
* [Примечания](#примечания)
* [English Version](#english-version)

## Введение
Данный патч документации описывает процесс установки и настройки русской локализации для Ásbrú Connection Manager.

## Установка зависимостей
Перед началом работы необходимо установить следующие пакеты:

 
sudo apt-get install gettext libintl-perl
 

## Сборка локализации

### Сборка шаблона локализации
Для обновления шаблона локализации выполните:

 
./make_locale.sh pot
 

### Обновление русского перевода
Для обновления русского перевода выполните:

 
./make_locale.sh ru_RU
 

### Сборка и установка файлов
Для сборки и установки файлов локализации выполните:

 
./make_locale.sh
 

## Запуск программы
Для запуска программы с русским интерфейсом используйте:

 
LANG=ru_RU.UTF-8 ./asbru-cm
 

## Важные замечания
* Требуется установленный пакет **libintl-perl**.
* Все файлы локализации размещаются автоматически.
* Используйте скрипт `make_locale.sh` для обновления.

## Устранение проблем
Если возникли проблемы:
* Проверьте права доступа к директориям.
* Убедитесь в существовании файла `asbru-cm.pot`.
* Проверьте установку всех зависимостей.

## Примечания
Некоторые строки могут оставаться на английском языке, так как они ещё не были обернуты в функции локализации в исходном коде.

---

## English Version

### Installation of Dependencies
Before starting, install the following packages:

 
sudo apt-get install gettext libintl-perl
 

### Localization Build

#### Build Localization Template
To update the localization template, run:

 
./make_locale.sh pot
 

#### Update Russian Translation
To update the Russian translation, run:

 
./make_locale.sh ru_RU
 

#### Build and Install Files
To build and install localization files, run:

 
./make_locale.sh
 

### Running the Program
To launch the program with Russian interface, use:

 
LANG=ru_RU.UTF-8 ./asbru-cm
 

### Important Notes
* **libintl-perl** package must be installed.
* All localization files are placed automatically.
* Use `make_locale.sh` script for updates.

### Troubleshooting
If you encounter issues:
* Check directory permissions.
* Verify existence of `asbru-cm.pot` file.
* Ensure all dependencies are installed.

### Notes
Some strings may remain in English as they have not been wrapped in localization functions yet.
