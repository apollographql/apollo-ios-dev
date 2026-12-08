# Claude Automation

Three workflows use [`anthropics/claude-code-action`](https://github.com/anthropics/claude-code-action)
to review pull requests and triage upstream issues. Claude's standing
instructions live in `.github/claude/` so they can be tuned without touching
workflow YAML.

| Workflow | Trigger | What it does |
|---|---|---|
| `claude-pr-review.yml` | Called from `ci-tests.yml` as a job that `needs` every CI job | Runs on the same `pull_request` event as CI, so the action has full PR context, but only after every CI job has finished. Skipped CI jobs count as passing; a failed or cancelled job posts one editable status note instead of a review, so a stale verdict never stands. A newer push cancels a review in flight, so only the latest commit is reviewed. Review instructions are read from `main`, not from the PR. Findings are tiered: blocking and important ones (each with a concrete failure scenario) get inline comments; minors are listed, collapsed, in the summary only. A re-review verifies prior findings and reviews only the new commits, and never raises minors on already-reviewed code, so nits do not cause round after round. Posts a tracking-comment summary. Skips drafts, CI bots, and fork PRs (see Fork PRs below). PRs that touch only `.github/claude/**` do not trigger CI and therefore get no review. |
| `claude-issue-triage.yml` | Every 30 minutes, manual, or `repository_dispatch` | Finds new `apollographql/apollo-ios` issues, and previously triaged issues where the reporter has commented since the last triage, then triages each one. Verified fixes become PRs, high-confidence replies are posted upstream by a bot, everything else is a Slack message (below). |
| `claude-followup.yml` | `@claude` in a PR comment by an owner, member, or collaborator | Continues a triage from your answers, or does whatever you ask on a PR. Only the triggering comment's own text counts as instructions. Posts a Slack notice of what it replied and of anything it opened, marked ready, or sent upstream. |

## Identity and authentication

Three credentials are involved, and it matters which does what.

- **Model credential.** One of the org secrets `CLAUDE_API_KEY` (Anthropic
  Console key, preferred) or `CLAUDE_CODE_OAUTH_TOKEN`; a repo-level
  `ANTHROPIC_API_KEY` is accepted as a fallback. IT grants org secrets to this
  repository on request. Set only one.
- **Claude GitHub App.** With no `github_token` input, the action authenticates
  as the Claude App installed on the org (via an OIDC exchange), so comments would
  show as `claude[bot]`. Two hard limits, both confirmed in the action's source
  and docs: the token is scoped to this repository only, and the action revokes it
  at the end of its own step, so it cannot post on `apollo-ios` or in a later step.
  The **PR review** does not use this identity: `claude-pr-review.yml` drops
  `id-token: write` (an OIDC token is exchangeable for cloud credentials), and
  without OIDC the App token cannot be minted, so the job passes `github_token`
  instead and its review comments post as `github-actions[bot]`. Its re-review can still find its own prior summary
  because `github-actions[bot]` is not excluded from the pre-fetched comment
  context. **Triage** does not use it either: its Claude job is given the
  workflow's read-only token (see Trust boundaries). The follow-up bot
  (`claude-followup.yml`) keeps the App identity, because it pushes.
- **Upstream replies** are posted under a bot identity by
  `scripts/claude-triage/post-upstream-reply.sh`, never by Claude and never
  with a person's token as author. Two mechanisms, in order of preference:
  1. The org-owned **bot app** (`APOLLO_IOS_BOT_APP_ID` variable,
     `APOLLO_IOS_BOT_APP_PRIVATE_KEY` secret; see Bot app under Setup). When
     present it posts directly and also opens the dev-repo PRs.
  2. The **relay**: the publish step sends a `post-triage-reply`
     `repository_dispatch` to `apollo-ios` (using `APOLLO_IOS_PAT` only to fire
     the event) and `apollo-ios/.github/workflows/triage-reply-relay.yml` posts
     the comment with that repo's own token, so the author is
     `github-actions[bot]`. The script waits up to three minutes for the
     comment to appear and returns its URL; if it never appears (for example
     before the relay workflow has reached apollo-ios's default branch via the
     subtree push), the draft is routed to the maintainer with a warning. No
     admin permissions are needed for this path.

  Without the bot app, dev-repo fix PRs are opened with
  `APOLLO_IOS_PAT` and therefore show the maintainer as author. Using the
  workflow token instead would stop CI from running on Claude's fix PRs.

## Trust boundaries

Issue text is untrusted input to the model, and the triage and follow-up runs
give the model file-edit and build tools. The tool allow and deny lists stop
mistakes, not attacks, so the workflows assume a prompt injection can run
arbitrary code on the runner Claude works on and keep the valuable credentials
off it. **Each workflow is two jobs, and the split is the security boundary.**

| | Claude job | `publish` job |
|---|---|---|
| Runs | The model, on untrusted text | Repository scripts only, on a fresh runner |
| Triage holds | Model credential, read-only workflow token | The bot app key (or `APOLLO_IOS_PAT`), `SLACK_BOT_TOKEN` |
| Follow-up holds | Model credential, the Claude App token Claude pushes with | The bot app key (or `APOLLO_IOS_PAT`), `SLACK_BOT_TOKEN` |
| Hands over | An artifact: `result.json`, `fix.bundle`, or the queued upstream reply | Nothing |

Rules that keep it a boundary:

- Never add a secret, a write permission, or a publishing step to a Claude job,
  and never give a `publish` job a step that executes anything from the
  artifact or checks out a branch the model produced.
- Everything in the artifact is data to validate. `publish-result.sh` imports a
  triage fix from `fix.bundle` as a branch without checking it out, and refuses
  to publish it if it changes anything outside library sources and tests
  (`.github/`, `scripts/`, `Tuist/`, any `Package.swift`, makefiles, shell
  scripts, the CLI archive, and so on; the list is `protected_paths` in the
  script), adds a symlink or submodule, or does not branch from `main`. A
  refused fix is reported on Slack like any other needs-input result.
- The bot app's private key can mint a token for everything the app is
  installed with, whatever a single step asks for. Reference it only in jobs
  that never run a model: the two `publish` jobs and the release workflows.
  The follow-up Claude job authenticates as the Claude App for that reason.
- The follow-up bot's instructions are read from `main`, like the reviewer's,
  so a pull request cannot rewrite the rules it is handled by.
- `ci-tests.yml` runs with a read-only token, so CI on a Claude-authored fix PR
  cannot do more than CI on any other PR.

Artifacts on a public repository can be downloaded by anyone signed in to
GitHub. The triage artifact holds Claude's analysis, so it is kept for one day
only; shorten or encrypt it if that is still too long for a possible security
report.

## Triage outcomes

Claude classifies each issue (`bug`, `question`, `feature`, `unclear`) and
rates its confidence in the proposed action. `high` requires locating the exact
code, needing no guesses about the reporter's setup, and, for a fix, a build and
targeted test run that pass. Features and unclear reports are never `high`.

Claude never auto-replies to possible security reports, spam, issues a
maintainer has already commented on, duplicates, non-English reports, or
reports without a stated version; those always come to you.

| Outcome | Result |
|---|---|
| `bug` + `high`, fix verified | Branch `claude/triage/apollo-ios-<N>` (the only accepted name) is pushed and a ready-for-review PR opens with you as reviewer. "Verified" means the new test was seen failing, the package built, and `xcodebuild test` passed afterwards; the publish step refuses a fix without a recorded test run. The PR review workflow reviews it like any other PR and labels it as self-authored. |
| `high` with a drafted reply | Reply is posted on the upstream issue under a bot identity (bot app or relay), with a footer saying it was generated by an automated assistant and not yet reviewed by a maintainer, and inviting the reporter to reply. Reporter replies re-trigger triage. Disable with `CLAUDE_TRIAGE_AUTO_COMMENT` set to `false`. A Slack message reports what was posted. |
| Anything else | A Slack message to `#alerts-client-ios` with the summary, the questions whose answers would change the next step, and the full draft reply so you can paste it if you agree. **No PR, no issue, nothing in git.** If Slack rejects the message the job fails, so a lost alert is never silent. |

**Dedup and follow-ups.** The record of what has been triaged is `triaged.json`
on the orphan branch `claude-triage-state`: issue number to last-triaged time,
read and written through the GitHub contents API by
`scripts/claude-triage/triage-state.sh`. It holds no drafts. An issue is skipped
while it has an entry; when the issue's author (only the author; bots and other
commenters are ignored) comments after that time, the issue is re-triaged with
the new comments in view. A follow-up that changes nothing just re-stamps the
entry and alerts no one. `@mentions` in anything written to dev-repo PRs are
defused so reporters are never pinged from here. Uncommitted work Claude leaves
behind is saved to the run artifact (`uncommitted.diff`, kept for one day) and
never published. Any publish failure sends a Slack alert.

