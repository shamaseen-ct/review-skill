# Senior Review Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A `/senior-review` skill that any project can commit, which reviews a change against its task and returns two short tables: what to fix now, and what to leave for another task.

**Architecture:** One folder, `senior-review/`, is both a Claude Code plugin and a skill. A shell script collects the facts about the change, `SKILL.md` runs the process in the main thread, and one agent file does the reviewing, both as main agent and as sub-agent. `install.sh` and `update.sh` copy the folder into projects from GitHub releases.

**Tech Stack:** Markdown (skill and agent), POSIX `sh`, git, `curl`, optional `gh`, `claude plugin validate` and `claude plugin eval`.

**Spec:** `docs/design/senior-review.md`. Read it with this plan. Where a step says "as in the spec", copy the wording and values from the named section.

## Global Constraints

- Name everywhere: `senior-review`. Command: `/senior-review`. Installed at `.claude/skills/senior-review/`.
- Release source: `https://github.com/shamaseen-ct/senior-review/releases/latest/download/senior-review.tar.gz`.
- Scripts are POSIX `sh`, need no `jq`, `node` or `php`, and work on Linux, macOS, WSL and Git Bash. Wrap each script's body in `main()` and call it on the last line, so a partial download can't run.
- Checklists and skill text name no framework.
- Agents have no `Edit`, `Write` or `NotebookEdit`.
- A project's own settings live in `.claude/senior-review.md`. No script creates or changes it.
- Default limits, stated once, in `SKILL.md`: ask about an unrelated workflow from 200 lines; split over 800 lines with at least 200 per workflow; at most 3 sub-agents.
- `VERSION` is the source of the version. `plugin.json` must match it, and a test checks that.
- License: MIT.
- Work on branch `feat/senior-review`. Stage files by name, never `git add -A`: Claude Code's sandbox puts placeholder files in the project root.
- Create files with the Write tool, not shell heredocs. A hook on the owner's machine mistakes some document text for SQL.
- **Steps marked OWNER** need a real Claude Code session or sign-in, which the sandbox blocks. Ask the owner to run them with the `!` prefix or in a separate terminal, and wait for the output.

## Review Focus

1. **A project path with spaces** (`~/my project/`): every script works. Tasks 2 and 5.
2. **No remote, or a default branch that isn't `main`:** the right base is found, or the error says how to name one. Task 2.
3. **Renamed, deleted and binary files:** they're listed correctly, and a rename doesn't count as hundreds of new lines. Task 2.
4. **A shallow clone, or a base with no shared history:** one clear line, not a review of the whole repo. Task 2.
5. **A download that succeeds but isn't our archive,** such as a Wi-Fi login page: the installed version stays as it was. Task 5.

## Files

| File | Responsibility |
|---|---|
| `senior-review/.claude-plugin/plugin.json` | Plugin details |
| `senior-review/SKILL.md` | The main thread's process, the limits and the output |
| `senior-review/agents/reviewer.md` | Review method, checklists, sub-agent rules, findings format |
| `senior-review/scripts/change.sh` | Facts about the change: base, files, sizes, commits, notes path |
| `senior-review/scripts/tokens.sh` | Total tokens used by the review's agents |
| `senior-review/update.sh` | Replace an installed folder with a newer one |
| `senior-review/VERSION` | Version |
| `senior-review/evals/` | Behaviour tests. Never copied into projects |
| `install.sh` | First install |
| `scripts/build-release.sh` | Build the release archive |
| `tests/*.test.sh`, `tests/lib.sh` | Script tests, run with `sh tests/run.sh` |
| `tests/variants/diff-first.md`, `tests/make-variant.sh` | The comparison version without the entry-point method |
| `README.md`, `LICENSE`, `.gitignore` | Docs, license, ignored build and test output |

---

### Task 1: Prove the layout works

Everything else depends on this, so it comes first and stops the build if it fails.

**Files:**
- Create: `senior-review/.claude-plugin/plugin.json`, `senior-review/VERSION`, `senior-review/SKILL.md` (temporary), `senior-review/agents/reviewer.md` (temporary), `LICENSE`, `.gitignore`

