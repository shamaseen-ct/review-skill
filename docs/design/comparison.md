# Does the skill find more bugs?

Tested on 2026-12-31 with Claude Code 2.1.358 and Claude Opus 5.6: four small sample changes with three planted bugs each, reviewed three times by each version.

| Version | Planted bugs found | Cost per review | Time per review |
|---|---|---|---|
| Claude without the skill | 36 of 36 | $0.28 | 37 s |
| Claude with the skill | 36 of 36 | $0.53 | 75 s |
| The skill without the entry-point method | not run | | |

"Without the skill" means Claude was asked in plain words to review the branch, with the same task. It isn't Claude Code's built-in `/code-review` command, which wasn't tested.

## What this shows

- On changes this small, the skill doesn't find more bugs. Claude already finds all of them.
- The skill costs about twice as much, because a second agent does the reviewing and the main thread checks each finding.
- The samples are too easy to compare review methods. With every bug already found, no version can do better, so the third version wasn't run.

## What it doesn't show

- **Larger changes.** The largest sample here is about 100 lines. Following every entry point should matter more when callers are spread over many files, but that hasn't been tested.
- **False alarms.** Each sample also had a piece of code that was meant to look wrong but be right. In two of the four samples that was a mistake: the code had a real problem, and both versions reported it. The other two were never reported as problems by either version.

## What the skill adds

The behaviour samples test this part: findings split into this task and other tasks, a verdict and size for each, the same layout every time, and later rounds held to the original task. They ran only with the skill, so they show that it works, not how Claude does without it.
