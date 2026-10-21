"""Тесты gate для Claude autofix. Сеть подменена: GitHub API — заглушка, AI не вызывается."""
import json
import os
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import autobots_autofix_gate as gate  # noqa: E402

REPO = "Sant0shiq/FitnesApp"
OWNER = "Sant0shiq"


def event(body="/claude-fix поправь подпись", login=OWNER, user_type="User", labels=(), pr=True, action="created"):
    issue = {"number": 21, "labels": [{"name": n} for n in labels]}
    if pr:
        issue["pull_request"] = {"url": "https://api.github.com/repos/x/pulls/21"}
    return {"action": action, "issue": issue,
            "comment": {"body": body, "user": {"login": login, "type": user_type}}}


GEMINI = "## 🤖 Forma AI AutoBots: Gemini review\n\nВЕРДИКТ: ЕСТЬ ЗАМЕЧАНИЯ\n- нет теста"


def fake_github(pr=None, rounds=0, reviews=()):
    pull = {"state": "open", "draft": False,
            "head": {"ref": "claude/issue-7", "sha": "abc123", "repo": {"full_name": REPO}}}
    pull.update(pr or {})
    commits = [{"commit": {"message": "Claude AutoBot: autofix\n\nAutoBots-Autofix-Round: %d" % (i + 1)}}
               for i in range(rounds)] + [{"commit": {"message": "Claude AutoBot: issue #7"}}]
    calls = []

    def github(path):
        calls.append(path)
        if path.endswith("/commits?per_page=100"):
            return commits
        if path.endswith("/reviews?per_page=100"):
            return list(reviews)
        return pull
    return github, calls


class GateTests(unittest.TestCase):
    def decide(self, ev, **kw):
        github, calls = fake_github(**kw)
        with mock.patch.object(gate, "github", github):
            return gate.decide(ev, REPO, OWNER), calls

    def test_owner_command_on_autobot_pr_runs_round_one(self):
        out, _ = self.decide(event())
        self.assertEqual((out["run"], out["pr"], out["branch"], out["head_sha"], out["round"]),
                         ("true", "21", "claude/issue-7", "abc123", "1"))

    def test_label_without_command_also_runs(self):
        out, _ = self.decide(event(body="Переименуй кнопку", labels=["autobots-autofix"]))
        self.assertEqual(out["run"], "true")

    def test_plain_comment_without_command_or_label_is_ignored_silently(self):
        out, calls = self.decide(event(body="Выглядит хорошо"))
        self.assertEqual((out["run"], out["notify"]), ("false", "false"))
        self.assertEqual(calls, [], "без команды GitHub API не вызывается")

    def test_not_owner_is_rejected(self):
        out, calls = self.decide(event(login="someone-else"))
        self.assertEqual(out["run"], "false")
        self.assertEqual(calls, [])

    def test_bots_are_rejected_even_with_command(self):
        for login, kind in [("github-actions[bot]", "Bot"), (OWNER, "Bot"), ("forma[bot]", "User")]:
            out, calls = self.decide(event(login=login, user_type=kind))
            self.assertEqual(out["run"], "false", login)
            self.assertEqual(out["notify"], "false", "ботам не отвечаем — иначе возможен цикл")
            self.assertEqual(calls, [])

    def test_automation_marker_comment_is_rejected(self):
        out, _ = self.decide(event(body="<!-- forma-autobots-autofix --> /claude-fix"))
        self.assertEqual((out["run"], out["notify"]), ("false", "false"))

    def test_issue_comment_and_edited_comment_are_ignored(self):
        for ev in (event(pr=False), event(action="edited")):
            out, calls = self.decide(ev)
            self.assertEqual(out["run"], "false")
            self.assertEqual(calls, [])

    def test_closed_or_draft_pr_is_rejected_with_explanation(self):
        for pr in ({"state": "closed"}, {"draft": True}):
            out, _ = self.decide(event(), pr=pr)
            self.assertEqual((out["run"], out["notify"]), ("false", "true"))

    def test_only_claude_branches_of_this_repo(self):
        cases = [
            {"head": {"ref": "fix/autobots-gemini-retry", "sha": "a", "repo": {"full_name": REPO}}},
            {"head": {"ref": "main", "sha": "a", "repo": {"full_name": REPO}}},
            {"head": {"ref": "claude/issue-7", "sha": "a", "repo": {"full_name": "evil/FitnesApp"}}},
            {"head": {"ref": "claude/issue-7x", "sha": "a", "repo": {"full_name": REPO}}},
        ]
        for pr in cases:
            out, _ = self.decide(event(), pr=pr)
            self.assertEqual((out["run"], out["notify"]), ("false", "true"), pr)

    def test_label_rejection_does_not_spam_comments(self):
        # Без явной команды отказ не комментируется: обычные комментарии владельца не порождают ответы.
        out, _ = self.decide(event(body="ок", labels=["autobots-autofix"]), pr={"state": "closed"})
        self.assertEqual((out["run"], out["notify"]), ("false", "false"))

    def test_round_counter_and_limit(self):
        out, _ = self.decide(event(), rounds=2)
        self.assertEqual((out["run"], out["round"]), ("true", "3"))
        out, _ = self.decide(event(), rounds=3)
        self.assertEqual((out["run"], out["notify"]), ("false", "true"))
        self.assertIn("лимит", out["reason"])
        # Метка не обходит лимит.
        out, _ = self.decide(event(body="ещё", labels=["autobots-autofix"]), rounds=3)
        self.assertEqual(out["run"], "false")