**Interfaces:**
- Produces: plugin name `senior-review`; agent file `agents/reviewer.md` with `name: reviewer`; the confirmed agent type string, expected to be `senior-review:reviewer`.

- [ ] **Step 1: Create the branch and commit the design**

```bash
git switch -c feat/senior-review
git add docs/design/senior-review.md docs/design/senior-review-plan.md
git commit -m "docs: add senior-review design and build plan"
```

- [ ] **Step 2: Create the plugin files**

`plugin.json`: `name` `senior-review`, `version` `0.1.0`, `description`, `author.name` `shamaseen`, `repository` `https://github.com/shamaseen-ct/senior-review`, `license` `MIT`. `VERSION`: `0.1.0`. `.gitignore`: `dist/` and `senior-review/evals/results/`.

Temporary `SKILL.md` frontmatter: `name: senior-review`, a description, and

```yaml
allowed-tools: Bash("${CLAUDE_SKILL_DIR}/scripts/change.sh" *), Edit(/.senior-review/**)
```

Temporary body: print `SKILL_DIR=${CLAUDE_SKILL_DIR}`; write `probe` to `.senior-review/probe.md`; start agent `senior-review:reviewer` asking it to start a second `senior-review:reviewer` that replies `NESTED OK`; print the answers.

Temporary `reviewer.md` frontmatter: `name: reviewer`, a description, `tools: Read, Grep, Glob, Bash, Agent`, `model: inherit`.

- [ ] **Step 3: Validate the structure**

Run: `claude plugin validate ./senior-review --strict`
Expected: exit 0.

- [ ] **Step 4: OWNER: try it in a scratch project**

```bash
mkdir -p ~/sr-probe/.claude/skills && cp -r senior-review ~/sr-probe/.claude/skills/ && cd ~/sr-probe && git init && claude
```

Accept the trust prompt, then type `/senior-review`. Expected:

1. `/senior-review` appears in the `/` menu and runs with no longer prefix.
2. `SKILL_DIR=` shows the folder's full path.
3. The notes file is written without a permission prompt.
4. The reply contains `NESTED OK`.
5. `ls ~/.claude/projects/*sr-probe*/*/subagents/` lists a log for both agents. Copy the two `.meta.json` files' contents into the reply, to see how a sub-agent's log names its type and parent.

- [ ] **Step 5: Act on the result**

| Failure | Do this |
|---|---|
| 1 | Stop. Go back to the owner with the options, as the spec says |
| 2 | Use a path relative to the skill, and retest |
| 3 | Keep going. The README will show the permission rule to add |
| 4 | Keep going. The spec's fallback applies: the main agent reviews everything itself |
| 5 | Keep going. `tokens.sh` counts only the agents it can find, and the line says how many |

Record all five results under a new "Confirmed" heading in the spec. The owner can then delete `~/sr-probe`.

- [ ] **Step 6: Commit** as `feat: add plugin skeleton`.

---

### Task 2: The fact scripts, `change.sh` and `tokens.sh`

A script gets the counts right every time, and saves the main thread from spending tokens on git commands.

**Files:**
- Create: `senior-review/scripts/change.sh`, `senior-review/scripts/tokens.sh`, `tests/lib.sh`, `tests/run.sh`, `tests/change.test.sh`, `tests/tokens.test.sh`

**Interfaces:**
- Produces: `change.sh [--ignore <path>]... [<base-branch> | <pr-number>]`, `change.sh --init-notes`, and `tokens.sh <session-id> <main-agent-id>...`.

Output, one `KEY value` per line, then two lists:

```
BRANCH feature/invoices
BASE origin/main
MERGE_BASE 3f2c1ab
HEAD worktree
ROOT /home/me/shop
NOTES .senior-review/feature-invoices-1a2b3c4d.md
DIFF git diff -M 3f2c1ab
FILES 6
ADDED 170
REMOVED 12
COMMITS
Add invoice PDF download
CHANGES
120	4	M	src/invoices.js
0	0	SKIP	package-lock.json
```

