.. title:: GitHub Action

The repository ships a GitHub Action that lints changed lines by default, with options to lint whole changed files or all configured sources. Findings appear as resolvable inline review threads on eligible diff lines. GitHub annotations are opt-in with `github-annotations: 'true'`. The action also creates or updates one summary comment with finding totals, files checked, checks run/skipped, and incomplete files.

All scopes only select files within the linter config's `sources` and still respect global and step-level `ignoredPatterns`. CI therefore cannot expand the scope of a full local run. Fully skipped files are reported as plain-text notices in the action log, not annotations.

# Usage

Add a workflow that checks out the repository and runs the action:

```yaml
name: Lint

on:
  pull_request:
  merge_group:

permissions:
  contents: read
  pull-requests: write

jobs:
  Lint:
    runs-on: ubuntu-latest
    steps:
      - name: Checkout repository
        uses: actions/checkout@v6
        with:
          fetch-depth: 0
      - name: Run Lint
        uses: iftech/nim-lint@develop
```

## PR comments and permissions

Comments are posted only on `pull_request` events, using the workflow's `GITHUB_TOKEN`. Grant `pull-requests: write` as shown above; the composite action cannot grant itself permissions. Read-only tokens (normally including fork PRs and Dependabot PRs), pushes, and merge queues keep logs (and annotations if enabled) but may not produce comments. Commenting failures are reported as warnings and do not replace the linter's pass/fail result. Pin the action to a release or commit containing commenting support (1.3.0 or later).

.. warning::
  Use this write-enabled workflow only for trusted PR code. Compiling a linter config executes project code, and semantic checks also execute compiler scripts, macros, and compile-time code. The lint and commenting steps share the job's trust boundary. Do not use `pull_request_target` to run untrusted PR code with a write-capable token. Fork support with isolated privileged commenting requires a separate workflow and is not provided here.

Each finding creates a review thread only if GitHub exposes its line on the right side of the current PR diff, including context lines. Findings outside those lines remain in logs (and annotations if enabled) and count toward the summary. Missing or truncated file patches may prevent inline comments. Renamed files use their current names. Runs for a closed PR or an older PR head do not post comments.

Before creating a thread, the action checks all existing review comments, including resolved threads. The same file, current line, and exact generated body is not posted again. After a complete run, the action deletes its inline comments for findings absent from the report. Matching comments retain their threads and resolution state. Avoid overlapping runs for the same PR if duplicate-free posting is important: simultaneous runs can both observe a missing comment before either creates it.

One bot-owned summary comment is updated rather than recreated on each run. Its badges show only nonzero hint and error counts, or a green `lint: no findings` badge when neither has findings. Run statistics remain in a collapsed table; partial-run warnings remain visible. Set `summary-comment: 'false'` to disable creating or updating it without disabling inline finding comments. Any existing summary is left unchanged. After a handled check crash, available findings from completed files are posted and the summary is marked incomplete. If execution stops without a final report summary, no comments are posted; inspect the failed job's logs. When no lint run is needed, existing comments are left unchanged.

Possible inputs:

| Input         | Default      | Meaning                               |
| ------------- | ------------ | ------------------------------------- |
| `config`      | `linter.nim` | Path to the config file.              |
| `nim-version` | `stable`     | Nim version used to build the config. |
| `scope`       | `diff`       | `diff`: changed lines; `files`: whole changed files; `all`: all configured sources. |
| `summary-comment` | `true` | Create or update the PR summary comment; inline finding comments are unaffected. |
| `github-annotations` | `false` | Emit GitHub annotations in addition to logs and PR comments. |
| `semantic`    | `false`      | Enable semantic checks (`--semantic`). |
| `setup`       | `nimble setup --requires:"file://$LINT_ROOT" -y` | Dependency setup command; runs only with `semantic: 'true'`. `LINT_ROOT` points to the action checkout. Empty to skip. |

## Linting scope

Choose `scope` according to how much existing code should be checked:

- `diff` (default): report findings on added or modified lines and the surviving lines immediately before and after a deletion. A deletion at the start selects line 1; a deletion at the end selects the last remaining line; an emptied file selects line 1 so file-level checks such as the required header still run. New files are checked in full. Deleted files and unchanged renames do not produce targets.
- `files`: check whole added, modified, or renamed Nim files, including findings on unchanged lines. This preserves the action's previous behavior.
- `all`: check every source selected by the config, even when no Nim files changed or no base commit is available. The action invokes the linter without targets; it does not scan files outside the config's `sources`.

For example, enforce a clean project on every PR:

```yaml
- name: Run Lint
  uses: iftech/nim-lint@develop
  with:
    scope: all
```

