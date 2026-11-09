"""Тесты Gemini reviewer и уведомления Telegram на mock API (сеть не используется).

Запуск: python3 -m unittest discover -s scripts/tests -v
"""
import contextlib
import importlib.util
import io
import json
import os
import tempfile
import unittest
import urllib.error
import urllib.parse
from datetime import datetime, timezone
from pathlib import Path
from unittest import mock

SCRIPTS = Path(__file__).resolve().parents[1]
REPO = "Sant0shiq/FitnesApp"
GEMINI_KEY = "test-gemini-key-must-not-leak"
MARKER = "<!-- forma-autobots-gemini:auto sha=704516e0aaaa -->"
MARKER_STATUS = "<!-- forma-autobots-status -->"
GEMINI_TEXT = "ВЕРДИКТ: БЕЗ КРИТИЧНЫХ ЗАМЕЧАНИЙ\nЗамечаний нет."


def load(name, env):
    with mock.patch.dict(os.environ, env, clear=False):
        spec = importlib.util.spec_from_file_location(f"{name}_under_test", SCRIPTS / f"{name}.py")
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
    return module


class FakeResponse:
    def __init__(self, data):
        self._data = json.dumps(data).encode("utf-8")

    def read(self):
        return self._data

    def __enter__(self):
        return self

    def __exit__(self, *exc):
        return False


def http_error(code, message="error", headers=None):
    body = io.BytesIO(json.dumps({"error": {"message": message}}).encode("utf-8"))
    return urllib.error.HTTPError("https://hidden.example", code, message, headers or {}, body)


class FakeApis:
    """GitHub + Gemini. gemini_script — ответы Gemini по очереди: dict или исключение."""

    def __init__(self, gemini_script, reviews=None, head_ref="claude/issue-12"):
        self.gemini_script = list(gemini_script)
        self.reviews = list(reviews or [])
        self.head_ref = head_ref
        self.head_sha = "704516e0aaaa"
        self.gemini_calls = 0
        self.posted_reviews = []
        self.timeouts = []
        self.comments = []          # комментарии PR (issue comments)
        self.comment_writes = []    # ("POST" | "PATCH", id)

    def urlopen(self, req, timeout=None):
        url, method = req.full_url, req.get_method()
        if url.startswith("https://generativelanguage.googleapis.com/"):
            self.gemini_calls += 1
            self.timeouts.append(timeout)
            item = self.gemini_script.pop(0)
            if isinstance(item, Exception):
                raise item
            return FakeResponse(item)
        path = url.replace("https://api.github.com", "")
        if path.endswith("/issues/14/comments?per_page=100"):
            return FakeResponse(self.comments)
        if method == "POST" and path.endswith("/issues/14/comments"):
            comment = {"id": 100 + len(self.comments), "user": {"login": "github-actions[bot]"},
                       "body": json.loads(req.data.decode("utf-8"))["body"]}
            self.comments.append(comment)
            self.comment_writes.append(("POST", comment["id"]))
            return FakeResponse(comment)
        if method == "PATCH" and "/issues/comments/" in path:
            comment_id = int(path.rsplit("/", 1)[1])
            comment = next(c for c in self.comments if c["id"] == comment_id)
            comment["body"] = json.loads(req.data.decode("utf-8"))["body"]
            self.comment_writes.append(("PATCH", comment_id))
            return FakeResponse(comment)
        if method == "POST" and path.endswith("/reviews"):
            body = json.loads(req.data.decode("utf-8"))["body"]
            self.posted_reviews.append(body)
            self.reviews.append({"user": {"login": "github-actions[bot]"}, "body": body})
            return FakeResponse({"html_url": f"https://github.com/{REPO}/pull/14#review-{len(self.reviews)}"})
        if path.endswith("/reviews?per_page=100"):
            return FakeResponse(self.reviews)
        if path.endswith("/files?per_page=100"):
            return FakeResponse([{"filename": "docs/a.md", "patch": "+text"}])
        if path.endswith("/pulls/14"):
            return FakeResponse({"state": "open", "draft": False, "title": "Claude AutoBot: issue #12",
                                 "head": {"ref": self.head_ref, "sha": self.head_sha, "repo": {"full_name": REPO}}})
        raise AssertionError(f"unexpected request {method} {path}")