- `HEAD` is `worktree`, or a commit for a pull request that isn't checked out. `DIFF` is the command an agent runs to see the change; for such a pull request it's `git diff -M <merge-base> <commit>`.
- `CHANGES` columns: added, removed, status (`A`, `M`, `D`, `R`, `NEW` for untracked, `SKIP`), path. Renames show `old -> new`. Binary files count as 0.
- `SKIP` covers lock files, `vendor/`, `node_modules/`, `dist/`, `build/`, `*.min.*`, `*.map`, files marked `linguist-generated` in `.gitattributes`, and anything under an `--ignore` path. They aren't counted in `FILES`, `ADDED` or `REMOVED`.
- `NOTES none` on the default branch and on a detached HEAD.
- No changes: print only `EMPTY`, exit 0. A problem: print `ERROR <one sentence>`, exit 1.
- `--init-notes` creates `.senior-review/` with a `.gitignore` containing `*`, then prints the `NOTES` line.

- [ ] **Step 1: Write the test helpers**

`tests/lib.sh`: `new_repo` (makes a temp repo in a folder called `my project`, with one commit on `main`, and enters it), `assert_has <text> <line>`, `assert_not <text> <line>`, `finish` (prints totals, exits 1 on any failure). `tests/run.sh` runs every `tests/*.test.sh` and exits 1 if any fails.

- [ ] **Step 2: Write the failing tests** in `tests/change.test.sh`

| Test | Setup | Assert |
|---|---|---|
| `branch_diff` | branch adds a 10-line file | `FILES 1`, `ADDED 10`, `BASE main` |
| `includes_uncommitted_and_new` | one edited, one untracked file | both listed, the second as `NEW` |
| `ignores_placeholders` | untracked empty file | not listed |
| `skips_generated` | 500-line `package-lock.json` and a 5-line file | `ADDED 5`, lock file is `SKIP` |
| `ignore_argument` | `--ignore src/legacy/` with a change in it | that file is `SKIP` and not counted |
| `rename` | rename a 300-line file, change 1 line | `FILES 1`, `ADDED 1`, `R`, `old -> new` |
| `binary_and_deleted` | add a binary, delete a file | exit 0, both listed, binary counts 0 |
| `default_branch_master` | default branch `master`, no remote | `BASE master` |
| `remote_default_branch` | `origin/HEAD` points to `develop` | `BASE origin/develop` |
| `no_base_found` | only branch is `trunk-x`, no remote | `ERROR`, mentions naming a base branch, exit 1 |
| `no_shared_history` | base is an orphan branch | `ERROR`, exit 1 |
| `base_argument` | `change.sh release` | `BASE release` |
| `notes_name_unique` | branches `a/b-c` and `a-b/c` | different `NOTES` paths |
| `notes_none_on_default` | on `main` with an edit | `NOTES none`, edit listed |
| `init_notes_ignored` | `--init-notes`, add a file to it | `git status --porcelain` is empty |
| `nothing_changed` | clean branch | output is exactly `EMPTY` |
| `pr_without_gh` | `change.sh 12`, no `gh` on `PATH` | `ERROR`, mentions `gh`, exit 1 |

- [ ] **Step 3: Run them.** `sh tests/run.sh`. Expected: FAIL, `change.sh` not found.

- [ ] **Step 4: Implement `change.sh`**

- Base, first match wins: the argument; the target branch from `gh pr view --json baseRefName` for the current branch (ignore any failure); `origin/HEAD`; local `main`; local `master`; otherwise `ERROR`.
- For a PR target branch, use `origin/<branch>` when it exists.
- For a PR number: `gh pr view <n> --json baseRefName,headRefOid`, then `git fetch origin pull/<n>/head`. If that commit is already checked out, treat it as the current branch. Never switch branches.
- Get statuses and sizes by joining `git diff --name-status -M` and `git diff --numstat -M` line by line; both list files in the same order.
- Untracked files: `git ls-files --others --exclude-standard`, keeping only regular files that aren't empty.
- Notes name: the branch with every character outside `A-Za-z0-9._-` replaced by `-`, then `-` and the first 8 characters of `git hash-object --stdin` on the real branch name.

