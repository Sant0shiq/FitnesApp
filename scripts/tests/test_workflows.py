"""Статическая проверка связки workflow: Claude worker → Gemini review → Telegram.

Без сети и без запуска Actions: проверяются условия и параметры в YAML (как текст),
чтобы случайная правка не отключила ревью, не сделала его платным в dry_run
и не позволила сбою Gemini блокировать публикацию PR.
"""
import re
import unittest
from pathlib import Path

WORKFLOWS = Path(__file__).resolve().parents[2] / ".github" / "workflows"


def steps(text):
    """{имя шага: текст шага} для всех шагов файла."""
    parts = re.split(r"\n\s+- name: ", text)
    return {part.split("\n", 1)[0].strip(): part for part in parts[1:]}


def job(text, name):
    match = re.search(rf"\n  {name}:\n(.*?)(?=\n  [a-z][a-z0-9-]*:\n|\Z)", text, re.S)
    assert match, f"job {name} not found"
    return match.group(1)


class WorkerDispatchesGeminiTests(unittest.TestCase):
    def setUp(self):
        self.text = (WORKFLOWS / "autobots-claude-worker.yml").read_text(encoding="utf-8")
        self.step = steps(job(self.text, "publish"))["Start Gemini review for the new PR"]

    def test_runs_only_after_successful_pr_and_not_in_dry_run(self):
        condition = re.search(r"\n\s+if: (.+)", self.step).group(1)
        self.assertIn("steps.pr.outcome == 'success'", condition)
        self.assertIn("steps.pr.outputs.url != ''", condition)
        self.assertIn("!inputs.dry_run", condition, "dry_run должен оставаться бесплатным")

    def test_gemini_failure_does_not_block_publish(self):
        self.assertRegex(self.step, r"\n\s+continue-on-error: true")

    def test_dispatches_trusted_main_with_autobots_trigger(self):
        self.assertIn("gh workflow run autobots-gemini-review.yml", self.step)
        self.assertIn("--ref main", self.step)
        self.assertIn('-f pr_number="$PR_NUMBER"', self.step)
        self.assertIn("-f trigger=autobots", self.step)
        self.assertIn("^[1-9][0-9]{0,5}$", self.step, "номер PR проверяется перед запуском")

    def test_dispatch_step_comes_after_pr_creation(self):
        publish = job(self.text, "publish")
        self.assertLess(publish.index("- name: Open pull request (no merge)"),
                        publish.index("- name: Start Gemini review for the new PR"))

    def test_generate_job_has_no_write_permissions(self):
        generate = job(self.text, "generate")
        block = re.search(r"\n    permissions:\n((?:      .+\n)+)", generate).group(1)
        self.assertNotIn("write", block)


class GeminiWorkflowTests(unittest.TestCase):
    def setUp(self):
        self.text = (WORKFLOWS / "autobots-gemini-review.yml").read_text(encoding="utf-8")

    def test_manual_dispatch_accepts_pr_number_and_trigger(self):
        self.assertRegex(self.text, r"pr_number:\n\s+description: .+\n\s+required: true\n\s+type: string")
        self.assertRegex(self.text, r"trigger:(?:\n\s+#.*)*\n\s+description: .+\n\s+required: false\n"
                                    r"\s+default: manual\n\s+type: choice\n\s+options: \[manual, autobots\]")

    def test_pull_request_event_without_label_is_skipped_by_design(self):
        # Причина статуса «skipped» у PR без метки: ревью только по dispatch или с меткой autobots-review.
        condition = re.search(r"\n    if: (.+)", job(self.text, "review")).group(1)
        self.assertEqual(condition, "github.event_name == 'workflow_dispatch' || "
                                    "contains(github.event.pull_request.labels.*.name, 'autobots-review')")

    def test_minimal_permissions(self):
        self.assertIn("\npermissions: {}\n", self.text)
        block = re.search(r"\n    permissions:\n((?:      .+\n)+)", job(self.text, "review")).group(1)
        scopes = sorted(line.split(":")[0].strip() for line in block.splitlines())
        self.assertEqual(scopes, ["contents", "pull-requests"])
        self.assertRegex(block, r"contents: read")

    def test_one_review_at_a_time_without_cancelling_paid_run(self):
        self.assertRegex(self.text, r"concurrency:\n\s+group: forma-gemini-\$\{\{ github.event.pull_request.number "
                                    r"\|\| inputs.pr_number \}\}\n\s+cancel-in-progress: false")

    def test_trigger_passed_to_script_and_telegram_always_runs(self):
        all_steps = steps(job(self.text, "review"))
        self.assertIn("REVIEW_TRIGGER: ${{ github.event_name == 'workflow_dispatch' && inputs.trigger || 'label' }}",
                      all_steps["Run Gemini reviewer"])
        self.assertRegex(all_steps["Run Gemini reviewer"], r"timeout-minutes: [1-4]\n")
        self.assertRegex(all_steps["Send Gemini result to Telegram"], r"\n\s+if: always\(\)")
        self.assertIn("FORMA_NOTIFY: gemini_review", all_steps["Send Gemini result to Telegram"])


