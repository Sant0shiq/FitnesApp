# Автоматика AI-команды через GitHub

Цель: владельцу не нужно вручную пересылать результаты между Claude, Gemini и ChatGPT.
Все результаты лежат в GitHub, их можно прочитать через веб-интерфейс или GitHub API.

## Что происходит автоматически

1. **Claude AutoBot** (`autobots-claude-worker.yml`, запуск владельцем вручную по номеру Issue):
   - `generate`: Claude правит файлы с токеном только на чтение, результат — патч-артефакт;
   - `publish` (без ИИ): проверяет патч, пушит только в `claude/issue-N`, открывает PR, пишет в Issue;
   - `verify-*`: сверяет реальные права токенов по логам заданий.
2. **Тесты:**
   - `scope=app`: publish запускает `ios-build.yml` для ветки (сборка, модульные и UI-тесты);
   - изменения в `scripts/` и `.github/workflows/`: `autobots-python-tests.yml` (тесты на mock API и actionlint, без секретов).
3. **Gemini review** (`autobots-gemini-review.yml`): publish запускает его для нового PR (`trigger=autobots`), кроме `dry_run`.
   - до 3 попыток при 429/5xx и сетевых сбоях, общий лимит времени 180 с;
   - один автоматический review на PR (скрытая метка), повторный автозапуск пропускается без запроса к Gemini;
   - сбой Gemini не блокирует PR и worker: это отдельный workflow.
4. **Результаты в GitHub:**
   - review Gemini в PR (`COMMENT`, решение о merge не принимает);
   - комментарий-итог «Forma AI AutoBots: статус проверок» — один на PR, редактируется при каждой проверке,
     содержит JSON-блок (`schema: forma-autobots-status/v1`) со статусом, вердиктом, числом попыток и HTTP-кодом ошибки;
   - комментарий в Issue со ссылкой на PR или причиной отказа.
5. **Telegram:** итог Gemini review (вердикт и ссылка, либо причина сбоя и число попыток).

Ничего не мержится автоматически. Циклов нет: комментарии и review от `GITHUB_TOKEN` не запускают workflow.

## Как прочитать результаты через GitHub API

```bash
# Комментарий-итог (JSON внутри блока ```json)
gh api repos/Sant0shiq/FitnesApp/issues/<PR>/comments \
  --jq '.[] | select(.body | contains("<!-- forma-autobots-status -->")) | .body'
# Review Gemini
gh api repos/Sant0shiq/FitnesApp/pulls/<PR>/reviews --jq '.[] | {user: .user.login, body}'
# Прогоны CI для ветки бота
gh api "repos/Sant0shiq/FitnesApp/actions/runs?branch=claude/issue-<N>" \
  --jq '.workflow_runs[] | {name, conclusion, html_url}'
```

## ChatGPT

Проверено по справке OpenAI (октябрь 2026):

- У ChatGPT есть приложение GitHub, оно **только читает** репозитории
  («только чтение для анализа и поиска кода»); писать и пушить через него нельзя.
  Документировано чтение кода, README и документации. Чтение комментариев и review PR в справке **не описано**:
  это нужно проверить на нашем репозитории.
  Источник: https://help.openai.com/en/articles/11145903-connecting-github-to-chatgpt
- **Задачи по расписанию** (Scheduled tasks) могут использовать подключённые приложения, включая GitHub.
  Платные планы: повтор не чаще раза в час; Free: не чаще раза в день.
- **Задачи по событиям** (event-triggered, на вебхуках) на Plus/Pro/Business/Enterprise/Edu
  умеют реагировать на поддерживаемую активность PR в подключённом репозитории github.com
  (например, PR открыт, готов к ревью, закрыт). Лимит — 30 запусков в час.
  Источник: https://help.openai.com/en/articles/10291617-scheduled-tasks-in-chatgpt

Чего нет: GitHub Actions не может сам вызвать ChatGPT или отправить ему вебхук. Запуск идёт только со стороны ChatGPT
(по расписанию или по событию PR). OpenAI API — это отдельный платный продукт, к ChatGPT-чату он не подключается.

### Рекомендуемая настройка (делает владелец в ChatGPT)

1. Settings → Apps → GitHub: подключить и выдать доступ к `Sant0shiq/FitnesApp`.
2. Проверить вручную в чате: «Прочитай комментарии PR #<N> в Sant0shiq/FitnesApp». Если комментарии недоступны,
   скажите Claude: результаты можно дополнительно записывать файлом в отдельную ветку отчётов.
3. Создать задачу. Событие «PR открыт» срабатывает раньше, чем Gemini закончит проверку,
   поэтому надёжнее задача по расписанию (например, раз в час или утром):

```
Ты архитектор проекта Forma AI (репозиторий Sant0shiq/FitnesApp). Через GitHub-приложение
посмотри открытые PR. Для каждого PR найди комментарий «Forma AI AutoBots: статус проверок»
(JSON schema forma-autobots-status/v1) и review Gemini. Кратко по-русски: что меняет PR,
вердикт Gemini, упавшие проверки, что нужно от владельца. Ничего не мержи и не предлагай
мержить без проверки владельца. Если данных нет — так и напиши.
```

ChatGPT может только читать: решения и ответы владелец по-прежнему пишет в GitHub или передаёт Claude.