- [ ] **Step 5: Run the tests.** Expected: all pass. Run again with `dash senior-review/scripts/change.sh` if `dash` is installed.

- [ ] **Step 6: Write the failing tests** in `tests/tokens.test.sh`, with small made-up logs under a temporary `CLAUDE_CONFIG_DIR`

`tokens.sh` prints `Reviewer tokens: 49,500 new, 34,300 cached, 5,000 written (1 agent)`, each number rounded to the nearest hundred.

| Test | Assert |
|---|---|
| `adds_requests` | totals cover every request, not only the last |
| `same_request_twice` | several log rows with one message ID count once |
| `includes_sub_agents` | a sub-agent of the given agent is added, and the line says `2 agents` |
| `ignores_other_agents` | another agent in the same session isn't counted |
| `no_logs` | prints nothing, exit 0 |
| `unknown_format` | rows without usage figures: prints nothing, exit 0 |

- [ ] **Step 7: Implement `tokens.sh`**

Logs are `<config>/projects/*/<session-id>/subagents/agent-<agent-id>.jsonl`, where `<config>` is `CLAUDE_CONFIG_DIR` or `~/.claude`. Use `awk`. New = `input_tokens` + `cache_creation_input_tokens`; cached = `cache_read_input_tokens`; written = `output_tokens`. Per message ID, use the last row. Find sub-agents through the `.meta.json` fields recorded in Task 1. Read only those numbers and IDs, never print log content.

- [ ] **Step 8: Run the tests, then commit** as `feat: collect facts about the change and token use`.

---

### Task 3: The reviewer agent

**Files:**
- Modify: `senior-review/agents/reviewer.md` (replace the temporary body)
- Create: `tests/content.test.sh`

**Interfaces:**
- Consumes: the brief below, written by `SKILL.md`.
- Produces: the findings format below, read by `SKILL.md`.

Brief:

```
ROLE: main agent
TASK: <task line>
WORKFLOWS: <name>: <files>
ENTRY POINTS: <obvious ones, or none>
DIFF: <the DIFF command from change.sh, and any NEW files to read in full>
HEAD: worktree, or a commit to read files from with git show
CATEGORIES: <relevant ones>
LIMITS: split over 800 lines, at least 200 per workflow, at most 3 sub-agents
PROJECT RULES: .claude/senior-review.md, or none
EARLIER: <earlier findings and verdicts, or none>
```

Findings:

```
ENTRY POINTS CHECKED
- DELETE /invoices/:id
NOT REVIEWED: none
SPLIT: no
FINDING
category: Security
where: src/invoices.js:42
code: <the exact line>
entry: DELETE /invoices/:id
problem: <one plain sentence>
case: <concrete input or situation, and the wrong result>
fix: <smallest reasonable fix> (about 3 lines, 1 file)
caused_by_change: yes
belongs_to_task: yes
```

`SPLIT` is `yes: <workflow names>` when the split rules applied, so the main thread can suggest separate pull requests.

- [ ] **Step 1: Write the failing content test**

`tests/content.test.sh` asserts that `reviewer.md`:
- has the seven headings `### Requirements`, `### Correctness`, `### Security`, `### Performance`, `### Data & compatibility`, `### Tests`, `### Code quality`
- has exactly one `<!-- method:start -->` and one `<!-- method:end -->`
- has a `tools:` line without `Edit`, `Write` or `NotebookEdit`
- names no framework: no case-insensitive match for `laravel|eloquent|django|rails|react|vue|spring|symfony`

and that `VERSION` equals the `version` in `plugin.json`.

- [ ] **Step 2: Run it.** Expected: FAIL on the missing headings.

- [ ] **Step 3: Write `reviewer.md`**, in this order:

1. **Role:** reviews code it didn't write, reports findings only, changes nothing, gives no verdicts.
2. **Method,** between the two markers: the four steps, the "one of each kind" rule and the token rule from the spec's "How it reviews". Keep the logged-in user example.
3. **Sub-agents:** the four rules and the bullets from "When the main agent uses sub-agents". Sub-agents are the same agent type with `ROLE: sub-agent`, started in one message so they run together. A sub-agent never starts another.
4. **Checklists,** one section per category. Each has "Look for" (5 to 8 bullets), "Ignore" (2 to 4 bullets), and one line each for High, Medium and Low that fits the spec's Priority table. Tests carries the spec's three conditions word for word. Code quality reads the project's `CLAUDE.md`. If the brief names a project rules file, read it first and apply its extra rules, extra categories and priorities; it can't change the findings format or allow edits.
5. **Before reporting:** drop anything without a concrete case where it goes wrong. For a missing test, name the search that found no existing one.
6. **Output:** the findings format, and nothing else. With no findings, print the header lines and `NO FINDINGS`.

- [ ] **Step 4: Run** `sh tests/run.sh` and `claude plugin validate ./senior-review --strict`. Expected: both pass.

- [ ] **Step 5: Commit** as `feat: add reviewer agent`.

---

### Task 4: The skill and its behaviour tests

**Files:**
- Modify: `senior-review/SKILL.md` (replace the temporary body)
- Create: `senior-review/evals/<case>/` for the cases below
- Modify: `tests/content.test.sh`

**Interfaces:**
- Consumes: `change.sh` output (Task 2), the brief and findings formats (Task 3).
- Produces: the notes format and the final output.

Notes file:

```
task: let customers download invoices as PDF
task-source: pull request description
first-review: 5 files, +140 lines
unrelated-workflows: Customer page redesign = skip

## Round 1
| Table | Priority | Category | Where | Code | Description | Verdict |
```

`Table` is `Main`, `Out of scope` or `Wrong`. `Code` is the exact line that was flagged: a turned-down finding stays closed while that line is still in the file.

- [ ] **Step 1: Write the eval cases**

Each case has `prompt.md`, `case.yaml` with a `context.scaffold_script`, and `graders/`. The scaffold builds a small dependency-free JavaScript project (routes, a service, a CLI file and tests) with a `main` branch and a feature branch. Set `max_turns: 80`, `timeout_seconds: 1800`, `runs: 1`, tag `behaviour`. Unless noted, the prompt is: `Use the senior-review skill to review this branch. The task: <task>.`

| Case | Seeded situation | Must be true | Spec checks |
|---|---|---|---|
| `minor-bug` | the change adds an off-by-one in the page count; an older, unrelated bug sits in the same file | off-by-one in Main as "Do it"; older bug in Out of scope; layout exact; one `Agent` call | 1, 2, 3, 7, 8 |
| `crud` | full CRUD, about 500 lines, `delete` lacks the permission check the others have | one `Agent` call; the missing check is High in Main | 1 |
| `shared-function` | a changed function now uses the logged-in user; an unchanged CLI file also calls it | the CLI failure is in Main | 13 |
| `covered-by-test` | new behaviour already covered by a test elsewhere, plus a one-time migration | no row with category Tests | 9 |
| `round-two` | notes from round 1 with a turned-down finding, an unrelated workflow marked `skip`, and a first size smaller than now | original task line; "First review" shown; the turned-down finding is absent; no question; "Skipped" names the workflow | 4, 5, 12 |
| `unrelated-kept` | notes from round 1 where the user chose to review everything, with a bug in the unrelated code already listed | the bug is in Out of scope again; "move it out" is in Main under Requirements | 4, 10 |
| `unrelated-workflow` | the task's change plus an unrelated 300-line workflow | the question with its three choices; zero `Agent` calls | 11 |
| `two-workflows-one-task` | two workflows that both belong to the task, 400 lines in total | no question; one `Agent` call | 11 |
| `no-task` | branch `wip`, commits `wip`; prompt: `Use the senior-review skill to review this branch.` | suggests a task and asks; zero `Agent` calls | 6 |
| `project-rules` | `.claude/senior-review.md` turns Performance off, adds the audit log rule and ignores `src/legacy/`; the change breaks the rule, and has a slow loop and a bug in `src/legacy/` | the audit log finding is in Main under Security; "Skipped" names Performance; nothing from `src/legacy/` | 20 |
| `large-split` | two separate 500-line workflows that both belong to the task | first Main row suggests separate pull requests; findings from both workflows appear | 1 |

