---
name: senior-review
description: Temporary probe that checks how the senior-review plugin loads. Use only when the user types /senior-review.
allowed-tools: Bash("${CLAUDE_SKILL_DIR}/scripts/change.sh" *), Bash("${CLAUDE_SKILL_DIR}/scripts/tokens.sh" *), Edit(/.senior-review/**)
---

This is a layout probe, not a review. Do these steps in order, then print the report.

1. Run `"${CLAUDE_SKILL_DIR}/scripts/change.sh" probe`.
2. Run `"${CLAUDE_SKILL_DIR}/scripts/tokens.sh" probe`.
3. With the Write tool, create `.senior-review/probe.md` containing the word `probe`.
4. Start one agent of type `senior-review:reviewer` with this prompt: `LEVEL 1. Follow your instructions.`

Report, one line each:

- `SKILL_DIR=${CLAUDE_SKILL_DIR}`
- `SESSION=${CLAUDE_SESSION_ID}`
- `SCRIPTS=` the output of both scripts
- `NOTES=` whether the file was written, and the exact error if not
- `AGENT=` the agent's full reply, and the exact error if it could not start