class MainTests(unittest.TestCase):
    def run_main(self, ev, github):
        with tempfile.TemporaryDirectory() as tmp:
            event_path, output, feedback = (os.path.join(tmp, n) for n in ("event.json", "out", "feedback.md"))
            with open(event_path, "w", encoding="utf-8") as f:
                json.dump(ev, f)
            env = {"GITHUB_EVENT_PATH": event_path, "GITHUB_REPOSITORY": REPO, "GITHUB_OUTPUT": output,
                   "FEEDBACK_FILE": feedback, "GH_TOKEN": "test-token"}
            with mock.patch.dict(os.environ, env), mock.patch.object(gate, "github", github), \
                    mock.patch("builtins.print"):
                self.assertEqual(gate.main(), 0)
            lines = dict(line.split("=", 1) for line in Path(output).read_text(encoding="utf-8").splitlines())
            text = Path(feedback).read_text(encoding="utf-8") if os.path.exists(feedback) else None
            return lines, text

    def test_feedback_file_written_only_when_running(self):
        github, _ = fake_github()
        out, text = self.run_main(event(body="/claude-fix\nисправь отступ"), github)
        self.assertEqual(out["run"], "true")
        self.assertIn("/claude-fix\nисправь отступ", text)
        self.assertNotIn("Gemini", text)
        out, text = self.run_main(event(body="без команды"), github)
        self.assertEqual(out["run"], "false")
        self.assertIsNone(text)

    def test_feedback_is_truncated(self):
        github, _ = fake_github(reviews=[{"user": {"login": "github-actions[bot]"}, "body": GEMINI + "y" * 20000}])
        _, text = self.run_main(event(body="/claude-fix " + "z" * 20000), github)
        self.assertEqual(text.count("z"), gate.MAX_FEEDBACK - len("/claude-fix "))
        self.assertLess(len(text), gate.MAX_FEEDBACK + gate.MAX_GEMINI + 500)

    def test_latest_gemini_review_from_bot_is_added(self):
        reviews = [
            {"user": {"login": "github-actions[bot]"}, "body": GEMINI.replace("нет теста", "старое")},
            {"user": {"login": "intruder"}, "body": GEMINI.replace("нет теста", "подделка")},
            {"user": {"login": "github-actions[bot]"}, "body": GEMINI},
            {"user": {"login": "github-actions[bot]"}, "body": "## другое ревью"},
        ]
        github, _ = fake_github(reviews=reviews)
        _, text = self.run_main(event(body="/claude-fix исправь замечания Gemini"), github)
        self.assertIn("нет теста", text)
        self.assertNotIn("старое", text)
        self.assertNotIn("подделка", text)

    def test_gemini_load_error_does_not_block_run(self):
        base, _ = fake_github()

        def github(path):
            if "/reviews" in path:
                raise RuntimeError("GitHub API HTTP 500")
            return base(path)
        out, text = self.run_main(event(), github)
        self.assertEqual(out["run"], "true")
        self.assertIn("/claude-fix", text)

    def test_reason_with_newlines_cannot_inject_outputs(self):
        def github(path):
            raise RuntimeError("GitHub API HTTP 502\nrun=true")
        out, _ = self.run_main(event(), github)
        self.assertEqual(out["run"], "false")

    def test_github_api_error_means_no_run(self):
        def github(path):
            raise RuntimeError("GitHub API HTTP 502")
        out, text = self.run_main(event(), github)
        self.assertEqual((out["run"], out["notify"]), ("false", "false"))
        self.assertIsNone(text)


if __name__ == "__main__":
    unittest.main()
