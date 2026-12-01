# Fcodegram v3.0 (Native iOS + Native Windows)

Личный нативный Telegram-клиент под **iPhone (iOS, установка через Sideloadly / 3uTools)** и **Windows x64 (C++/Qt6, 60 FPS без лагов Web)**.

## Архитектура

Вместо хрупкого `.dylib`-инжекта в закрытый `.ipa` и Electron/Web-обёртки используется чистая патч-архитектура поверх зафиксированных коммитов открытых исходников:

- `ios-native/` — нативный Swift-модуль `FcodegramCore` (`FcodegramStore.swift`), нативный экран настроек `FcodegramSettingsController.swift`, стеклянная кликабельная панель поиска/сортировки подарков `FcodegramGiftsGlassHeader.swift`, 5 валидированных патчей для `TelegramMessenger/Telegram-iOS` и скрипт `apply.py`.
- `windows-native/` — нативный C++20/Qt6-модуль `fcodegram/` поверх `AyuGram/AyuGramDesktop`, 4 валидированных патча, генератор встроенных macOS-подобных тем `Fcodegram Light` / `Fcodegram Dark` (`themes/build_themes.py`), unit-тесты `tests/test_fcodegram_rules.cpp` и скрипт `apply.py`.
- `scripts/generate_airplane_icon.py` — генератор иконки самолётика для iOS (`.png`) и Windows (`.ico`/`.png`).
- `.github/workflows/build-ios-native.yml` — ручная сборка `Fcodegram-iOS-Native.ipa` на `macos-15` (без лишних extensions для Sideloadly).
- `.github/workflows/build-windows-native.yml` — ручная сборка `Fcodegram-Windows-x64.zip` на `windows-latest` (C++/Qt6 Release x64).
- Старые директории `ios/` и `windows/` сохранены нетронутыми.

## Основные возможности (iOS + Windows)

- **Anti-Delete:** ЛС — все удалённые без лимита в 20 шт.; двухшаговое удаление собственных сообщений в ЛС (1-й раз удаляет у собеседника и помечает `🧹`, 2-й раз удаляет окончательно у тебя); группы — настраиваемое окно 5 минут; каналы — вкл; полупрозрачность `0.62` + `🧹` + время удаления (наведение на Windows / тап на iOS); кнопки очистки; никакой надписи «сохраняется».
- **Anti-Edit (ЛС):** история правок в личных чатах в отдельном разделе настроек Fcodegram.
- **Исчезающие медиа (TTL):** сохранение фото/видео с таймером и «1 просмотр» + блокировка `sendScreenshotNotification`.
- **Shadow Ban:** в меню «⋯» профиля, по долгому тапу / ПКМ на сообщении в группе и в Настройки → Fcodegram → Shadow Ban (с аватарками, поиском и мгновенным удалением); полное скрытие сообщений, реплаев, пересылок, «печатает», чата в списке/архиве без пустых дыр и пушей.
- **Подарки:** стеклянная кликабельная панель строго над сеткой подарков (поиск по имени/`#номеру`/модели/фону/символу, 7 режимов сортировки, счётчик и фильтр `Все / NFT / Обычные`, автоподгрузка всех страниц) + копирование NFT slug (`t.me/nft/...`).
- **Ghost Mode:** скрытие «прочитано», «печатает», «в сети» и просмотра сторис.
- **Чистка и QoL:** скрытие рекламы (`Sponsored Messages`) и «Подарите Premium» (сторис, баннер ДР и кнопка подарка в поле ввода не затронуты), сохранение из `noforwards`, копирование без форматирования, отключение свайпа на следующий канал, секунды (`HH:MM:SS`), ID / DC / примерная дата регистрации в профиле.
- **Дизайн Windows:** 60+ FPS нативный C++/Qt6 и две встроенные темы — **Fcodegram Light** и **Fcodegram Dark**.

## Запуск сборок в GitHub Actions

1. Добавь в `GitHub → Settings → Secrets and variables → Actions` два секрета репозитория:
   - `TG_API_ID`
   - `TG_API_HASH`
2. Перейди во вкладку **Actions** и запусти вручную (`Run workflow`):
   - **Build Fcodegram Native iOS (.ipa for Sideloadly)** → скачай артефакт `Fcodegram-iOS-Native-arm64` и установи через Sideloadly.
   - **Build Fcodegram Native Windows (x64 C++/Qt 60 FPS)** → скачай артефакт `Fcodegram-Windows-Native-x64`, распакуй и запусти `Fcodegram.exe`.
