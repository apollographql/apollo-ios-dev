# CLAUDE.md

Guidance for Claude Code (claude.ai/code) in `apollo-ios-dev`, the development environment for the Apollo iOS ecosystem. Three library directories are git subtrees that are split and pushed to public upstream repos when a PR merges.

## Context Files

Context is distributed. `CLAUDE.md` files are auto-discovered by walking up from the working directory; the `claude/` directory is not, so you must read its files yourself.

**IMPORTANT — before working in a subtree directory or any path under it, you MUST read its context file:**
- `apollo-ios/` → `claude/apollo-ios.md`
- `apollo-ios-codegen/` → `claude/apollo-ios-codegen.md`
- `apollo-ios-pagination/` → `claude/apollo-ios-pagination.md`

Also read any deeper file under `claude/` that mirrors the path you are working in. For example, `apollo-ios/Sources/ApolloWebSocket/` has `claude/apollo-ios/Sources/ApolloWebSocket/CLAUDE.md`.

**When writing or editing code anywhere in this repository, follow `claude/code-style.md`.**

Before changing the subtree push workflow or diagnosing a failed push, read `claude/ci-subtree-troubleshooting.md`.

Where new context goes:
- **Subtree content** → `claude/` (the matching file, or a deeper path mirroring the source tree). Never inside a subtree directory: everything committed there is pushed to the upstream repo.
- **Non-subtree directories** (`Tests/`, `Sources/`, `scripts/`) → a `CLAUDE.md` in that directory.
- **General repo context** → this file.

## Repository Layout