**Acting on an alert.** Post the draft yourself if you agree with it, or reply
on the issue with what you know. Your own comment does not re-trigger triage
(only the reporter's does); to have Claude take another look after you act:

```bash
gh workflow run claude-issue-triage.yml -f issue_number=<N> -f force=true
```

## Slack alerts

Everything the bot does in public, and every triage result that needs you, is
announced in `#alerts-client-ios` (the default; override with
`CLAUDE_TRIAGE_SLACK_CHANNEL_ID`, or set it to your member ID for DMs). The
Slack app behind `SLACK_BOT_TOKEN` (Clients/EDU Bot) must be a member of the
channel; `not_in_channel` is the error when it is not.
`scripts/claude-notify/slack-notify.sh` is the only place anything posts to
Slack. Triage posts in strict mode: because the message is the only record of
a needs-input result, an unconfigured or rejected post fails the job so the
loss is visible. Follow-up notices are best effort and never fail a run.

| Event | Message |
|---|---|
| Triage opens a fix PR | The PR, the issue summary, and whether a reply went out |
| Triage replies to a reporter | The upstream comment and the issue summary |
| Triage needs your input | Full summary, the open questions, and the draft reply to paste if you agree |
| Triage publish fails | The issue and the run log |
| Claude answers an `@claude` comment | What you asked, Claude's reply, and any PR the run opened or marked ready for review, plus any reply it posted upstream |
| A follow-up run fails | The same, flagged with the step that failed — Claude's or the upstream post — plus a warning when a queued reply never made it upstream |

The follow-up notice attributes by author: a PR opened during the run is
reported only when a bot opened it, and "marked ready for review" is read from
the timeline event's actor, so work you do on the PR while it runs is never
reported as Claude's.
Automated PR reviews are deliberately not announced: they land on every PR and
GitHub already notifies the author.

### The `Claude review` commit status

Each review also sets a `Claude review` status on the PR's head commit:

| Status | Meaning |
|---|---|
| Success | The review found no blocking issues. |
| Failure | The review found one or more blocking issues. |
| Error | The review did not run (CI failed or was cancelled), did not complete, or returned no usable verdict. |

The reviewer cannot set this itself. A separate `report` job, which the model
never runs in, holds `statuses: write` and sets the status from the reviewer's
structured output, accepting only a whole number of blocking issues. The script
that does this is read from `main`, so a PR cannot edit it to change its own
status. The workflow file itself still runs from the PR, as every
`pull_request` workflow does, so someone with write access can still alter the
job; the status is not tamper-proof against them.

The status is the model's opinion, not an approval: it never counts toward
required reviews, and text in a PR could talk the model into a passing verdict.
Treat it as a signal alongside human review.

It is advisory by default. Before making it a required check, note that PRs the
reviewer skips (drafts, bot PRs such as Renovate, and fork PRs) never receive
the status and would be blocked.

## Setup

Secrets:

| Secret | Purpose |
|---|---|
| `CLAUDE_API_KEY` | Org secret (Anthropic Console key); IT must grant this repo access. Preferred. |
| `CLAUDE_CODE_OAUTH_TOKEN` | Org secret (Claude Code OAuth token); alternative if granted instead. |
| `ANTHROPIC_API_KEY` | Repo-level fallback for a self-provisioned Console key. Set only one credential. |
| `SLACK_BOT_TOKEN` | Existing. Needs `chat:write` (and `im:write` for DMs). |
| `APOLLO_IOS_BOT_APP_PRIVATE_KEY` | Bot app private key; see Bot app below. |
| `APOLLO_IOS_PAT` | Fallback used only while the bot app is not configured: opens dev-repo PRs, creates draft releases, and fires the upstream relay. Never authors an upstream comment. |

Variables (all optional):

| Variable | Default | Purpose |
|---|---|---|
| `CLAUDE_MODEL` | `claude-opus-5` | Model for all workflows. |
| `CLAUDE_TRIAGE_ASSIGNEE` | `AnthonyMDev` | Requested as reviewer on fix PRs. |
| `CLAUDE_TRIAGE_AUTO_COMMENT` | `true` | Post high-confidence replies upstream (bot identity only). |
| `CLAUDE_TRIAGE_SLACK_CHANNEL_ID` | `C06VAE92F7A` (#alerts-client-ios) | Slack channel ID or member ID for every alert, triage and follow-up alike. |
| `CLAUDE_TRIAGE_LOOKBACK_DAYS` | `3` | Only issues created or updated within this window are examined by the poll. |
| `CLAUDE_TRIAGE_MAX_PER_RUN` | `3` | Cap on issues triaged per poll. |
| `APOLLO_IOS_BOT_APP_ID` | unset | Bot app ID; see Bot app below. |

### Bot app

One org-owned GitHub App does the work that needs to cross repositories or open
a pull request, here and in the release workflows, in place of a maintainer's
personal access token. Creating and installing it needs an org owner.

Install it on `apollo-ios-dev`, `apollo-ios`, `apollo-ios-codegen`, and
`apollo-ios-xcframework` only, with read and write access to these repository
permissions: Actions, Contents, Issues, and Pull requests. It needs no webhook
and no organization or account permissions.

Each step asks for a token narrowed to the repositories and permissions it
uses, so no token carries everything the app is installed with:

| Workflow | Used for | Repositories | Permissions |
|---|---|---|---|
| `create-release-pr.yml` | Opening the release PR | `apollo-ios-dev` | Contents read, Pull requests write |
| `publish-release.yml` | Draft releases and the CLI asset | `apollo-ios`, `apollo-ios-codegen` | Contents write |
| `publish-release.yml` | Starting the xcframework release | `apollo-ios-xcframework` | Actions write |
| `claude-issue-triage.yml` (`publish`) | Fix branch, fix PR, label, reviewer, state branch | `apollo-ios-dev` | Contents, Issues, and Pull requests write |
| `claude-issue-triage.yml`, `claude-followup.yml` (`publish`) | Upstream replies | `apollo-ios` | Issues write |

A token cannot hold more than the app is installed with, so a new use needs
both the app permission and the step's `permission-*` input.

While `APOLLO_IOS_BOT_APP_ID` is unset these steps are skipped and the
workflows fall back to `APOLLO_IOS_PAT`.

`verify-bot-app.yml` mints each token in the table and fails if the app is not
installed on a repository or lacks a permission. Run it after changing the app
or rotating its key: `gh workflow run verify-bot-app.yml`.

## Fork PRs

PRs from external forks are not reviewed automatically. A fork's
`pull_request` run has no secrets and a read-only token, so the reviewer cannot
authenticate or post. Reviewing them from `pull_request_target` would put fork
code on a runner holding the base repo's secrets and write token, and
`actions/checkout` now refuses that by default as a "pwn request" risk. An
earlier label-gated `pull_request_target` workflow was removed for that reason;
do not reintroduce one. Review fork PRs by hand.

## Running triage by hand

Actions → Claude Issue Triage → Run workflow. Leave `issue_number` blank to
poll, or set it to triage one issue. Set `force` to re-triage an issue that
was already triaged. From the CLI:

```bash
gh workflow run claude-issue-triage.yml -f issue_number=3654 -f force=true
```

To trigger from the upstream repo instead of polling, dispatch the
`apollo-ios-issue` event with `{"issue_number": N}` as the client payload.

## Cost notes

Triage and follow-up run on `macos-26` so Claude can run `swift build` and
targeted `xcodebuild` tests before proposing a fix. The 30-minute poll itself
runs on `ubuntu-latest` and spawns macOS jobs only when there is something to
triage. PR review runs on `ubuntu-latest` and does not build.
