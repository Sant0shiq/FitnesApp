# Техника упражнений: кадры героев и схемы мышц

`catalog.json` — мышцы (slug из react-native-body-highlighter, `@front`/`@back` — только одна сторона) и подсказки для 18 упражнений справочника.
`generate.js` создаёт `App/Assets.xcassets/Technique/*` и `Services/ExerciseTechniqueCatalog.swift`. Сгенерированное руками не править.

Кадры: на каждое упражнение и героя — полоса из 3 кадров (Gemini, 1224×689, тёмно-синий фон), файл `<heroID>/<key>.png`.
Исходные полосы лежат в общих файлах проекта (`hero-technique/`), в репозиторий попадают только нарезанные кадры 360 px.
Каждую полосу перед добавлением проверяет человек или Claude: техника (положение грифа, спина, колени), один и тот же герой, одинаковый масштаб кадров.

```sh
npm pack react-native-body-highlighter@3.2.0 && tar xzf react-native-body-highlighter-3.2.0.tgz -C /tmp/rnbh
HERO_STRIPS=<папка с hero1..hero6> BODY_DIST=/tmp/rnbh/package/dist node tools/technique/generate.js
```
Нужны Node, Playwright (Chromium) и ImageMagick.

## Лицензии
- `hero_*` — наши герои, нарисованы в Gemini для FitLevel.
- `muscles_*` — по контурам react-native-body-highlighter 3.2.0 (© 2022 ELABBASSI Hicham), MIT. Текст лицензии в приложении: «Настройки → Источники и лицензии».
