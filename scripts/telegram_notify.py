#!/usr/bin/env python3
"""Post safe, concise GitHub activity notifications to Telegram.

Required env: TELEGRAM_BOT_TOKEN, TELEGRAM_CHAT_ID, GITHUB_EVENT_PATH,
GITHUB_EVENT_NAME, GITHUB_REPOSITORY. No external dependencies.

FORMA_NOTIFY=gemini_review: итог Gemini review из файла GEMINI_RESULT
(пишет autobots_gemini_review.py), плюс PR_NUMBER и RUN_URL.
FORMA_NOTIFY=message: готовый текст NOTIFY_TEXT (например, итог Claude autofix) и RUN_URL.
"""
import json
import os
import sys
import urllib.error
import urllib.parse
import urllib.request

def gemini_review_lines(repo):
    """Итог Gemini review. Текст ревью — недоверенный, отправляется как plain text."""
    pr = os.environ.get("PR_NUMBER", "?")
    run_url = os.environ.get("RUN_URL", "")
    try:
        with open(os.environ.get("GEMINI_RESULT", ""), encoding="utf-8") as f:
            result = json.load(f)
    except (OSError, ValueError):
        result = {"status": "failed", "reason": "ревьюер не записал результат"}
    status = result.get("status")
    lines = ["Forma AI | Gemini review", repo]
    # Явно различаем: опубликовано / пропущено (не ошибка) / не выполнено (ошибка).
    if status == "posted":
        lines += ["✅ Gemini review опубликован",
                  f"PR #{pr}: {str(result.get('pr_title', ''))[:180]}",
                  f"Вердикт: {result.get('verdict', 'не распознан')}",
                  str(result.get("review_url", "")),
                  "", str(result.get("excerpt", ""))[:700]]
    elif status == "skipped":
        lines += ["⚪ Gemini review пропущен (это не ошибка)",
                  f"PR #{pr}: ревью пропущено", str(result.get("reason", ""))[:300], run_url]
    else:
        lines += ["❌ Gemini review НЕ выполнен (ошибка)",
                  f"PR #{pr}: ревью НЕ выполнено", str(result.get("reason", ""))[:300]]
        if result.get("attempts"):
            lines.append(f"Попыток запроса к Gemini: {result['attempts']}")
        lines.append(run_url)
    return lines

def main():
    token = os.environ.get("TELEGRAM_BOT_TOKEN", "")
    chat_id = os.environ.get("TELEGRAM_CHAT_ID", "")
    if not token or not chat_id:
        print("Telegram not configured: add TELEGRAM_BOT_TOKEN and TELEGRAM_CHAT_ID as Actions secrets.")
        return 0

    repo = os.environ.get("GITHUB_REPOSITORY", "Sant0shiq/FitnesApp")
    if os.environ.get("FORMA_NOTIFY") == "gemini_review":
        return send(token, chat_id, "\n".join(str(x) for x in gemini_review_lines(repo)))
    if os.environ.get("FORMA_NOTIFY") == "message":
        # Готовый текст от доверенного шага workflow (например, итог Claude autofix).
        text = os.environ.get("NOTIFY_TEXT", "")[:1500]
        return send(token, chat_id, "\n".join(x for x in ["Forma AI | AutoBots", repo, text,
                                                          os.environ.get("RUN_URL", "")] if x))

    with open(os.environ["GITHUB_EVENT_PATH"], encoding="utf-8") as f:
        event = json.load(f)
    kind = os.environ.get("GITHUB_EVENT_NAME", "")
    action = event.get("action", "")
    lines = ["Forma AI | GitHub", repo]

    if kind == "issues":
        issue = event.get("issue", {})
        if action not in ("opened", "closed", "reopened"):
            return 0
        lines += [f"Задача #{issue.get('number')}: {action}", str(issue.get("title", ""))[:180], issue.get("html_url", "")]
    elif kind == "pull_request":
        pr = event.get("pull_request", {})
        if action not in ("opened", "reopened", "ready_for_review", "closed"):
            return 0
        state = "merged" if pr.get("merged") else action
        lines += [f"PR #{pr.get('number')}: {state}", str(pr.get("title", ""))[:180], pr.get("html_url", "")]
    elif kind == "pull_request_review":
        if action != "submitted":
            return 0
        pr = event.get("pull_request", {})
        review = event.get("review", {})
        lines += [f"Ревью PR #{pr.get('number')}: {review.get('state', 'submitted')}",
                  f"Автор: {review.get('user', {}).get('login', '?')}",
                  review.get("html_url", pr.get("html_url", ""))]
    elif kind == "workflow_run":
        run = event.get("workflow_run", {})
        if action != "completed":
            return 0
        lines += [f"Сборка: {run.get('conclusion', 'unknown')}",
                  str(run.get("name", ""))[:180], run.get("html_url", "")]
    elif kind == "workflow_dispatch":
        lines += ["Тестовое уведомление: связь GitHub → Telegram работает.",
                  f"https://github.com/{repo}/actions"]
    else:
        return 0

    return send(token, chat_id, "\n".join(str(x) for x in lines if x))

def send(token, chat_id, body):
    body = body[:4000]  # лимит Telegram — 4096 символов
    url = f"https://api.telegram.org/bot{token}/sendMessage"
    data = urllib.parse.urlencode({"chat_id": chat_id, "text": body, "disable_web_page_preview": "true"}).encode()
    req = urllib.request.Request(url, data=data, method="POST")
    try:
        with urllib.request.urlopen(req, timeout=15) as resp:
            result = json.load(resp)
            if not result.get("ok"):
                print("Telegram API did not accept message", file=sys.stderr)
                return 1
    except urllib.error.HTTPError as exc:
        # Do not log the request URL or exception string: URL contains the bot token.
        # Only print the HTTP status and a safe, fixed interpretation.
        hints = {
            400: "Bad Request: verify TELEGRAM_CHAT_ID and that the bot was started.",
            401: "Unauthorized: verify the current TELEGRAM_BOT_TOKEN.",
            403: "Forbidden: the bot may be blocked or unable to message this chat.",
            404: "Not Found: verify the bot token.",
            429: "Rate limited: retry later.",
        }
        print(f"Telegram HTTP {exc.code}: {hints.get(exc.code, 'Request rejected by Telegram.')}", file=sys.stderr)
        return 1
    except (urllib.error.URLError, ValueError) as exc:
        print(f"Telegram delivery failed: {type(exc).__name__}", file=sys.stderr)
        return 1
    print("Telegram notification delivered.")
    return 0

if __name__ == "__main__":
    sys.exit(main())
