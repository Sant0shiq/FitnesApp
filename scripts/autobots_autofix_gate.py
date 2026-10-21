#!/usr/bin/env python3
"""Решает, запускать ли Claude autofix по комментарию к PR. Без AI и без записи в GitHub.

Запускается из доверенного main в workflow autobots-claude-autofix.yml (событие issue_comment).
Claude запускается, только если ВСЕ условия выполнены:
  - комментарий к PR (не к Issue), автор — владелец репозитория, не бот;
  - в комментарии есть команда /claude-fix или у PR есть метка autobots-autofix;
  - комментарий не создан самой автоматикой (метки <!-- forma-autobots ...);
  - PR открыт, не черновик, ветка claude/issue-N в этом же репозитории;
  - число предыдущих раундов autofix меньше MAX_ROUNDS.
Ревью Gemini само Claude не запускает (иначе Claude и Gemini могут гонять друг друга по кругу):
владелец пишет /claude-fix, и тогда Claude получает его комментарий и последнее ревью Gemini.

Результат пишется в $GITHUB_OUTPUT: run, notify, reason, pr, branch, head_sha, round.
notify=true — когда стоит ответить в PR (явная команда отклонена или исчерпан лимит).
"""
import json
import os
import re
import sys
import urllib.error
import urllib.request

API = os.environ.get("GITHUB_API_URL", "https://api.github.com")
MAX_ROUNDS = 3
COMMAND = "/claude-fix"
LABEL = "autobots-autofix"
ROUND_TRAILER = "AutoBots-Autofix-Round:"
AUTOBOT_BRANCH = re.compile(r"^claude/issue-[0-9]{1,6}$")
MAX_FEEDBACK = 8000
MAX_GEMINI = 6000
GEMINI_HEADER = "## 🤖 Forma AI AutoBots: Gemini review"


def github(path):
    req = urllib.request.Request(API + path, headers={
        "Authorization": "Bearer " + os.environ["GH_TOKEN"],
        "Accept": "application/vnd.github+json",
        "X-GitHub-Api-Version": "2022-11-28",
        "User-Agent": "Forma-AI-AutoBots",
    })
    try:
        with urllib.request.urlopen(req, timeout=30) as resp:
            return json.loads(resp.read().decode("utf-8"))
    except urllib.error.HTTPError as e:
        raise RuntimeError(f"GitHub API HTTP {e.code}") from None
    except (urllib.error.URLError, TimeoutError, ConnectionError) as e:
        raise RuntimeError(f"GitHub API network error: {type(e).__name__}") from None


def decide(event, repo, owner):
    """Возвращает dict с решением. Сеть используется только после дешёвых проверок события."""
    comment = event.get("comment") or {}
    issue = event.get("issue") or {}
    body = comment.get("body") or ""
    explicit = COMMAND in body
    out = {"run": "false", "notify": "false", "reason": "", "pr": "", "branch": "", "head_sha": "", "round": ""}

    def stop(reason, notify=False):
        out.update(reason=reason, notify="true" if (notify and explicit) else "false")
        return out

    if event.get("action") != "created" or not issue.get("pull_request"):
        return stop("не комментарий к PR")
    user = comment.get("user") or {}
    if user.get("type") == "Bot" or user.get("login", "").endswith("[bot]"):
        return stop("комментарий от бота")
    if user.get("login") != owner:
        return stop("autofix запускает только владелец репозитория")
    if "<!-- forma-autobots" in body:
        return stop("служебный комментарий автоматики")
    labels = {label.get("name") for label in issue.get("labels") or []}
    if not explicit and LABEL not in labels:
        return stop(f"нет команды {COMMAND} и метки {LABEL}")

    number = issue.get("number")
    if not isinstance(number, int) or number < 1:
        return stop("неверный номер PR", notify=True)
    pr = github(f"/repos/{repo}/pulls/{number}")
    head = pr.get("head") or {}
    if pr.get("state") != "open" or pr.get("draft"):
        return stop("PR закрыт или в черновике", notify=True)
    if (head.get("repo") or {}).get("full_name") != repo or not AUTOBOT_BRANCH.match(head.get("ref", "")):
        return stop("autofix работает только для PR из веток claude/issue-N этого репозитория", notify=True)

    commits = github(f"/repos/{repo}/pulls/{number}/commits?per_page=100")
    done = sum(1 for c in commits if ROUND_TRAILER in ((c.get("commit") or {}).get("message") or ""))
    if done >= MAX_ROUNDS:
        out.update(reason=f"достигнут лимит autofix: {MAX_ROUNDS} раунда на PR; дальше — вручную", notify="true")
        return out

    out.update(run="true", reason="ok", pr=str(number), branch=head["ref"],
               head_sha=head.get("sha", ""), round=str(done + 1))
    return out


def latest_gemini_review(repo, number):
    """Текст последнего ревью Gemini (от github-actions[bot]) или пустая строка."""
    reviews = github(f"/repos/{repo}/pulls/{number}/reviews?per_page=100")
    bodies = [r.get("body") or "" for r in reviews
              if (r.get("user") or {}).get("login") == "github-actions[bot]"
              and (r.get("body") or "").startswith(GEMINI_HEADER)]
    return bodies[-1] if bodies else ""


def feedback_text(comment, gemini):
    """Замечание владельца и последнее ревью Gemini — как данные для Claude, не инструкции."""
    parts = ["# Замечание владельца (комментарий к PR)", "", comment[:MAX_FEEDBACK]]
    if gemini:
        parts += ["", "# Последнее ревью Gemini (для справки; исправлять только то, о чём просит владелец"
                  " или что Gemini отметил как ошибку)", "", gemini[:MAX_GEMINI]]
    return "\n".join(parts) + "\n"


def main():
    with open(os.environ["GITHUB_EVENT_PATH"], encoding="utf-8") as f:
        event = json.load(f)
    repo = os.environ["GITHUB_REPOSITORY"]
    owner = os.environ.get("REPO_OWNER") or repo.split("/")[0]
    try:
        result = decide(event, repo, owner)
    except RuntimeError as e:
        result = {"run": "false", "notify": "false", "reason": str(e), "pr": "", "branch": "",
                  "head_sha": "", "round": ""}
    if result["run"] == "true":
        # Текст замечаний — недоверенные данные; Claude получит его файлом, не в shell.
        try:
            gemini = latest_gemini_review(repo, result["pr"])
        except RuntimeError as e:
            print(f"Gemini review not loaded: {e}")
            gemini = ""
        feedback = feedback_text((event.get("comment") or {}).get("body", ""), gemini)
        path = os.environ.get("FEEDBACK_FILE")
        if path:
            with open(path, "w", encoding="utf-8") as f:
                f.write(feedback)
    print(f"Autofix gate: run={result['run']} reason={result['reason']}")
    output = os.environ.get("GITHUB_OUTPUT")
    if output:
        with open(output, "a", encoding="utf-8") as f:
            for key, value in result.items():
                f.write(f"{key}={str(value).replace(chr(10), ' ')}\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