def gemini_ok(text=GEMINI_TEXT):
    return {"candidates": [{"content": {"parts": [{"text": text}]}}]}


class GeminiReviewTests(unittest.TestCase):
    def run_review(self, apis, trigger="autobots", clock=None):
        result_file = Path(tempfile.mkdtemp()) / "gemini-result.json"
        module = load("autobots_gemini_review", {
            "GITHUB_REPOSITORY": REPO, "GITHUB_TOKEN": "test-github-token", "GEMINI_API_KEY": GEMINI_KEY,
            "PR_NUMBER": "14", "REVIEW_TRIGGER": trigger, "RESULT_FILE": str(result_file),
            "RUN_URL": f"https://github.com/{REPO}/actions/runs/7",
        })
        sleeps = []
        module.sleep = sleeps.append
        module.jitter = lambda: 0.5
        if clock is not None:
            module.monotonic = clock
        out, err = io.StringIO(), io.StringIO()
        with mock.patch("urllib.request.urlopen", apis.urlopen), \
                contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            code = 1
            try:
                code = module.main()
            except RuntimeError as e:
                module.record("failed", str(e))
            finally:
                module.save_result()
            module.upsert_status_comment()
        logs = out.getvalue() + err.getvalue()
        self.assertNotIn(GEMINI_KEY, logs, "API-ключ попал в лог")
        self.assertNotIn("test-github-token", logs)
        self.assertNotIn(GEMINI_KEY, result_file.read_text(encoding="utf-8"))
        return code, json.loads(result_file.read_text(encoding="utf-8")), sleeps, logs

    def test_503_then_success_posts_one_review(self):
        apis = FakeApis([http_error(503, "overloaded"), gemini_ok()])
        code, result, sleeps, _ = self.run_review(apis)
        self.assertEqual(code, 0)
        self.assertEqual(result["status"], "posted")
        self.assertEqual(result["attempts"], 2)
        self.assertEqual(apis.gemini_calls, 2)
        self.assertEqual(sleeps, [5.5])                 # 5 с backoff + 0.5 jitter
        self.assertEqual(len(apis.posted_reviews), 1)

    def test_429_then_success_respects_retry_after(self):
        apis = FakeApis([http_error(429, "quota", {"Retry-After": "7"}), gemini_ok()])
        code, result, sleeps, _ = self.run_review(apis)
        self.assertEqual(result["status"], "posted")
        self.assertEqual(result["attempts"], 2)
        self.assertEqual(sleeps, [7.0])

    def test_five_503_fail_without_posting_review(self):
        apis = FakeApis([http_error(503)] * 5)
        code, result, sleeps, _ = self.run_review(apis)
        self.assertEqual(code, 1)
        self.assertEqual(result["status"], "failed")
        self.assertEqual(result["http_status"], 503)
        self.assertEqual(result["attempts"], 5)
        self.assertIn("HTTP 503", result["reason"])
        self.assertIn("попыток: 5", result["reason"])
        self.assertEqual(apis.gemini_calls, 5)
        self.assertEqual(sleeps, [5.5, 10.5, 20.5, 40.5])  # экспоненциальный рост, ~77 с всего
        self.assertEqual(apis.posted_reviews, [], "Пустое ревью не публикуется")

    def test_permanent_errors_are_not_retried(self):
        for status in (400, 401, 403, 404):
            with self.subTest(status=status):
                apis = FakeApis([http_error(status, "denied")])
                code, result, sleeps, _ = self.run_review(apis)
                self.assertEqual(code, 1)
                self.assertEqual(result["http_status"], status)
                self.assertEqual(result["attempts"], 1)
                self.assertEqual(apis.gemini_calls, 1)
                self.assertEqual(sleeps, [])
                self.assertEqual(apis.posted_reviews, [])

    def test_overload_for_a_minute_then_success(self):
        # Как в run 39633518012: несколько 503 подряд, затем модель отвечает.
        apis = FakeApis([http_error(503, "high demand")] * 4 + [gemini_ok()])
        code, result, sleeps, _ = self.run_review(apis)
        self.assertEqual((code, result["status"], result["attempts"]), (0, "posted", 5))
        self.assertLess(sum(sleeps), 180.0)

    def test_retry_after_above_limit_stops_retrying(self):
        apis = FakeApis([http_error(503, headers={"Retry-After": "120"}), gemini_ok()])
        code, result, sleeps, _ = self.run_review(apis)
        self.assertEqual(result["status"], "failed")
        self.assertEqual(result["attempts"], 1)
        self.assertEqual(sleeps, [])

    def test_network_error_is_retried(self):
        apis = FakeApis([urllib.error.URLError("timed out https://hidden.example?key=" + GEMINI_KEY), gemini_ok()])
        code, result, _, logs = self.run_review(apis)
        self.assertEqual(result["status"], "posted")
        self.assertEqual(result["attempts"], 2)

    def test_total_time_budget_limits_retries(self):
        now = [0.0]

        def clock():
            now[0] += 80.0                               # каждая проверка «съедает» 80 с
            return now[0]
        apis = FakeApis([http_error(503), http_error(503), gemini_ok()])
        code, result, sleeps, _ = self.run_review(apis, clock=clock)
        self.assertEqual(result["status"], "failed")
        self.assertLess(result["attempts"], 3)
        for timeout in apis.timeouts:
            self.assertLessEqual(timeout, 100.0)

    def test_second_automatic_run_does_not_duplicate_review(self):
        apis = FakeApis([gemini_ok(), gemini_ok()])
        self.assertEqual(self.run_review(apis)[1]["status"], "posted")
        code, result, _, _ = self.run_review(apis)
        self.assertEqual(code, 0)
        self.assertEqual(result["status"], "skipped")
        self.assertEqual(apis.gemini_calls, 1, "Повтор не обращается к Gemini")
        self.assertEqual(len(apis.posted_reviews), 1)
        self.assertTrue(apis.posted_reviews[0].endswith(MARKER))

    def test_new_commit_after_autofix_gets_exactly_one_new_review(self):
        apis = FakeApis([gemini_ok(), gemini_ok(), gemini_ok()])
        self.run_review(apis)
        apis.head_sha = "abcdef123456"                   # autofix запушил новый коммит
        self.assertEqual(self.run_review(apis)[1]["status"], "posted")
        self.assertEqual(self.run_review(apis)[1]["status"], "skipped")
        self.assertEqual(len(apis.posted_reviews), 2)
        self.assertIn("sha=abcdef123456", apis.posted_reviews[1])
        self.assertEqual(apis.gemini_calls, 2)

    def test_automatic_reviews_are_capped_per_pr(self):
        old = [{"user": {"login": "github-actions[bot]"},
                "body": f"r <!-- forma-autobots-gemini:auto sha=old{i} -->"} for i in range(4)]
        apis = FakeApis([gemini_ok()], reviews=old)
        code, result, _, _ = self.run_review(apis)
        self.assertEqual(result["status"], "skipped")
        self.assertIn("лимит", result["reason"])
        self.assertEqual(apis.gemini_calls, 0)

    def test_failed_run_can_be_retried_automatically(self):
        apis = FakeApis([http_error(503)] * 5 + [gemini_ok()])
        self.assertEqual(self.run_review(apis)[1]["status"], "failed")
        code, result, _, _ = self.run_review(apis)
        self.assertEqual(result["status"], "posted", "После сбоя метки нет, повторный запуск разрешён")
        self.assertEqual(len(apis.posted_reviews), 1)

    def test_manual_run_after_automatic_review_is_allowed(self):
        apis = FakeApis([gemini_ok(), gemini_ok()])
        self.run_review(apis)
        code, result, _, _ = self.run_review(apis, trigger="manual")
        self.assertEqual(result["status"], "posted")
        self.assertEqual(len(apis.posted_reviews), 2)
        self.assertNotIn(MARKER, apis.posted_reviews[1])

    def status_json(self, apis):
        bodies = [c["body"] for c in apis.comments if MARKER_STATUS in c["body"]]
        self.assertEqual(len(bodies), 1, "Ровно один комментарий-итог на PR")
        block = bodies[0].split("```json\n", 1)[1].split("\n```", 1)[0]
        return json.loads(block)

    def test_status_comment_is_created_and_machine_readable(self):
        apis = FakeApis([gemini_ok()])
        self.run_review(apis)
        data = self.status_json(apis)
        self.assertEqual(data["schema"], "forma-autobots-status/v1")
        self.assertEqual(data["pr"], 14)
        self.assertEqual(data["head_sha"], "704516e0aaaa")
        self.assertEqual(data["gemini"]["status"], "posted")
        self.assertEqual(data["gemini"]["verdict"], "БЕЗ КРИТИЧНЫХ ЗАМЕЧАНИЙ")
        self.assertEqual(data["run_url"], f"https://github.com/{REPO}/actions/runs/7")

    def test_status_comment_records_failure_then_is_updated_not_duplicated(self):
        attempts = load("autobots_gemini_review", {"GITHUB_REPOSITORY": REPO, "GITHUB_TOKEN": "t"}).GEMINI_MAX_ATTEMPTS
        apis = FakeApis([http_error(503)] * attempts + [gemini_ok()])
        self.run_review(apis)
        failed = self.status_json(apis)
        self.assertEqual(failed["gemini"]["status"], "failed")
        self.assertEqual(failed["gemini"]["http_status"], 503)
        self.assertEqual(failed["gemini"]["attempts"], attempts)
        self.run_review(apis)
        self.assertEqual(self.status_json(apis)["gemini"]["status"], "posted")
        self.assertEqual([w[0] for w in apis.comment_writes], ["POST", "PATCH"])

    def test_skipped_duplicate_run_does_not_touch_status_comment(self):
        apis = FakeApis([gemini_ok()])
        self.run_review(apis)
        self.run_review(apis)                            # пропуск: ревью уже есть
        self.assertEqual(apis.comment_writes, [("POST", 100)])

    def test_status_comment_ignores_marker_from_other_users(self):
        apis = FakeApis([gemini_ok()])
        apis.comments.append({"id": 1, "user": {"login": "someone"}, "body": MARKER_STATUS})
        self.run_review(apis)
        self.assertEqual(apis.comment_writes[0][0], "POST")
        self.assertEqual(apis.comments[0]["body"], MARKER_STATUS, "Чужой комментарий не редактируется")

    def test_status_comment_failure_does_not_change_result(self):
        apis = FakeApis([gemini_ok()])
        original = apis.urlopen

        def broken_comments(req, timeout=None):
            if "/issues/14/comments" in req.full_url:
                raise http_error(403, "Resource not accessible by integration")
            return original(req, timeout)
        apis.urlopen = broken_comments
        code, result, _, logs = self.run_review(apis)
        self.assertEqual(code, 0)
        self.assertEqual(result["status"], "posted")
        self.assertIn("Status comment not updated", logs)

    def test_parse_retry_after_http_date(self):
        module = load("autobots_gemini_review", {"GITHUB_REPOSITORY": REPO, "GITHUB_TOKEN": "t"})
        self.assertEqual(module.parse_retry_after("12"), 12.0)
        now = datetime(2026, 10, 21, 13, 0, 0, tzinfo=timezone.utc).timestamp()
        self.assertAlmostEqual(module.parse_retry_after("Wed, 21 Oct 2026 13:00:10 GMT", now=now), 10.0)
        self.assertIsNone(module.parse_retry_after("soon"))
        self.assertIsNone(module.parse_retry_after(None))


