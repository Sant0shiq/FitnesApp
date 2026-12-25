# Техника упражнений: картинки

`catalog.json` — единственный источник: какие кадры Workout Guide брать и в каком порядке, мышцы (slug из react-native-body-highlighter, `@front`/`@back` — только одна сторона), подсказки.
`generate.js` создаёт `App/Assets.xcassets/Technique/*` и `Services/ExerciseTechniqueCatalog.swift`. Править JSON, потом запускать генератор, руками сгенерированное не трогать.

```sh
# исходники (не хранятся в репозитории)
git clone --depth 1 https://github.com/bryllim/workout-guide /tmp/wg
npm pack react-native-body-highlighter@3.2.0 && tar xzf react-native-body-highlighter-3.2.0.tgz -C /tmp/rnbh
WG_ASSETS=/tmp/wg/packages/workout-guide/assets BODY_DIST=/tmp/rnbh/package/dist node tools/technique/generate.js
```
Нужны Node, Playwright (Chromium) и ImageMagick.

## Лицензии
- `tech_*` — адаптация рисунков Workout Guide (© Bryl Lim, на основе Everkinetic), CC BY-SA 4.0, https://creativecommons.org/licenses/by-sa/4.0/ . Изменения: выбраны и переупорядочены кадры, растеризация в PNG 480 px, палитра 32 цвета. Эти файлы распространяются под той же лицензией CC BY-SA 4.0.
- `muscles_*` — нарисованы по контурам react-native-body-highlighter 3.2.0 (© 2022 ELABBASSI Hicham), MIT. Текст лицензии показан в приложении: «Настройки → Источники и лицензии».