| Path | Contents |
|---|---|
| `apollo-ios/` | Subtree of [apollo-ios](https://github.com/apollographql/apollo-ios), the core SDK: `Apollo`, `ApolloAPI`, `ApolloSQLite`, `ApolloWebSocket`, `ApolloTestSupport` |
| `apollo-ios-codegen/` | Subtree of [apollo-ios-codegen](https://github.com/apollographql/apollo-ios-codegen): `ApolloCodegenLib`, `CodegenCLI`, `apollo-ios-cli` |
| `apollo-ios-pagination/` | Subtree of [apollo-ios-pagination](https://github.com/apollographql/apollo-ios-pagination): `ApolloPagination` |
| `Sources/` | Generated test APIs: AnimalKingdomAPI, StarWarsAPI, GitHubAPI, SubscriptionAPI, UploadAPI |
| `Tests/` | All tests, plus `TestCodeGenConfigurations/` (codegen configuration test projects) and `TestPlans/` |
| `Project.swift`, `Workspace.swift`, `Tuist/` | Tuist workspace definition |

When a PR merges to `main` or `v1`, `.github/workflows/pr-subtree-push.yml` splits each subtree and pushes it to its upstream repo.

## Setup

- **Xcode 26.1+** is the floor for local development. Nothing enforces it and no file records it, so update it here if it changes. CI pins an exact version via `XCODE_VERSION` in `.github/workflows/` and runs on `macos-26` runners.
- **Swift 6.1** (`swift-tools-version:6.1`); packages also build in Swift 5 mode (`swiftLanguageModes: [.v6, .v5]`).
- **Tuist** — the pinned version lives in `.mise.toml`, the single source of truth; do not restate it. Install via [Mise](https://mise.jdx.dev/) (`mise install`) or `curl -Ls https://install.tuist.io | bash`.
- **Node.js** — only for building and testing the GraphQL compiler JS frontend. CI uses the version pinned in `.mise.toml` (`mise install`). The `engines` field of `apollo-ios-codegen/Sources/GraphQLCompiler/JavaScript/package.json` is the range `npm install` accepts.

1. `make repo-setup` (points `core.hooksPath` at `.githooks/`)
2. `tuist generate`
3. Use `ApolloDev.xcworkspace` for all development (NOT the `.xcodeproj`)

## Commands

`make` targets live in lowercase `makefile` files (repo root, `apollo-ios/`, `apollo-ios-codegen/`); `find . -name Makefile` will not match them.

| Task | Command |
|---|---|
| Generate the workspace | `tuist generate` |
| Build a package the way CI does | `cd <apollo-ios\|apollo-ios-codegen\|apollo-ios-pagination> && swift build` |
| Build codegen (release config) | `cd apollo-ios-codegen && make build` |
| Clean / wipe the codegen build | `cd apollo-ios-codegen && make clean` / `make wipe` |
| Run codegen for the test APIs | `./scripts/run-codegen.sh` |
| Test all codegen configurations | `./scripts/run-test-codegen-configurations.sh` (`-t` also tests each generated project; CI uses `-t`) |
| GraphQL compiler JS tests | `cd apollo-ios-codegen/Sources/GraphQLCompiler/JavaScript && npm install && npm test` |
| Build the CLI | `cd apollo-ios-codegen && make build-cli` (`make build-cli-universal` for a universal binary) |
| Archive the CLI for release | `cd apollo-ios-codegen && make archive-cli-for-release` (universal build + `apollo-ios-cli.tar.gz`) |
| Archive the CLI into apollo-ios | `make archive-cli-to-apollo-package` from the repo root (copies the tarball to `apollo-ios/CLI/`) |
| Unpack the vendored CLI | `cd apollo-ios && make unpack-cli` |
| Set version numbers | `./scripts/set-version.sh <version>` |

`make archive-cli-to-apollo-package` is what the `Archive CLI` job in `create-release-pr.yml` runs; `publish-release.yml` then attaches `apollo-ios/CLI/apollo-ios-cli.tar.gz` to the GitHub release.

## Testing

**There is no `swift test` in this repo.** No `Package.swift` declares a `testTarget`, so it fails with `error: no tests found`. All Swift tests run through the schemes and test plans in `ApolloDev.xcworkspace`.

**Build and run tests with the Xcode MCP tools** (`BuildProject`, `RunSomeTests`, `RunAllTests`; `GetTestList` to find test identifiers). Do NOT run `xcodebuild test` via Bash while they are available.
- The tools come from the `xcode` MCP server in `.mcp.json` (`xcrun mcpbridge`, ships with Xcode 26+). Claude Code asks you to approve it the first time you open the repo. If it is declined or unavailable, the tools do not exist in your session; use the `xcodebuild` fallback below.
- **Known issue:** `RunSomeTests` returns a `-32602` schema validation error after the tests complete, even though they ran. Verify with `XcodeListNavigatorIssues` (`severity: "error"`); zero errors means all tests passed.

| Scheme (and test target) | Test plans |
|---|---|
| `ApolloTests` | `Apollo-UnitTestPlan` (default), `Apollo-CITestPlan` |
| `ApolloCodegenTests` | `Apollo-CodegenTestPlan` (default), `Apollo-Codegen-CITestPlan` |
| `ApolloPaginationTests` | `Apollo-PaginationTestPlan` |
| `ApolloPerformanceTests` | `Apollo-PerformanceTestPlan` |
| `CodegenCLITests` | `CodegenCLITestPlan` |

Test plans live in `Tests/TestPlans/`; the scheme associations are defined in `Tuist/ProjectDescriptionHelpers/Targets/Target+<SchemeName>.swift`.

`xcodebuild` fallback (`-only-testing` is optional):

```bash
xcodebuild test \
  -workspace ApolloDev.xcworkspace \
  -scheme ApolloTests \
  -testPlan Apollo-UnitTestPlan \
  -destination 'platform=macOS' \
  -only-testing:"ApolloTests/WebSocketTests/testLocalSingleSubscription"
```

Pass `-testPlan` without the `.xctestplan` extension, and only a plan associated with the chosen scheme; a mismatched plan fails.

## CI/CD

Primary CI is **GitHub Actions** (`.github/workflows/ci-tests.yml`). CircleCI (`.circleci/config.yml`) only runs security scans (gitleaks, semgrep).

Automated PR review and upstream issue triage run through `claude-code-action`; see `.github/claude-automation.md` for the workflows, outcomes, and required secrets. Claude's standing instructions for those runs live in `.github/claude/`.

### GitHub CLI Quirks
- `gh pr edit` may fail with GraphQL deprecation errors for repos using Projects (classic). Use `gh api repos/{owner}/{repo}/pulls/{number} -X PATCH -f title="..." -f body="..."` as a workaround.

### Git Quirks
- **`index.lock` race with Xcode**: Xcode runs `git status` in the background, creating transient `index.lock` files that block git operations. Workaround: chain `rm -f .git/index.lock; git <command>` or use a retry loop: `while ! git <command> 2>/dev/null; do rm -f .git/index.lock; done`