class TelegramGeminiResultTests(unittest.TestCase):
    def send(self, result):
        path = Path(tempfile.mkdtemp()) / "gemini-result.json"
        path.write_text(json.dumps(result, ensure_ascii=False), encoding="utf-8")
        env = {
            "GITHUB_REPOSITORY": REPO, "TELEGRAM_BOT_TOKEN": "tg-token", "TELEGRAM_CHAT_ID": "42",
            "FORMA_NOTIFY": "gemini_review", "GEMINI_RESULT": str(path), "PR_NUMBER": "14",
            "RUN_URL": f"https://github.com/{REPO}/actions/runs/1",
        }
        return self.deliver(env)

    def deliver(self, env):
        module = load("telegram_notify", env)
        sent = []

        def urlopen(req, timeout=None):
            sent.append(urllib.parse.parse_qs(req.data.decode("utf-8")))
            return FakeResponse({"ok": True})
        # telegram_notify читает окружение в main(), поэтому оно нужно и во время вызова.
        with mock.patch.dict(os.environ, env), mock.patch("urllib.request.urlopen", urlopen), \
                contextlib.redirect_stdout(io.StringIO()):
            code = module.main()
        self.assertEqual(code, 0)
        self.assertEqual(len(sent), 1)
        return sent[0]["text"][0]

    def test_failure_message_has_http_code_and_attempts(self):
        text = self.send({"status": "failed", "reason": "Gemini недоступен: HTTP 503, попыток: 3.",
                          "http_status": 503, "attempts": 3})
        self.assertIn("❌ Gemini review НЕ выполнен (ошибка)", text)
        self.assertIn("PR #14: ревью НЕ выполнено", text)
        self.assertIn("HTTP 503", text)
        self.assertIn("Попыток запроса к Gemini: 3", text)
        self.assertIn("/actions/runs/1", text)

    def test_skipped_message_is_not_reported_as_error(self):
        text = self.send({"status": "skipped", "reason": "автоматическое ревью Gemini для этого PR уже есть"})
        self.assertIn("⚪ Gemini review пропущен (это не ошибка)", text)
        self.assertNotIn("❌", text)
        self.assertNotIn("НЕ выполн", text)

    def test_posted_message_has_verdict_and_link(self):
        text = self.send({"status": "posted", "verdict": "ЕСТЬ ЗАМЕЧАНИЯ", "pr_title": "T",
                          "review_url": "https://github.com/x/pull/14#review-1", "excerpt": "Текст", "attempts": 2})
        self.assertIn("✅ Gemini review опубликован", text)
        self.assertIn("Вердикт: ЕСТЬ ЗАМЕЧАНИЯ", text)
        self.assertIn("#review-1", text)

    def test_autofix_message_mode(self):
        text = self.deliver({
            "GITHUB_REPOSITORY": REPO, "TELEGRAM_BOT_TOKEN": "tg-token", "TELEGRAM_CHAT_ID": "42",
            "FORMA_NOTIFY": "message", "NOTIFY_TEXT": "PR #21: Claude autofix, раунд 1 из 3" + "x" * 5000,
            "RUN_URL": f"https://github.com/{REPO}/actions/runs/2",
        })
        self.assertIn("PR #21: Claude autofix, раунд 1 из 3", text)
        self.assertIn("/actions/runs/2", text, "ссылка на запуск не обрезается длинным текстом")
        self.assertNotIn("tg-token", text)


if __name__ == "__main__":
    unittest.main()
