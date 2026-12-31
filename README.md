# senior-review

A code review skill for [Claude Code](https://claude.com/claude-code) that you commit to your project, so everyone on it gets the same review. It finds the problems in a change, and separates what to fix now from what belongs in another task, so a task doesn't keep growing with every round of review.

It works with any language and framework. A result looks like this:

> **Review: feature/invoices vs main (round 2)**
>
> Task: let customers download invoices as PDF<br>
> First review: 5 files, +140 lines. Now: 6 files, +170 lines. After all "Do it" items: about 6 files, +180 lines
>
> **Main**
>
> | Priority | Category | Description | Size | Verdict |
> |---|---|---|---|---|
> | High | Security | `InvoiceController:42`: any user can open another user's invoice | Small, 1 file | Do it: real data leak, one-line fix |
> | Low | Code quality | `InvoiceService:88`: PDF options are built in two places | Small, 1 file | Don't: they're about to differ, merging would be undone |
>
> **Out of scope**
>
> | Priority | Category | Description | Size | Verdict |
> |---|---|---|---|---|
> | Medium | Performance | `InvoiceController:15`: the invoice list loads every invoice at once | Med, 3 files | Do it as its own task: slow for large customers, was there before |
>
> Reviewer tokens: 49,500 new, 34,300 cached, 5,000 written (1 agent)

## Install

Run this in your project's root folder:

```sh
curl -fsSL https://raw.githubusercontent.com/shamaseen-ct/senior-review/main/install.sh | sh
```

Or, if you'd rather read the script first:

```sh
git clone https://github.com/shamaseen-ct/senior-review.git ../senior-review
sh ../senior-review/install.sh
```

Then commit `.claude/skills/senior-review/`. Everyone who pulls the project has the skill, with nothing to install.

## Use

Start Claude Code in the project's root folder. The first time, it asks if you trust the folder; the skill loads after you accept. Then type this in the chat:

```
/senior-review
```

You can also say what to review:

| Type | What it reviews |
|---|---|
| `/senior-review` | Your branch, including changes you haven't committed yet |
| `/senior-review develop` | The same, compared with `develop` |
| `/senior-review 12` | Pull request 12 (needs the [GitHub CLI](https://cli.github.com)) |
| `/senior-review` and "review this 3 times" | Three separate reviews, combined into one result |

It takes the task from what you said, a ticket you point to or the pull request. If none of them explains the change, it suggests a task and asks you.

To have Claude use this skill whenever someone asks for a review, add this line to your project's `CLAUDE.md`:

```
When asked to review code, use the senior-review skill.
```

## Update

`update.sh` gets the latest release and replaces the skill's folder. Look at the changes and commit them like any other update. It never makes the command that calls it fail, and it does nothing in CI or in a production install (`CI` or `NODE_ENV=production` is set, `npm install --omit=dev`, `composer --no-dev`).

**Composer.** This updates the skill on every `composer update`:

```json
"scripts": {
  "review:update": "sh .claude/skills/senior-review/update.sh",
  "post-update-cmd": ["@review:update"]
}
```

If you already have a `post-update-cmd`, add `"@review:update"` to its list.

**npm.** This updates the skill when you run `npm run review:update`:

```json
"scripts": {
  "review:update": "sh .claude/skills/senior-review/update.sh"
}
```

npm can't run something only after an update. To check on every `npm install` instead, on macOS, Linux and WSL, add this as well:

```json
"postinstall": "[ ! -f .claude/skills/senior-review/update.sh ] || sh .claude/skills/senior-review/update.sh"
```

**Anything else.** Run this yourself, or from a Makefile or another tool:

```sh
sh .claude/skills/senior-review/update.sh
```

## What it checks

| Category | Looks for |
|---|---|
| Requirements | Missing or half-done parts of the task, and changes the task doesn't need |
| Correctness | Bugs |
| Security | Missing permission checks, leaked data, unsafe input |
| Performance | Work that gets slow as data grows |
| Data & compatibility | Risky migrations, and changes that break existing data or callers |
| Tests | Important behaviour that no test covers yet |
| Code quality | Code that's hard to understand or change |

It follows the code from each entry point, such as an API endpoint, a page, a command or a job, including older ones that call something you changed.

**Main** holds problems this change caused, or that stop the task from working. **Out of scope** holds everything else worth knowing, such as bugs that were already there, even serious ones.

The skill remembers earlier rounds in `.senior-review/`, which git ignores. Each round is a full review held to the original task, and a finding you turned down doesn't come back unless its code changes.

## Customize

Add a `.claude/senior-review.md` file to your project and commit it. Write it in plain words, for example:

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
| Size limits | What counts as in scope |
| Files to ignore | Every finding is checked before it's shown |
| What counts as High, Medium or Low | The review never changes your code |

Updates never touch this file. They do overwrite `.claude/skills/senior-review/`, so don't make changes in there.

Rules that also matter when writing code belong in `CLAUDE.md`. The review follows those too.

## Known limits

- The skill loads fully only when you start Claude Code in the project's root folder.
- Your organization's Claude Code settings can block skills that are stored in projects.
- Notes from earlier rounds stay on your computer. On another one, the review starts at round 1.
- The installed version is in `.claude/skills/senior-review/VERSION`, not in `composer.lock` or `package-lock.json`.
- On Windows, the scripts need Git Bash or WSL.

## For contributors: testing changes to the skill

You only need this section if you're changing the skill itself. To review your code, see [Use](#use).

Clone this repository and run these from its root folder.

**1. Check the scripts and files.** This is free and takes a few seconds:

```sh
sh tests/run.sh
```

**2. Check how the skill behaves.** This starts real Claude sessions that review small sample projects with planted bugs, then grades the results. **It uses your tokens**, and stops when the cost reaches the limit you set:

```sh
claude plugin eval ./senior-review --scaffold --allow-tools Bash Write Agent \
  --ablation none --tag behaviour --max-cost-usd 20 --no-publish
```

To try a single sample, replace `--tag behaviour` with `--case minor-bug`. The samples are in `senior-review/evals/`, and they aren't part of what gets installed in a project.

The design is in [docs/design/senior-review.md](docs/design/senior-review.md).

## License

[MIT](LICENSE)
