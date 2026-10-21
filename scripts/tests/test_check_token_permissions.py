"""Тесты проверки прав GITHUB_TOKEN. GitHub API — заглушка, сеть не используется."""
import io
import json
import os
import sys
import unittest
import urllib.error
from contextlib import redirect_stdout
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import autobots_check_token_permissions as check  # noqa: E402

LOG = ("2026-10-21T15:00:10.1Z ##[group]GITHUB_TOKEN Permissions\n"
       "2026-10-21T15:00:10.1Z Contents: read\n"
       "2026-10-21T15:00:10.1Z Issues: read\n"
       "2026-10-21T15:00:10.1Z Metadata: read\n"
       "2026-10-21T15:00:10.1Z ##[endgroup]\n")
EXPECTED = "Contents:read,Issues:read,Metadata:read"
ENV = {"GITHUB_REPOSITORY": "o/r", "GITHUB_RUN_ID": "1", "GITHUB_RUN_ATTEMPT": "1", "GH_TOKEN": "t"}


def api(responses):
    """responses: список (status, log) для последовательных попыток; status — статус задания,
    log — текст лога, или int (HTTP-код ошибки при скачивании лога)."""
    state = {"i": -1}

    def request(url):
        if url.endswith("/jobs?per_page=100"):
            state["i"] = min(state["i"] + 1, len(responses) - 1)
            status = responses[state["i"]][0]
            return json.dumps({"jobs": [{"name": "generate", "id": 7, "status": status},
                                        {"name": "verify-generate", "id": 8, "status": "in_progress"}]}).encode()
        log = responses[state["i"]][1]
        if isinstance(log, int):
            raise urllib.error.HTTPError(url, log, "err", {}, None)
        return log.encode()
    return request


class CheckTests(unittest.TestCase):
    def run_check(self, responses, expected=EXPECTED):
        sleeps = []
        out = io.StringIO()
        with mock.patch.dict(os.environ, ENV), mock.patch.object(check, "request", api(responses)), \
                mock.patch.object(check, "sleep", sleeps.append), \
                mock.patch.object(sys, "argv", ["x", "generate", expected]), redirect_stdout(out):
            try:
                check.main()
                code = 0
            except SystemExit as e:
                code = e.code
        return code, sleeps, out.getvalue()

    def test_completed_job_with_matching_permissions_passes(self):
        code, sleeps, out = self.run_check([("completed", LOG)])
        self.assertEqual((code, sleeps), (0, []))
        self.assertIn("OK", out)

    def test_waits_while_previous_job_still_shown_as_running(self):
        # Ошибка run 39621828696: generate ещё «in_progress» в API, хотя verify уже стартовал.
        code, sleeps, _ = self.run_check([("in_progress", None), ("in_progress", None), ("completed", LOG)])
        self.assertEqual(code, 0)
        self.assertEqual(sleeps, [5, 10])

    def test_waits_for_log_upload(self):
        code, sleeps, _ = self.run_check([("completed", 404), ("completed", "2026Z partial\n"), ("completed", LOG)])
        self.assertEqual(code, 0)
        self.assertEqual(len(sleeps), 2)

    def test_gives_up_after_budget(self):
        code, sleeps, out = self.run_check([("in_progress", None)])
        self.assertEqual(code, 1)
        self.assertEqual(sleeps, list(check.WAIT_DELAYS))
        self.assertLessEqual(sum(sleeps), 120, "укладывается в timeout-minutes: 3 задания verify")
        self.assertIn("ещё не завершено", out)

    def test_wrong_permissions_fail_immediately_without_retry(self):
        extra = LOG.replace("Metadata: read", "Metadata: read\n2026-10-21T15:00:10.1Z PullRequests: write")
        code, sleeps, out = self.run_check([("completed", extra)])
        self.assertEqual((code, sleeps), (1, []))
        self.assertIn("не совпадают", out)

    def test_missing_permission_fails(self):
        code, _, _ = self.run_check([("completed", LOG)], expected=EXPECTED + ",Actions:read")
        self.assertEqual(code, 1)

    def test_other_http_errors_are_not_retried(self):
        with self.assertRaises(urllib.error.HTTPError):
            self.run_check([("completed", 403)])


if __name__ == "__main__":
    unittest.main()
