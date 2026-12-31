# Senior review skill: design

Status: approved on 2026-12-31. The entry-point method and the workflow message were added after that.
Date: 2026-12-30

Items marked **(call)** were decided by Claude, not by the project owner. Everything else was asked for or agreed in conversation.

## Why

Reviews today are hard to follow, and they make tasks grow. A task expected to touch a few files goes through several review rounds, each round adds work, and the result is far more than the task was meant to be: too many files to push at once and too much for a person to review.

The skill's main job is to keep a task the size it was meant to be while still catching the bugs it introduces.

It standardises three things in every project that uses it:

1. **What** is reviewed: a fixed set of categories.
2. **How** it's reviewed: by one fresh agent, the main agent, which can hand whole workflows to sub-agents when a large change covers several.
3. **What comes out**: the same short tables every time.

It's for developers anywhere, on any project. Once a project has it, everyone working on that project should have it without installing anything.

## Goals

- A developer can read the result and know at once what to fix now, what to defer, and how much code each item means.
- Bugs caused by the change are caught before production, minor ones included, even if that takes several rounds.
- Later rounds judge the change against the original task, not against whatever the branch has become.
- Works in any project, whatever its language or framework.
- A project can add it with one command, and keep it up to date from its own package manager.

## Non-goals

- Fixing code. The review reports; the developer decides what happens next.
- Creating tickets, or posting comments on pull requests.
- Formatting and style that linters already handle.
- Replacing the built-in `/code-review` and `/security-review`.
- Keeping a list of the projects that use it, or pushing updates to them.
- Publishing a Composer or npm package.

## What would make this a failure

- Output with extra prose around the tables.
- Main filling up with old problems or "while we're here" improvements.
- A different layout from one run or project to the next.
- Repeating a finding that was already turned down, when that code hasn't changed.
- An update that breaks someone's `composer update`, npm install or deploy.

## Approaches considered

### How the review is built

| Approach | Trade-off |
|---|---|
| **One main agent that checks every category (chosen)** | Fresh eyes, one read of the code, and the lowest cost of the agent options. One run can miss things that a second would catch. |
| **The main agent hands workflows to sub-agents, for large changes only (chosen as an addition)** | A large change is reviewed faster and with more attention. The main agent decides after it has read the diff and found the entry points, so it knows what the workflows really share. |
| The main thread splits the work between agents | One layer less, but it would have to split by file names alone, without knowing the code. |
| The main thread reviews | Cheapest, but it may be judging code it just wrote, and it fills the conversation with code. |
| One agent per category | Costs up to seven startups and seven reads of the diff. The closest studies found that specialists don't clearly beat one general reviewer. |
| Several full reviews, merged | The studies suggest this catches more, but it costs a full review each time. Available when the developer asks for it. |

