# Vim Configuration & Addons

[Русский](#русский) | [English](#english)

---

## Русский

Набор конфигураций, скриптов и пользовательских дополнений для **Vim**, ориентированный на разработку на **C++** и других языках.

### Структура репозитория

```text
.
├── configuration/   # Основные файлы настроек (.vimrc, маппинги, плагины)
└── vim_addon/       # Пользовательское дополнение / плагин для Vim
```

### Установка

1. **Клонирование репозитория:**
   ```bash
   git clone git@github.com:vmark1055/vim.git ~/.vim
   ```

2. **Подключение конфигурации** *(при необходимости сделайте резервную копию текущего `~/.vimrc`)*:
   ```bash
   ln -sf ~/.vim/configuration/.vimrc ~/.vimrc
   ```

3. **Подключение `vim_addon`:**
   * Через встроенный менеджер пакетов Vim 8+:
     ```bash
     mkdir -p ~/.vim/pack/custom/start
     ln -sf ~/.vim/vim_addon ~/.vim/pack/custom/start/vim_addon
     ```
   * Или добавив путь в `.vimrc`:
     ```vim
     set runtimepath+=~/.vim/vim_addon
     ```

### Основные возможности

* **Среда для C++:** настройки отступов, навигации по коду, сборки и работы с заголовочными файлами.
* **Модульная структура:** разделение базовой конфигурации (`configuration/`) и собственных расширений (`vim_addon/`).

---

## English

A collection of configurations, scripts, and custom addons for **Vim**, tailored primarily for **C++** and general development.

### Repository Structure

```text
.
├── configuration/   # Core configuration files (.vimrc, key mappings, plugins)
└── vim_addon/       # Custom Vim plugin / addon
```

### Installation

1. **Clone the repository:**
   ```bash
   git clone git@github.com:vmark1055/vim.git ~/.vim
   ```

2. **Link the configuration** *(back up your existing `~/.vimrc` first if needed)*:
   ```bash
   ln -sf ~/.vim/configuration/.vimrc ~/.vimrc
   ```

3. **Enable `vim_addon`:**
   * Using Vim 8+ native packages:
     ```bash
     mkdir -p ~/.vim/pack/custom/start
     ln -sf ~/.vim/vim_addon ~/.vim/pack/custom/start/vim_addon
     ```
   * Or via `runtimepath` in your `.vimrc`:
     ```vim
     set runtimepath+=~/.vim/vim_addon
     ```

### Key Features

* **C++ Workflow:** indentation rules, code navigation, build shortcuts, and header/source switching.
* **Modular Layout:** clean separation between core settings (`configuration/`) and custom extensions (`vim_addon/`).