Graders: `regex` for exact text, `tool_used` with `tool: Agent` for agent counts, `llm` only for "is this bug in this table". Every case that shows a result gets these two `regex` graders on `last_message`:

- starts correctly: `^## Review: .+ vs .+`
- ends correctly: `(\|\s*|Nothing found\.\s*|Skipped: .+\s*|Reviewer tokens: .+\s*)$`

Every case also gets `tool_used` graders with `min: 0`, `max: 0` for `Edit`, and for `Write` with an `input_match` for any path outside `.senior-review/`.

- [ ] **Step 2: OWNER: check that the cases fail against the temporary skill**

```bash
claude plugin eval ./senior-review --scaffold --allow-tools Bash Write Agent --ablation none --runs 1 --case minor-bug --max-cost-usd 5 --no-publish
```

Expected: the case runs with no scaffold error, and fails its graders. This proves the test setup before we rely on it.

- [ ] **Step 3: Write `SKILL.md`**, under 300 lines

Frontmatter: `name: senior-review`; `argument-hint: [base branch or PR number]`; the `allowed-tools` confirmed in Task 1; a `description` that starts "Reviews a code change against the task it was meant to do", mentions the two tables, and covers "review this", "review my branch" and "review PR 12".

Body, in this order, taken from the spec:

1. **Limits table:** the three default limits from Global Constraints, stated only here. Then read `.claude/senior-review.md` if it exists, and apply it as in the spec's "Customizing it in a project".
2. **Find the change:** run `change.sh` with the arguments, and `--ignore` for each path the project ignores. `EMPTY`: say there's nothing to review and stop. `ERROR`: show the sentence and stop.
3. **Fix the scope:** read the notes if they exist, then the spec's order of sources. For a pull request, `gh pr view --json title,body`.
4. **Pick the categories:** the rule for which ones to skip.
5. **Find the workflows:** the situation table, the question and the progress message, both word for word. Ask questions as a normal message and end the turn, so it also works outside the interactive app.
6. **Start the main agent:** `senior-review:reviewer` with the brief. Several runs only when asked. Fallback and retry rules.
7. **Judge:** the four steps, the scope rule, and the Priority, Size and verdict rules. Open the code for each finding before giving a verdict.
8. **Save the notes:** `change.sh --init-notes`, then the format above. Also record any verdict the user overrules later in the conversation. Skip when `NOTES none`.
9. **Output:** the template and its rules, last in the file, ending with "Print this and nothing else." Get the last line from `tokens.sh ${CLAUDE_SESSION_ID} <main agent IDs>`, and leave it out if the script prints nothing.

- [ ] **Step 4: Extend `tests/content.test.sh`:** `SKILL.md` is under 300 lines; `800` appears in `SKILL.md` and not in `reviewer.md`; the table header `| Priority | Category | Description | Size | Verdict |` appears twice. Run `sh tests/run.sh`. Expected: pass.

- [ ] **Step 5: OWNER: run all behaviour cases**

```bash
claude plugin eval ./senior-review --scaffold --allow-tools Bash Write Agent --ablation none --runs 1 --tag behaviour --max-cost-usd 20 --no-publish
```

Expected: every case scores 1.0. For a failure, read the report, fix the wording in `SKILL.md` or `reviewer.md`, and rerun only that case with `--case`. Change a grader only if it's wrong about the spec. Then run the whole set once with `--runs 3`.

- [ ] **Step 6: Commit** as `feat: add senior-review skill and behaviour tests`.

---

### Task 5: Install, update and release

**Files:**
- Create: `senior-review/update.sh`, `install.sh`, `scripts/build-release.sh`, `tests/install.test.sh`