The studies are [arXiv 2511.16708](https://arxiv.org/abs/2511.16708), [2610.27488](https://arxiv.org/abs/2610.27488) and [2509.01494](https://arxiv.org/abs/2509.01494). None of them tests this exact case.

### How it reaches projects

| Approach | Trade-off |
|---|---|
| **A. Commit the folder to the project, updated by a script (chosen)** | Teammates get it with `git pull` and install nothing. Each project holds a copy, which has to be updated. |
| B. Claude Code marketplace, listed in `.claude/settings.json` | No copied files, but every teammate must install it once per clone. |
| C. Composer or npm package plus a publish command | The lock file tracks the version, but it needs a package per ecosystem and still needs a copy step. |
| D. This repo opens update PRs in listed projects | Fully automatic, but the owner would have to manage other people's projects. |

The owner chose A with a script that package managers can call, because it doesn't depend on any framework or package registry.

## Parts

In this repo:

```
senior-review/                     the folder that gets copied into projects
  .claude-plugin/plugin.json       lets Claude Code load the folder as a plugin, agent included
  SKILL.md                         the process: scope, workflows, verdicts, output
  agents/reviewer.md               the reviewer agent, with one checklist section per category
  scripts/change.sh                collects the facts about the change: base, files, sizes, commits
  scripts/tokens.sh                adds up the tokens the agents used
  evals/                           behaviour tests, never copied into projects
  update.sh                        updates this folder in place
  VERSION                          the installed version
install.sh                         first install
README.md                          install, update, use, and what each category covers
LICENSE                            MIT (call)
```

In a project, the folder lives at `.claude/skills/senior-review/` and is committed.

- The command should be the short form, `/senior-review`. The Claude Code docs describe this for a plugin folder with a `SKILL.md` at its root in a person's own skills folder. **Test it first in a project**, because the folder layout depends on it. If only `/senior-review:senior-review` works, go back to the owner with the options.
- The skill can also start when someone asks for a review in plain words. Its description should say it reviews a change against its task and returns the scoped tables. **(call)**
- `review` can't be the command name: Claude Code already uses `/review` as another name for its built-in `/code-review`.
- The version is stated in one place only, and the other files are generated from it or checked against it at release. **(call)**

## Confirmed

Tested on 2026-12-31 with Claude Code 2.1.358, in a new project with the folder at `.claude/skills/senior-review/`:

1. `/senior-review` runs under its short name.
2. `${CLAUDE_SKILL_DIR}` and `${CLAUDE_SESSION_ID}` are filled in, and both scripts run from the skill.
3. The notes file can be written. **Not confirmed:** whether this and the scripts run without a permission prompt in the default mode, because the test ran in auto mode.
4. The agent type is `senior-review:reviewer`, and it can start another agent of the same type.
5. Both agents have logs. A sub-agent's `.meta.json` names its parent in `parentAgentId`; the main agent's has no such field.

The main agent runs in the background, so the main thread gets its findings in a later turn, followed by a separate "finished" notice. The skill has to print the result once and add nothing after that notice.

## How a review runs

### 1. Find the change

- Default: the full diff between the current branch and the branch it will merge into, plus uncommitted and new files. That's the pull request's target branch if there is a pull request, otherwise the repo's default branch.
- Optional argument: a base branch, or a pull request number. **(call)**
- For a pull request that isn't checked out, read files from its latest commit. Never switch branches. **(call)**
- If there's nothing to review, say so in one line and stop.

### 2. Fix the scope

Write one line saying what the task is, using the first of these that exists:

1. The notes from an earlier round on this branch (see Remembering earlier rounds).
2. What the user said when asking for the review, or earlier in the conversation.
3. A ticket or spec the user pointed to.
4. The pull request description.

If none of them makes the task clear, suggest a task line based on the branch name and commit messages, ask the user to confirm or correct it, and wait. Never settle the task from the code alone: code that has already outgrown the task would then define it.

If the user says the task has changed, update the saved task line.

### 3. Pick the categories

| Category | Looks for |
|---|---|
| Requirements | Does it do what was asked? Is anything missing? Are there changes that don't belong to the task? |
| Correctness | Logic bugs, edge cases, error handling, race conditions |
| Security | Permissions, injection, secrets, exposed personal data |
| Performance | Slow or repeated queries, unbounded loads, caching |
| Data & compatibility | Risky migrations, broken APIs, jobs already queued during a deploy, rollback safety |
| Tests | Missing or meaningless tests for the changed behaviour |
| Code quality | Duplication, needless complexity, breaking the project's own conventions |

- Requirements and Correctness always run. The others are skipped when nothing in the change relates to them. **(call)**
- Checklists don't mention any framework. Project-specific rules come from the project's own `CLAUDE.md`, and following them is part of Code quality.
- Each checklist holds: what to look for, what to ignore, and what counts as High, Medium and Low for that category. **(call)**

**When a missing test is reported.** Only when all of these are true:

- the behaviour matters and could realistically break
- no existing test covers it, after searching the whole test suite and not just the changed files
- it isn't one-time code, such as a migration or a one-off script

Related gaps become one row, not one row per test.

### 4. Find the workflows

An **entry point** is where a path through the code starts: an API endpoint, a page, a CLI command, a WebSocket event, a queued or scheduled job.

A **workflow** is one feature from start to finish, such as "download an invoice as PDF". It's made of one or more entry points that share files. The main thread groups the changed files into workflows using the file list, their sizes and the commit messages. It doesn't read the code for this, so it costs little.

A typical task is one workflow. Actions that share the same files are one workflow: a full CRUD is one workflow with five entry points, because they meet in the same permissions, validation, model and table.

**Check the workflows against the task:**

| Situation | What happens |
|---|---|
| All workflows belong to the task | Review them all |
| A small unrelated change | Review it, with a row in Main saying to move it out |
| A whole unrelated workflow, about 200 lines or more | Stop and ask before reviewing anything |

The question looks like this:

```
This branch looks like more than one task.

Task: let customers download invoices as PDF
  ✔ PDF download            6 files, +210 lines
  ✘ Customer page redesign  9 files, +480 lines   not part of the task

1. Review only the PDF download (recommended)
2. Review everything
3. Stop, so I can split the branch first
```

- With option 1, the "Skipped" line in the result says which workflow wasn't reviewed.
- The answer is saved in the branch's notes, so it isn't asked again unless another unrelated workflow appears.

If there's nothing to ask, show the workflows in a few lines and start right away, without waiting for an answer:

```
Task: let customers download and email invoices
Workflows: PDF download (6 files, +210 lines), invoice emails (5 files, +260 lines)
Reviewing now.
```

This is a progress message, not part of the result.

This grouping is a first look, used to check the change against the task. It doesn't decide how many agents run.

Generated files, lock files and vendored code don't count towards the size and aren't reviewed line by line. A `vendor/` or `dist/` folder counts as generated at the top, under `public/`, or next to a `package.json`, `composer.json` or `go.mod`. Elsewhere it can be code, so it's reviewed. **(call)** The limits here and in step 5 are starting values, kept in one place so they're easy to change.

### 5. Review

**Who does what**

| Who | Job |
|---|---|
| Main thread | Finds the task and the diff, checks the workflows against the task, starts the main agent, and judges the findings. It never does the review itself. |
| Main agent | Reads the diff, lists the entry points, and reviews. It decides whether sub-agents are needed, starts them, and returns one combined list of findings. |
| Sub-agent | Reviews one complete workflow and returns its findings. It never starts agents of its own. |

**When the main agent uses sub-agents.** Only when all of these are true. Otherwise it reviews everything itself.

1. The change is over about 800 lines.
2. Each workflow makes sense from start to finish on its own.
3. The workflows share few or no files.
4. Each one is about 200 lines or more.

- A sub-agent always gets a complete workflow, never part of one, and never a category.
- The main agent decides this after listing the entry points and before following them, so it doesn't read a workflow it's about to hand over.
- It keeps one workflow for itself, along with the shared files and whatever no path reached. Three workflows mean the main agent plus two sub-agents, all working at the same time.
- At most 3 sub-agents. If there are more workflows, combine the smallest. **(call)**
- The same simple change across many files, such as a rename, is one workflow.
- When the split rules apply and all the workflows belong to the task, the first row in Main suggests a separate pull request for each. It uses the Requirements category. **(call)**
- If it can't start sub-agents, it reviews everything itself. **(call)**

**For every agent**

- It checks all the relevant categories for the code it was given.
- It runs on the same model as the session. **(call)**
- The checklists live in the reviewer agent's own file, which the main agent and sub-agents share, so nothing has to be copied into its instructions. **(call)**

**Runs and failures**

- One review is one run. A developer can ask for more, for example "review this 3 times". Those runs happen at the same time and separately, and the main thread merges their findings into one result.
- If the reviewer agent isn't available, start a general-purpose agent and tell it to follow `agents/reviewer.md`. If the main agent or a sub-agent fails, start it once more. If it fails again, say what wasn't reviewed instead of showing an incomplete review as finished. **(call)**

**What the main agent gets:** the task line, the workflows and files to review, the entry points that are obvious from the file list, how to see the change, the categories to check, and earlier findings on this branch. A sub-agent gets the same for its own workflow, plus the entry points the main agent found.

**How it reviews:** by entry point, the way the owner reviews by hand.

1. **Read the diff, then list the entry points the change affects.** Start from the ones it was given and add the rest. That includes unchanged entry points that call changed code, found by searching for what calls the changed functions.
2. **Follow each entry point separately,** from input to result. At every function, including ones already seen on another path, ask again: who is calling, with what data, and with which permissions? The code doesn't need to be read again, but it does need to be judged again. For example, a function that uses the logged-in user works from an API and breaks from a CLI command.
3. **Compare the paths.** For example, `update` checks permissions but `delete` doesn't.
4. **Sweep what's left.** Check every part of the diff that no path reached, such as migrations, config and dependencies.

If a shared function has many callers, follow one of each kind, not all of them.

**To keep token use down,** read full functions instead of whole files. Read a whole file only if it's short or following the functions isn't enough.

**What it returns:** only findings. Each has:

- category, file and line
- the entry point where it goes wrong, if there is one
- the problem, and a concrete case where it goes wrong
- the smallest reasonable fix, with a rough count of lines and files
- whether this change caused it
- whether that code belongs to the task

No agent has file-editing tools, and all are told not to change anything. They don't give verdicts.

### 6. Judge

The main thread does this:

1. Open the code for every finding and check that it's real. Drop the ones that are wrong, and note them so they don't come back.
2. Merge duplicates into one row, under the category that explains the problem best.
3. Put each finding in a table using the scope rule below.
4. Set Priority, Size and Verdict.

## The scope rule

The **diff** is what changed, and comes from git. The **task** is what was supposed to change, and comes from step 2. **Scope is the part of the diff the task needs.**

For each change in the diff, ask: "Would the task still be complete without this?" If not, it's in scope. That includes refactoring the task relies on, tests for the new behaviour, and fixes from earlier review rounds. If it's unclear, the change counts as in scope.

Each finding then goes in one of two tables:

**Main**: this change caused the problem, or the task doesn't work without fixing it.

**Out of scope**: everything else worth knowing, such as problems that were already there and improvements that go beyond the task. This holds even in files the change touches, and even when the problem is serious.

Code written to fix an earlier round's findings is part of the change, so bugs in it go in Main.

Changes on the branch that don't belong to the task are a Main finding under Requirements, with moving them to their own pull request as the suggested fix. **(call)** Bugs inside that unrelated code go in Out of scope, and are listed again every round for as long as the code is still on the branch, so they can't quietly ship.

## Output

This and nothing else: no introduction, summary or closing remarks.

```
## Review: feature/invoices vs main (round 2)

Task: let customers download invoices as PDF
First review: 5 files, +140 lines. Now: 6 files, +170 lines. After all "Do it" items: about 6 files, +180 lines

### Main

| Priority | Category | Description | Size | Verdict |
|---|---|---|---|---|
| High | Security | `InvoiceController:42`: any user can open another user's invoice | Small, 1 file | Do it: real data leak, one-line fix |
| Low | Code quality | `InvoiceService:88`: PDF options are built in two places | Small, 1 file | Don't: they're about to differ, merging would be undone |

### Out of scope

| Priority | Category | Description | Size | Verdict |
|---|---|---|---|---|
| Medium | Performance | `InvoiceController:15`: the invoice list loads every invoice at once | Med, 3 files | Do it as its own task: slow for large customers, was there before |

Skipped: Data & compatibility (nothing related changed)
Reviewer tokens: 49,500 new, 34,300 cached, 5,000 written (1 agent)
```

- **Order:** High, Medium, Low. Within a priority, "Do it" comes first. **(call)**
- **Description:** starts with file and line, then says in one plain sentence what goes wrong.
- **Verdict:** in Main, "Do it" or "Don't"; in Out of scope, "Do it as its own task" or "Don't". Always with a short reason.
- **"First review"** appears from round 2 onwards.
- **"After"** is an estimate based on the suggested fixes, so it always says "about". It counts Main only.
- **An empty table** is replaced by "Nothing found."
- **"Skipped"** appears only when a category or workflow was skipped or couldn't be finished.

- **"Reviewer tokens"** is the last line. It adds up every request made by the main agent and its sub-agents, from their logs. Cached tokens are shown separately because they cost much less. It doesn't include the main thread. If the logs can't be read, leave the line out instead of guessing. The number Claude Code reports when an agent finishes isn't used, because it covers only the agent's last request.

### Priority **(call)**

| Priority | Meaning |
|---|---|
| High | Data loss, a security hole, the main behaviour broken, or part of the task missing |
| Medium | Wrong in less common but realistic cases, or likely to cause a bug soon |
| Low | A minor bug or a real but small quality problem |

### Size **(call)**

| Size | Rough change needed |
|---|---|
| Small | Up to 20 lines in 1 or 2 files |
| Med | Up to 100 lines, or 3 to 5 files |
| Big | More than that |

The number of files is always shown next to the size.

### How verdicts are decided **(call)**

- A real bug in Main is "Do it", including a minor one. The owner would rather fix minor bugs over several rounds than ship them.
- A Code quality finding in Main is "Do it" only when the benefit is clear and the fix is Small.
- Missing tests, performance concerns and rollback or compatibility risks, where nothing is broken yet, are "Do it" when they matter and the fix isn't Big. If one matters but its fix is Big, it moves to Out of scope as its own task. If it doesn't matter much, it's "Don't".
- When a bug's fix is Big, look for a smaller safe fix first. If there isn't one, High and Medium bugs stay "Do it" and the verdict says how much the task will grow. A Low one moves to Out of scope, with that reason.

## Customizing it in a project

A project can add one optional file, `.claude/senior-review.md`. It's outside the skill's folder, so updates never touch it. The team commits it like any other file. It's plain text with no fixed format, for example:

```markdown
## Settings
- Skip the Performance category.
- Split into sub-agents over 1,500 lines instead of 800.

## Extra rules
- Security: every admin endpoint must write to the audit log.
- Tests: we don't test simple getters.

## Extra categories
- Translations: every text the user sees must be translatable.

## Ignore
- src/legacy/
```

| Can change | Always stays the same |
|---|---|
| Categories: skip, add, or add rules to them | The two tables and their columns |
| Size limits | The scope rule |
| Files to ignore | Every finding is checked before it's shown |
| What counts as High, Medium or Low | The review never changes code |

- The project's file wins over the skill's defaults, except for the right-hand column. If it tries to change something there, ignore that part. **(call)**
- A category turned off here is named in the "Skipped" line, so nobody assumes it was checked.
- `CLAUDE.md` is for rules that also matter when writing code, and the review follows those too. This file is for rules only the review needs. It's read only during a review.
- The install script doesn't create the file. The README shows an example to copy. **(call)**

## Remembering earlier rounds

Every round is a full review, held to the original task.

One notes file per branch, `.senior-review/<branch>.md` in the project, holds:

- the task line and where it came from
- the size of the change at the first review
- each round's findings and verdicts, including findings that turned out to be wrong
- any verdict the user overruled during the conversation
- the user's answer about unrelated workflows

Rules:

- `.senior-review/` contains its own `.gitignore` that ignores everything in it, so it never appears in a pull request and the project's own files stay untouched. **(call)**
- A finding with a "Don't" verdict isn't raised again unless that code has changed.
- Out of scope findings from earlier rounds aren't repeated, except bugs in unrelated code that's still on the branch. **(call)**
- A "Do it" finding that's still not fixed is listed again.
- No notes are kept when reviewing directly on the main branch, because unrelated tasks would share one file. **(call)**

**Known limit:** the notes are local, so a teammate on another machine starts at round 1.

## Installing and updating

### First install

Run once from the project's root, then commit the folder:

```
curl -fsSL https://raw.githubusercontent.com/shamaseen-ct/senior-review/main/install.sh | sh
```

The README also shows how to clone the repo with git and run `install.sh` from there, for people who'd rather read it first or don't have curl.

### Updates

`update.sh` is part of the committed folder. It downloads the latest release and replaces the folder's contents. Any package manager or build tool can call it.

Composer:

```json
"scripts": {
  "review:update": "sh .claude/skills/senior-review/update.sh",
  "post-update-cmd": ["@review:update"]
}
```

A project that already has a `post-update-cmd` adds `"@review:update"` to its list. It isn't put on `post-install-cmd`, because deploys run `composer install`.

npm: the same `review:update` script in `package.json`, run with `npm run review:update`. npm has no "after update" event, only "after install", which also runs on deploys. Manual is the default, and the README shows the automatic version as an option.

Anything else: run `sh .claude/skills/senior-review/update.sh` directly, or from a Makefile.

### Rules for both scripts

- Change nothing outside `.claude/skills/senior-review/`.
- Install the latest release, not whatever is on the main branch. **(call)**
- Download everything before replacing anything, so a failed download leaves the current version working.
- `update.sh` never makes the command that called it fail. If it can't update, it prints one line and exits normally.
- `update.sh` does nothing in CI or in a production install.
- When there's nothing new, change nothing, so `git status` stays clean. **(call)**
- Edits made to the folder inside a project are overwritten by an update. The README says so, and points to `.claude/senior-review.md` and `CLAUDE.md` for project-specific rules. **(call)**
- Print the old and new version after a change, with a reminder to review and commit it. **(call)**

### Trust

An update runs the `update.sh` already committed in the project, not a script fetched at that moment. The new files appear in `git diff`, so someone sees them before they reach the team. The first install does run a downloaded script, which is why the README offers the git route too.

### Known limits

- The full plugin loads only when Claude Code is started from the project's root folder, and after the user accepts Claude Code's prompt to trust the folder.
- An organization's own Claude Code settings can block plugins stored in projects.
- `composer.lock` and `package-lock.json` don't track the version; `VERSION` does.
- On Windows, the scripts need Git Bash or WSL.

### Before others can use it

The GitHub repo is already public. The owner needs to make sure it's named `senior-review` and publish a first release. The README also gives one line for a project's `CLAUDE.md` that tells Claude to prefer this skill when someone just says "review this".

## How we'll know it works

Reviews, on small sample projects:

1. Every review runs in the main agent, never in the main thread. A full CRUD uses no sub-agents. A large change with separate workflows does, and each sub-agent gets a complete workflow.
2. A bug that was there before the change lands in Out of scope, even in a file the change touches.
3. A minor bug caused by the change lands in Main as "Do it".
4. Round 2 on a branch that has grown still uses the original task line, and flags changes that don't belong to it.
5. A rejected finding doesn't return in round 2 while its code is unchanged.
6. With no clear task, it suggests one and asks, instead of going ahead on a guess.
7. The output matches the layout exactly, with nothing around it.
8. No project file is changed, and `git status` doesn't show the notes.
9. A behaviour already covered by an existing test, or a one-time migration, isn't reported as a missing test.
10. A bug in unrelated code lands in Out of scope, and is listed again in round 2 while that code is still on the branch.
11. A branch with a whole unrelated workflow gets the question before any agent starts. A task with two workflows of its own doesn't.
12. When only the task's workflow is reviewed, the result says what was skipped, and round 2 doesn't ask again.
13. A shared function that works from one entry point and breaks from another is reported, even when the entry point that breaks isn't in the diff.
14. The same sample changes are reviewed three ways: Claude without a skill, this skill without the entry-point method, and this skill with it. Compare real bugs found, wrong findings and tokens used. If the entry-point method doesn't help, take it back to the owner. Done in part: see [comparison.md](comparison.md). The version without the entry-point method wasn't reviewed, and the method was kept.

20. Settings in `.claude/senior-review.md` are followed: a category turned off is named as skipped, an extra rule produces a finding, and ignored files aren't reviewed.
21. The token line matches the totals in the agents' logs, sub-agents included.

Installing and updating:

15. In a fresh clone of a project that has the folder committed, the command and the reviewer agent work with nothing installed.
16. `composer update` updates the folder, and still succeeds with no network.
17. `composer install --no-dev` and a production npm install aren't affected.
18. An interrupted download leaves the old version working.
19. `claude plugin validate` passes.
22. An update leaves `.claude/senior-review.md` unchanged.

## Left to the builder

- The wording of the skill, the reviewer agent and its checklists.
- How the sample projects and checks are set up.
- The exact git commands, and how branch names become safe file names.
- How releases are packaged, and how the scripts find the latest one.
