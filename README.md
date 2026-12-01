# Fcodegram (iOS + Windows)

Персональный Telegram-клиент / патчер на базе **Patchgram** + функций из **Kurganium** (`Profile Masking`, `Gift Slug Renderer`).
Старые неработающие лимитированные/скрытые подарки убраны — реальные новые подарки Telegram всегда отображаются без изменений.

## Структура
- `ios/` — `FcodegramTweak.dylib` (MTProto Layer 227 C-движок + Objective-C хуки `MtProtoKitFramework` + меню Patchgram по двойному тапу двумя пальцами) + `scripts/repack_ipa.py` для сборки `Fcodegram.ipa` из `Kurganium.ipa`.
- `windows/` — Flutter GUI (`Fcodegram.exe`) + C/C++ DLL (`engine_patches.c` с `Profile Masking` и `Gift Slug Renderer`) + persistence launcher.
- `.github/workflows/build-all.yml` — параллельная сборка `FcodegramTweak-ios-arm64` (`macos-15`) и `Fcodegram-Windows-x64` (`windows-latest`).
