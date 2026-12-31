# Does the skill find more bugs?

**No, not in a way that matters.** On hard samples with well-hidden bugs, Claude without the skill found 100 of 105 and the skill's reviewer found 102 of 105. The skill is worth using for how it sorts and limits a review, not for finding more.

"Without the skill" means Claude was asked in plain words to review the branch, with the same task. It isn't Claude Code's built-in `/code-review` command, which wasn't tested.

## Hard samples

Tested on 2026-12-31 with Claude Opus 5.6. The bugs cover all seven categories and all priorities, and many can only be seen in files that the change doesn't touch. The large branch combines both small changes with ten ordinary features. The samples were built for this one comparison and aren't in the repository.

| Sample | Reviews of each | Without the skill | The skill's reviewer |
|---|---|---|---|
| Waitlist, about 200 lines, 15 bugs | 1 | 14 | 14 |
| Moving a booking, about 160 lines, 16 bugs | 1 | 16 | 16 |
| Large branch, about 1,000 lines, 37 bugs | 2 | 35 and 35 | 36 and 36 |
| **Total** | 4 | **100 of 105** | **102 of 105** |
| Tokens per review of the large branch | | about 103,000 | about 128,000 |
| Time per review of the large branch | | about 2 minutes | about 3 minutes |

- **The gap is one bug.** A cache time was given in milliseconds instead of seconds. The skill's reviewer found it in 3 of 3 reviews, and Claude without the skill in 1 of 3. That's too few reviews to rule out luck.
- **All six reviews missed the same bug:** the class list runs one more query for every class.
- **Two older bugs, not caused by the change:** the skill's reviewer reported at least one of them as an older bug in 3 of 4 reviews. Claude without the skill reported neither in any review.
- **A loophole in the refund rules** (move to a later class, then cancel) was reported by Claude without the skill in 3 of 3 reviews, and by the skill's reviewer in 1 of 3.
- **False alarms:** neither version reported the code that was meant to look wrong but be right. Real bugs that weren't planted were found by both, but not all of them were checked by hand.

These reviews ran as agents inside one session. They test the skill's reviewer, not the last step, where the main thread checks each finding. That step adds tokens and time that aren't in the table.

## Easy samples

Tested on 2026-12-31 with Claude Code 2.1.358 and Claude Opus 5.6: four small sample changes with three planted bugs each, reviewed three times by each version.

| Version | Planted bugs found | Cost per review | Time per review |
|---|---|---|---|
| Claude without the skill | 36 of 36 | $0.28 | 37 s |
| Claude with the skill | 36 of 36 | $0.53 | 75 s |
| The skill without the entry-point method | not run | | |

These samples were too easy to compare anything: every bug was found every time. They do show the cost of a full run, which is about twice as much with the skill, because a second agent does the reviewing and the main thread checks each finding. The version without the entry-point method wasn't run.

## What the skill adds

The behaviour samples test this part: findings split into this task and other tasks, a verdict and size for each, the same layout every time, and later rounds held to the original task. They ran only with the skill, so they show that it works, not how Claude does without it.