class AutofixWorkflowTests(unittest.TestCase):
    """Claude autofix по замечаниям в PR: без циклов, без лишних платных запусков, без merge."""

    def setUp(self):
        self.text = (WORKFLOWS / "autobots-claude-autofix.yml").read_text(encoding="utf-8")

    def test_only_new_comments_trigger(self):
        self.assertRegex(self.text, r"\non:\n  issue_comment:\n    types: \[created\]\n")
        self.assertNotIn("pull_request_review", self.text)
        self.assertNotIn("schedule:", self.text)

    def test_cheap_owner_filter_before_runner(self):
        condition = re.search(r"\n    if: >-\n((?:      .+\n)+)", job(self.text, "generate")).group(1)
        self.assertIn("github.event.issue.pull_request", condition)
        self.assertIn("github.event.comment.user.login == github.repository_owner", condition)

    def test_claude_runs_only_after_gate(self):
        generate = steps(job(self.text, "generate"))
        claude = generate["Claude Code addresses review feedback (read-only token)"]
        self.assertIn("if: steps.gate.outputs.run == 'true'", claude)
        self.assertIn("--max-turns 12", claude)
        self.assertNotRegex(claude, r"Bash\((?!git (status|diff|log):)", "Claude не получает произвольный shell")
        self.assertIn("python3 scripts/autobots_autofix_gate.py", generate["Decide whether to run Claude (no AI)"])

    def test_queue_not_cancel(self):
        self.assertRegex(self.text, r"concurrency:\n\s+group: forma-claude-autofix-\$\{\{ github.event.issue.number \}\}"
                                    r"\n\s+cancel-in-progress: false")

    def test_split_permissions(self):
        self.assertIn("\npermissions: {}\n", self.text)
        block = re.search(r"\n    permissions:\n((?:      .+\n)+)", job(self.text, "generate")).group(1)
        self.assertNotIn("write", block)
        self.assertNotIn("id-token", block.replace("# id-token", ""))
        self.assertIn('"Contents:read,Metadata:read,PullRequests:read"', job(self.text, "verify-generate"))
        self.assertIn('"Actions:write,Contents:write,Metadata:read,PullRequests:write"', job(self.text, "verify-publish"))

    def test_publish_never_merges_or_force_pushes(self):
        publish = job(self.text, "publish")
        code = "\n".join(line for line in publish.splitlines() if not line.strip().startswith("#"))
        for forbidden in ("gh pr merge", "--force", "push -f", "+HEAD", "--admin", "auto-merge", "/merge"):
            self.assertNotIn(forbidden, code)
        self.assertNotIn("gh pr merge", self.text)
        push = steps(publish)["Commit and push to the PR branch only (no force)"]
        self.assertIn("^claude/issue-[0-9]{1,6}$", push)
        self.assertIn('"$REMOTE_HEAD" != "$HEAD_SHA"', push, "push только если ветка не сдвинулась")
        self.assertIn("AutoBots-Autofix-Round: ${ROUND}", push, "метка раунда для лимита в gate")
        self.assertIn('"HEAD:refs/heads/${BRANCH}"', push)

    def test_patch_validated_by_trusted_script(self):
        publish = steps(job(self.text, "publish"))
        self.assertIn('"$RUNNER_TEMP/trusted/autobots_validate_patch.py" "$PATCH" app',
                      publish["Validate and apply patch (no token)"])
        self.assertNotIn("GH_TOKEN", publish["Validate and apply patch (no token)"])

    def test_tests_and_gemini_rereview_are_dispatched_and_non_blocking(self):
        step = steps(job(self.text, "publish"))["Start iOS CI and Gemini re-review"]
        self.assertIn("if: steps.push.outcome == 'success'", step)
        self.assertRegex(step, r"\n\s+continue-on-error: true")
        self.assertIn('gh workflow run ios-build.yml --repo "$GITHUB_REPOSITORY" --ref "$BRANCH"', step)
        self.assertIn("gh workflow run autobots-gemini-review.yml", step)
        self.assertIn("--ref main", step)
        self.assertIn("-f trigger=autobots", step, "автоматический триггер: Gemini дедуплицирует по коммиту")

    def test_bot_comments_carry_marker_rejected_by_gate(self):
        self.assertIn('--body "<!-- forma-autobots-autofix --> ', job(self.text, "explain-skip"))
        self.assertIn('echo "<!-- forma-autobots-autofix -->"', steps(job(self.text, "publish"))["Report to PR"])

    def test_telegram_gets_result(self):
        step = steps(job(self.text, "publish"))["Send autofix result to Telegram"]
        self.assertIn("FORMA_NOTIFY: message", step)
        self.assertIn('"$RUNNER_TEMP/trusted/telegram_notify.py"', step)


if __name__ == "__main__":
    unittest.main()
