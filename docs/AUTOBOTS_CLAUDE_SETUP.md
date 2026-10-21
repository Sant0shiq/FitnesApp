# Claude cloud worker: guarded first-stage setup

The workflow `.github/workflows/autobots-claude-worker.yml` provides an **opt-in manual dispatch** to run Claude Code on a single existing GitHub issue. This is not yet an autonomous issue queue.

## Prerequisites
- A separate Anthropic API account with API credits or billing and an API key. **Claude Pro subscription does not pay for Anthropic API usage.**
- Owner consent to send repository content and issue text to Anthropic.
- Add `ANTHROPIC_API_KEY` in GitHub → Settings → Secrets and variables → Actions → New repository secret.
- GitHub → Settings → Actions → General → Workflow permissions: check that GitHub Actions may create pull requests. Repository/org restrictions may override workflow permissions.
- Consider setting Anthropic API spending limits before the first run.

## First run
1. Open Actions → Forma AI AutoBots - Claude issue worker → Run workflow.
2. Choose `main` and enter the number of a small, clearly scoped GitHub Issue.
3. Inspect job logs and resulting branch/PR. Do not auto-merge.
4. After a successful `gh pr create`, the publish job dispatches the Gemini review workflow once (`trigger=autobots`) for the new PR. The verdict goes to Telegram. Manual dispatch and the `autobots-review` label still work.

## Safety and limits
- Workflow has GitHub `contents: write` and `pull-requests: write` to create branches/PRs. This is privileged automation. Protect `main` with branch rules; prompt instructions are not an access-control boundary.
- Restrict workflow_dispatch access to trusted repository collaborators. Do not accept arbitrary untrusted PR code with API secrets.
- Runner job timeout 25 minutes; Claude max turns 12. **Neither is a hard dollar budget cap.** Set billing limits at the API provider.
- This workflow is untested until a first manual run. The exact upstream action version/inputs must be validated by GitHub Actions.
- The agent cannot use a local Windows Claude Pro login; it runs via Anthropic API in GitHub's runner.