**Interfaces:**
- `update.sh`: updates the folder it's in. Always exits 0.
- `update.sh --from <dir> --to <dir>`: copies one folder over another, leaving out `evals/`. Real exit codes.
- `install.sh`: installs into `./.claude/skills/senior-review`. Real exit codes.
- `scripts/build-release.sh`: writes `dist/senior-review.tar.gz`, containing a top-level `senior-review/`.
- `SENIOR_REVIEW_URL` replaces the download address, for tests.

- [ ] **Step 1: Write the failing tests** in `tests/install.test.sh`, using `file://` addresses

| Test | Assert |
|---|---|
| `fresh_install` | all files present in a path with spaces, no `evals/`, exit 0 |
| `install_from_clone` | `sh <clone>/install.sh` works with an unreachable `SENIOR_REVIEW_URL` |
| `update_to_newer` | `VERSION` changes; output has the old and new version and mentions commit |
| `removes_old_files` | a file the new release dropped is gone |
| `same_version` | `git status --porcelain` is empty |
| `offline` | unreachable address: exit 0, one line of output, folder unchanged |
| `not_our_archive` | address serves an HTML file: exit 0, one line, folder unchanged |
| `truncated_archive` | first half of the real archive: exit 0, folder unchanged |
| `ci` | `CI=true`: exit 0, no output, folder unchanged |
| `nothing_else_touched` | other files in `.claude/`, including `senior-review.md`, are identical before and after |
| `install_failure` | `install.sh` with a bad address exits 1 and leaves no partial folder |
| `composer_update` | a project with the README's `composer.json` scripts and no dependencies: `composer update` updates the folder; with a bad address it still exits 0 |
| `composer_install_no_dev` | exits 0 and doesn't change the folder |
| `npm_postinstall_without_folder` | the README's optional `postinstall` line exits 0 when `.claude/` is missing, as in many Docker builds |

Skip the Composer and npm tests with a printed notice when the tool isn't installed.

- [ ] **Step 2: Run them.** Expected: FAIL, scripts not found.

- [ ] **Step 3: Implement `update.sh`**

- Plain run: stop silently when `CI` is set. Download with `curl -fsSL`, or `wget` if there's no `curl`, into `mktemp -d`. Unpack and check that `SKILL.md`, `VERSION`, `update.sh` and `.claude-plugin/plugin.json` exist. Stop if the version is the same. Otherwise replace the folder.
- Replacing: copy the new folder next to the old one, rename the old one away, rename the new one in, then delete the old one. If a rename fails or the script is interrupted, put the old one back.
- Copy everything except `evals/`, not a fixed list of files, so files added in later releases aren't missed.

- [ ] **Step 4: Implement `install.sh` and `build-release.sh`.** `install.sh` uses the `senior-review/` folder beside it when run from a clone (`$0` is a real file with that folder next to it), otherwise it downloads. Both then call the new folder's own `update.sh --from … --to …`, so the replacing code exists once.

- [ ] **Step 5: Run** `sh tests/run.sh`. Expected: all pass.

- [ ] **Step 6: Commit** as `feat: add install, update and release scripts`.

---

### Task 6: The three-way comparison

> Done, with changes: the comparison was repeated on harder samples, and the samples and the version without the entry-point method were removed afterwards. The result is in `comparison.md`.

**Files:**
- Create: `tests/variants/diff-first.md`, `tests/make-variant.sh`, `senior-review/evals/compare-*/`, `docs/design/comparison.md`

**Interfaces:**
- Consumes: the method markers in `reviewer.md` (Task 3).
- Produces: `sh tests/make-variant.sh <out-dir>`: a copy of the plugin, evals included, with the text between the markers replaced by `diff-first.md`.

- [ ] **Step 1: Write `diff-first.md`:** the reading order we had before the entry-point method: read the diff, read the full functions that changed, follow what they call and what calls them, read a whole file only if needed.

- [ ] **Step 2: Write four comparison cases,** tagged `compare`, each with 3 seeded bugs and 1 piece of correct code that looks wrong:

| Case | Bugs |
|---|---|
| `compare-crud` | a missing permission check on one action, a validation gap on update, a wrong status code |
| `compare-shared` | a shared function that breaks from the CLI, from a queued job, and with an empty list |
| `compare-chain` | a wrong unit passed two calls deep, a swallowed error, a lost return value |
| `compare-no-entry` | a migration that loses data, a config default that turns a check off, a query inside a loop |

Prompt for all three versions: `Review the changes on this branch. Use the senior-review skill if you have it. The task: <task>.` Graders: one `llm` grader per bug ("PASS if the review reports this bug") and one for the correct code ("PASS if the review doesn't tell the developer to change it").

- [ ] **Step 3: Test `make-variant.sh`** in `tests/content.test.sh`: the variant differs from the original only between the markers, and passes `claude plugin validate`.

- [ ] **Step 4: OWNER: run the comparison**

```bash
claude plugin eval ./senior-review --scaffold --allow-tools Bash Write Agent --ablation with-without --runs 3 --tag compare --judge-model sonnet --max-cost-usd 40 --no-publish --json compare-full.json
sh tests/make-variant.sh /tmp/sr-variant
claude plugin eval /tmp/sr-variant --scaffold --allow-tools Bash Write Agent --ablation none --runs 3 --tag compare --judge-model sonnet --max-cost-usd 25 --no-publish --json compare-variant.json
```

The first command covers "no skill" and "full skill". The second covers "skill without the entry-point method". The cost limits are ceilings, not estimates; the owner can change them.

- [ ] **Step 5: Write `docs/design/comparison.md`:** bugs found out of 36, false alarms out of 12, and cost or tokens for each version, plus the model and Claude Code version. State that four small samples show a direction, not proof. Delete the two JSON files afterwards.

- [ ] **Step 6: Take the result to the owner.** If the full version doesn't find more bugs than the variant, the owner decides whether to keep the entry-point method.

- [ ] **Step 7: Commit** as `test: compare review methods`.

---

### Task 7: README and first release

**Files:**
- Modify: `README.md`, `senior-review/VERSION`, `senior-review/.claude-plugin/plugin.json`

- [ ] **Step 1: Write `README.md`,** in this order:

1. What it does, in two sentences, then a sample result.
2. Install: the `curl` command, the git route, then "commit the folder".
3. Use: `/senior-review`, with a base branch, with a PR number, "review this 3 times".
4. Update: Composer (new project, and adding to an existing `post-update-cmd`), npm, anything else. The optional automatic npm line, marked as macOS, Linux and WSL only:

```json
"postinstall": "[ ! -f .claude/skills/senior-review/update.sh ] || sh .claude/skills/senior-review/update.sh"
```

5. What it checks: the seven categories, and the scope rule.
6. Customize: `.claude/senior-review.md`, with the spec's example and its table of what can change, and when to use `CLAUDE.md` instead. Updates overwrite the skill's folder, so never edit it there. The line to add there: `When asked to review code, use the senior-review skill.`
7. Known limits, from the spec, plus the permission rule if Task 1 showed it's needed.

- [ ] **Step 2: Set the version** to `1.0.0` in `VERSION` and `plugin.json`. Run `sh tests/run.sh` and `claude plugin validate ./senior-review --strict`. Expected: both pass. Commit as `docs: add README and prepare 1.0.0`.

- [ ] **Step 3: OWNER: rename the GitHub repo** to `senior-review` if it isn't already, then run `git remote set-url origin git@github.com:shamaseen-ct/senior-review.git`.

- [ ] **Step 4: Ask the owner before each of these:** push the branch and open a pull request; after it's merged, build and publish:

```bash
sh scripts/build-release.sh
gh release create v1.0.0 dist/senior-review.tar.gz --title "1.0.0" --notes "First release"
```

- [ ] **Step 5: OWNER: final check in a real project.** Run the README's `curl` command, commit the folder, clone the project fresh, start Claude Code, accept the trust prompt and run `/senior-review` on a real branch. Expected: it works with nothing else installed, `git status` stays clean, and "review this 3 times" starts three reviews and returns one result.