Both `diff` and `files` compare the merge base of the recorded base and head commits with the head. They require those commits and their history locally (`fetch-depth: 0` as above). If there is no base commit, such as an initial push, they skip linting. Missing history or an invalid `scope` fails the action rather than silently skipping checks. A PR with an empty target set produces a zero-finding report so the action can clear stale lint comments.

Line ranges filter findings, not parsing or check execution: each selected file is still parsed and its checks run normally. Parse failures and analysis diagnostics can therefore surface outside the selected lines. In `diff` mode, PR-head ranges are mapped to the checked-out workspace, so unrelated base-branch insertions do not shift them onto the wrong lines. Lines changed again or removed in the integrated checkout are excluded. Inline commenting still depends on GitHub exposing an eligible current diff line.

## Semantic checks

Enable semantic checks explicitly and select the Nim version your project uses:

```yaml
- name: Run Lint with semantic checks
  uses: iftech/nim-lint@develop
  with:
    nim-version: '2.2.14'
    semantic: 'true'
```

With semantic checks enabled, the action runs `nimble setup --requires:"file://$LINT_ROOT" -y` in the project workspace after setting up Nim and before restoring or building the linter. This also runs when the compiled linter is cached: semantic analysis needs the project's dependencies at runtime. A setup failure stops the action.

Override `setup` when your project needs a different dependency policy:

```yaml
- name: Run Lint with semantic checks
  uses: iftech/nim-lint@develop
  with:
    semantic: 'true'
    setup: nimble --noLockfile --resolver:minver -l setup --requires:"file://$LINT_ROOT" -y
```

The setup command receives `LINT_ROOT`, the absolute path to the action's own checkout at the selected ref. The default requires that checkout directly, resolving Lint and its dependencies alongside your project's dependencies without installing the target package globally, editing its `.nimble` file, or repeating the action version. No explicit `setup` input is needed for this behavior:

```yaml
- name: Run Lint with local dependencies
  uses: iftech/nim-lint@develop
  with:
    semantic: 'true'
```

Pin the action to a release or commit that includes this default (1.1.1 or later). When overriding `setup`, keep `--requires:"file://$LINT_ROOT"` if Lint needs to be available in the project's dependency environment. Keep `$LINT_ROOT` inside the quoted requirement so paths containing spaces remain a single argument.

.. note::
  `nimble setup` updates generated environment files such as `nimble.paths` and may update the lockfile. The default does not impose `--noLockfile`, `--resolver:minver`, or `--localdeps`; add these only if required by your project's dependency policy.

Use `setup: ''` if dependencies and their compiler paths are already prepared, or if the project has no dependencies to set up. The setup command is not run when semantic checks are disabled.

Pin the action to a release or commit that includes semantic-check support when using it in production. The `semantic` input affects the run, not compilation, so both modes reuse the same cached executable.

.. warning::
  Semantic checks analyze import dependencies and execute compiler configuration scripts, macros, and compile-time code. They can be substantially more expensive than ordinary checks. Enable them only for code you trust and ensure the analysis configuration contains the project's dependency paths and build settings.

What the action does:

1. Installs the Lint version that matches the action's own ref, so `uses: iftech/nim-lint@1.0.0` pins both the action and the library.

.. important::
  Your project does not need `lint` in its own `.nimble`.

2. Compiles your config, caching the binary.
3. Selects changed-line ranges (`diff`), changed files (`files`), or all configured sources (`all`), and invokes the executable with a JSONL report destination. Human-readable per-file reports and overall totals are always printed; `--github-annotations` is passed only when the `github-annotations` input is enabled.
4. On pull requests, reads the report and posts eligible review threads and an updated summary, even after lint findings fail the run.

The compiled binary is cached under a key derived from the config file, the linters it imports, your dependency manifests, the Nim version, and Lint's own source. Updating Lint invalidates executables compiled against an older CLI.

The action detects linters imported by the config with a simple pattern: `import a` and `import a/b/c`. Relative imports (`import ./a`, `import ../a`), bracket groups (`import a/[b, c]`), `from x import y`, and `include` are not detected. If your config imports a linter that way, changes to it will not invalidate the cache; write the import as a plain `import a/b` line instead.

For pull requests, diff-based selection compares the recorded PR base with the PR head, not GitHub's synthetic merge commit. This excludes unrelated changes from a newer base branch. Files are still analyzed in the checked-out workspace (normally the synthetic merge), so checks see the integrated code.

## Merge queues

The action also works on `merge_group` events, which GitHub fires when a pull request enters a merge queue. The diff is then taken against the queue's base commit, so findings may include code from pull requests merged ahead of yours. That is intentional: the merge queue tests the combined result.
