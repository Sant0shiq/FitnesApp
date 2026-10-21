# AutoBots autofix — smoke test

Этот документ создан для проверки конвейера Forma AI AutoBots (issue #19).
Он не влияет на код приложения, workflows или пользовательские данные.

Цель теста:
1. Claude AutoBot по issue создаёт этот файл в ветке `claude/issue-19` и открывает PR.
2. Gemini проводит автоматическое ревью PR.
3. Владелец может оставить в PR комментарий `/claude-fix` с замечанием, чтобы проверить
   цикл autofix (см. `docs/AUTOBOTS_SETUP.md`): Claude правит строку ниже, а
   отдельное задание без AI проверяет патч и делает push в ветку PR.

PR не сливается автоматически: merge выполняет только владелец.

Autofix smoke test: initial version
Autofix smoke test: verified second revision
