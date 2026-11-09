# Оценка xtool для сборки FitnessApp на Windows 11 (WSL2)

Дата: 2026-11-09. Проверялась версия **xtool 1.24.0** (последний стабильный релиз, 26.10.2026;
`main` на коммите a2875dd от 07.11.2026) и встроенный в неё **OpenAppleMacros 1.4.1**
(трекает Xcode 27.0). Выводы сделаны по исходному коду xtool и официальной документации
(`Documentation/xtool.docc`). Реальная iOS-сборка через xtool в рамках этой оценки
**не выполнялась**: для неё нужен `Xcode.xip`, который скачивается только под Apple ID владельца.

## Итог: NO-GO для FitnessApp сейчас, GO только для изолированной пробы

| Требование | Статус | Почему |
|---|---|---|
| Сборка с Windows через WSL2 | ✅ поддерживается | Официально: Swift 6.4 + usbmuxd + Xcode 27.1.xip, USB через usbipd-win |
| SwiftUI, @State, @Entry, Observation, #Predicate, Charts | ✅ скорее всего | SwiftUI-макросы есть в OpenAppleMacros; Observation/Foundation-макросы идут из открытого Linux-тулчейна |
| **SwiftData-макросы** (@Model, @Query, @Attribute, @Relationship) | ❌ **блокер** | В OpenAppleMacros 1.4.1 весь раздел SwiftData помечен ❌. В FitnessApp: 16 `@Model`, 25 `@Query`, 6 `@Relationship`, 1 `@Attribute` — код не скомпилируется |
| Xcode-проект / project.yml (XcodeGen) | ❌ | xtool собирает только SwiftPM-пакет + `xtool.yml`. `generate-xcode-project` делает обратное (SwiftPM → Xcode) |
| Unit/UI-тесты (XCTest, симулятор) | ❌ | Симулятора на Linux нет; GitHub Actions macOS для тестов остаётся необходим |
| Swift 6.4 | ✅ | xtool 1.20+ требует Swift 6.4; наш `SWIFT_VERSION 5.0` = language mode 5, совместим |
| Ресурсы | ✅ не мешают | В приложении нет asset-каталогов, plist и строковых файлов; Info.plist генерируется — для xtool его пришлось бы задать вручную |
| **Сохранить Bundle ID com.fitnessapp.personaltracker** | ❌ **блокер** | xtool при подписи всегда меняет ID на `XTL-<id>.com.fitnessapp.personaltracker` (см. ниже) |
| Бесплатный Apple ID | ⚠️ работает с рисками | Режим «Password» через приватные API Apple; при первом входе xtool предлагает **отозвать все сертификаты** бесплатной команды |
| Сохранность данных пользователя | ⚠️ данные не тронутся, но и не будут видны | Другой Bundle ID = другая «песочница» на iPhone: новое приложение откроется с пустой базой |
| Замена GitHub Actions macOS | ❌ сейчас | Из-за SwiftData; тесты всё равно требуют macOS |

## Подтверждённые факты (по исходникам xtool 1.24.0)

1. **Bundle ID переписывается всегда.**
   `Sources/XKit/DeveloperServices/App IDs/ProvisioningIdentifiers.swift`:
   `identifier(fromSanitized:)` возвращает `"XTL-" + <первая часть identityID> + "." + bundleID`.
   `AutoSigner.swift` записывает это значение в `CFBundleIdentifier` каждого бандла перед подписью.
   Опции, чтобы это отключить, нет. Значит установка через `xtool dev` / `xtool install`
   **не обновит** текущее приложение, а поставит второе, рядом, с пустой SwiftData-базой.
   Текущая база при этом не удаляется, но и не переносится.

2. **SwiftData-макросы не поддерживаются.**
   xtool подменяет `swift-plugin-server` на `OpenAppleMacrosServer` и регистрирует
   только модули из `info.json` (`FoundationModelsMacros`, `PreviewsMacros`, `SwiftUIMacros`).
   `SwiftDataMacros` среди них нет, README OpenAppleMacros помечает весь раздел SwiftData как ❌.
   Компилятор выдаст ошибку вида
   `external macro implementation type 'SwiftDataMacros.PersistentModelMacro' could not be found`.
   Ручное «раскрытие» `@Model` в код означает переписать модели SchemaV1 — это запрещено и опасно
   для данных (метаданные схемы должны совпадать байт-в-байт с тем, что делает Apple).

3. **Отзыв сертификатов на бесплатной команде.**
   `DeveloperServicesFetchCertificateOperation.replaceCertificates`: для free-команды при первом
   запуске xtool удаляет все существующие сертификаты (после подтверждения в консоли).
   Сертификат Sideloadly тоже будет отозван — уже установленное приложение может перестать
   запускаться до переподписи через Sideloadly. **Ни в коем случае не подтверждать отзыв на
   Apple ID, которым подписано текущее приложение.** Для экспериментов — отдельный Apple ID.

4. **Сборка без подписи и без входа возможна.**
   `xtool sdk install <Xcode.xip>` и `xtool dev build --ipa` (без `--sign`) не требуют Apple ID.
   Это даёт безопасный путь: собрать неподписанный `.ipa` в WSL2 и подписывать его
   **Sideloadly**, который умеет сохранять исходный Bundle ID. Сейчас путь закрыт пунктом 2.

5. Ограничения бесплатного Apple ID (общие для xtool и Sideloadly): профиль на 7 дней,
   до 3 приложений на устройстве, лимит новых App ID в неделю.

