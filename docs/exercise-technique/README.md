# Показ техники упражнений: исследование и примеры

Живые примеры: https://claude.ai/artifact/GNi92zSag4UYRsyyo7jfke (страница видна владельцу).
Это примеры, а не реализованная функция: код приложения не менялся, схема базы не менялась.

## Рекомендация
1. Сейчас: открытые рисунки Workout Guide на все 18 упражнений справочника (кнопка «Техника» в тренировке и справочнике, подсказки по-русски, авторы в «О приложении»). Свои упражнения без картинки.
2. Потом: кадры с героем пользователя (Gemini), постепенно, каждый кадр проверяется на технику. Где героя нет, показывается рисунок.

## Источники
| Источник | Лицензия | Покрытие наших 18 | Вывод |
|---|---|---|---|
| [Workout Guide](https://github.com/bryllim/workout-guide) (на основе [Everkinetic](https://github.com/everkinetic/data)) | ассеты CC BY-SA 4.0, код MIT | 18 / 18, по 3 SVG-кадра | Берём. Нужна атрибуция; изменённые рисунки остаются под CC BY-SA |
| [free-exercise-db](https://github.com/yuhonas/free-exercise-db) | данные Unlicense, картинки — права не подтверждены (README прямо предупреждает) | много | Не берём |
| ExerciseDB / Gym visual (hasaneyldrm/exercises-dataset) | проприетарные GIF | много | Не берём без покупки лицензии |
| wger.de | картинки с лицензией на каждую | не проверено: хост закрыт сетью сессии | — |
| Свой герой (Gemini) | наши, как и герои | любое, но вручную | Пример: жим — ошибка (гриф к шее), присед — почти годен |

Замечания по качеству Workout Guide: кадр 1 трассирован из Everkinetic, кадры 2–3 дорисованы — толщина линий и ракурс иногда прыгают, порядок кадров не всегда «старт→финиш» (боковые подъёмы, бицепс). При внедрении выбрать 2–3 лучших кадра на упражнение и задать порядок вручную. «Тяга с упором грудью» в наборе — Т-гриф с упором, сверить.

Риск лицензии для App Store: CC BY-SA 4.0 запрещает DRM, ограничивающую права на сам материал; обычная практика — держать исходные рисунки открыто (репозиторий публичный).

## Сопоставление ключей
| key | Workout Guide slug |
|---|---|
| bench_press | bench-press |
| lat_pulldown | lat-pulldown |
| incline_db_press | incline-dumbbell-press |
| horizontal_row | seated-row |
| lateral_raise | lateral-raise |
| rear_delt | rear-delt-fly |
| abs | crunch |
| squat_or_leg_press | squat (и leg-press) |
| romanian_deadlift | romanian-deadlift |
| leg_curl | leg-curl |
| leg_extension | leg-extension |
| calves | standing-calf-raise |
| biceps | bicep-curl |
| triceps | tricep-pushdown |
| pullup_or_pulldown | pull-up |
| incline_press | incline-bench-press |
| chest_supported_row | chest-supported-row |
| seated_db_press | seated-dumbbell-press |

## Объём и вес
- Рисунки: 54 SVG ≈ 1,3 МБ как есть, ≈ 0,5 МБ после сжатия/PNG 256 px.
- Герой: 18 упр. × 3 кадра = 54 кадра на героя, ~20 КБ JPEG каждый → ~1 МБ на героя, ~6–7 МБ на 6 героев; с проверкой и перерисовкой — несколько дней.

## Атрибуция примеров
`samples/workout-guide/*` — © Bryl Lim, на основе Everkinetic, CC BY-SA 4.0, https://creativecommons.org/licenses/by-sa/4.0/ , без изменений.
`samples/hero/*` — сгенерировано в Gemini для FitLevel.