## Что изменится и когда пересматривать

Решение станет GO, когда одновременно:
- в OpenAppleMacros появятся `@Model`, `@Query`, `@Attribute`, `@Relationship` со статусом ✅
  (следить за https://github.com/xtool-org/OpenAppleMacros, раздел Status);
- шаг B пробы ниже проходит;
- SwiftPM-обёртка над существующими папками (`App`, `Models`, …) собирается без правок кода;
- подпись делается Sideloadly с исходным Bundle ID (не `xtool install`).

Даже тогда xtool заменит только сборку IPA (`ios-device-archive.yml`), но не тесты
(`ios-build.yml`), которым нужен симулятор.

## Альтернативный SwiftPM-таргет (на будущее, не делать сейчас)

Технически можно положить в `tools/xtool-app/Package.swift` таргет, у которого `path`
указывает на `../../` и `sources: ["App", "Components", "Models", "Services", "ViewModels", "Views"]`,
плюс `xtool.yml` с `bundleID: com.fitnessapp.personaltracker` и своим `Info.plist`.
`project.yml` и Xcode-сборка такой пакет не видят. Сейчас он не скомпилируется из-за SwiftData,
поэтому в этом PR его нет — только проба `tools/xtool-probe`.

## Воспроизводимый эксперимент (безопасный)

Проба `tools/xtool-probe` — отдельное мини-приложение, **не** импортирует код FitnessApp.
Скрипт ничего не подписывает, не входит в Apple ID и не трогает iPhone.
Нужно ~15 ГБ места (Xcode.xip ≈ 4–5 ГБ + SDK ≈ 7 ГБ).

### 1. Windows 11 (PowerShell от администратора)

```powershell
wsl --install -d Ubuntu-24.04
# перезагрузка, затем создать пользователя Ubuntu
```

Скачать **Xcode 27.1** (`Xcode_27.1.xip`) в браузере: https://developer.apple.com/download/all/?q=Xcode
(вход под Apple ID, принять лицензию). Файл окажется в `C:\Users\<имя>\Downloads`.

### 2. Ubuntu в WSL2

```bash
sudo apt-get update
sudo apt-get install -y curl git usbmuxd libimobiledevice-utils libfuse2t64

# Swift 6.4 через swiftly (официальный установщик, https://swift.org/install/linux)
curl -O "https://download.swift.org/swiftly/linux/swiftly-$(uname -m).tar.gz"
tar zxf "swiftly-$(uname -m).tar.gz"
./swiftly init --quiet-shell-followup
. "${SWIFTLY_HOME_DIR:-$HOME/.local/share/swiftly}/env.sh"
swiftly install 6.4 && swiftly use 6.4
swift --version          # Swift version 6.4 ...

# xtool 1.24.0 (AppImage)
curl -fL "https://github.com/xtool-org/xtool/releases/download/1.24.0/xtool-$(uname -m).AppImage" -o xtool
chmod +x xtool && sudo mv xtool /usr/local/bin/
xtool --help

# Darwin SDK из Xcode.xip — без входа в Apple ID
cp "/mnt/c/Users/<имя>/Downloads/Xcode_27.1.xip" ~/
xtool sdk install ~/Xcode_27.1.xip
swift sdk list           # должно быть: darwin
```

Не запускать `xtool setup` и `xtool auth` на этом шаге: они просят вход в Apple ID.

### 3. Проба

```bash
git clone https://github.com/Sant0shiq/FitnesApp.git && cd FitnesApp
git checkout claude/project-thread-qijrcp
cd tools/xtool-probe
./run-probe.sh
```

Ожидаемый результат:
- `RESULT A: PASS` — тулчейн рабочий, SwiftUI/Observation/#Predicate/Charts собираются;
- `RESULT B: FAIL` — подтверждение блокера SwiftData.

Лог `probe-*.log` приложить к Issue. Если B неожиданно PASS — сообщить, оценка пересматривается.

### 4. Установка на iPhone — только после отдельного решения

Не выполнять на iPhone с рабочим приложением, пока не пересмотрена оценка. Если когда-нибудь
понадобится проверить установку пробы:
- отдельный (тестовый) Apple ID, **не** тот, которым подписан FitnessApp в Sideloadly;
- `usbipd list` → `usbipd bind --busid <X-Y>` → `usbipd attach --wsl --busid <X-Y>` (PowerShell),
  в WSL `sudo usbmuxd -f &` и `idevice_id -l`;
- `xtool setup` → режим Password; на вопрос об отзыве сертификатов отвечать «нет», если сомневаетесь;
- проба ставится как отдельное приложение `XTL-….com.fitnessapp.xtoolprobe` и не видит данные FitnessApp.

## Источники

- xtool: https://github.com/xtool-org/xtool (релиз 1.24.0), документация https://xtool.sh
- Установка Linux/WSL: `Documentation/xtool.docc/Installation-Linux.md`
- Bundle ID: `Sources/XKit/DeveloperServices/App IDs/ProvisioningIdentifiers.swift`, `Sources/XKit/Signer/AutoSigner.swift`
- Сертификаты: `Sources/XKit/DeveloperServices/Certificates/DeveloperServicesFetchCertificateOperation.swift`
- Макросы: `Sources/XToolSupport/SDKBuilder.swift` (`installMacros`), https://github.com/xtool-org/OpenAppleMacros (README → Status)
- USB в WSL: https://learn.microsoft.com/en-us/windows/wsl/connect-usb
