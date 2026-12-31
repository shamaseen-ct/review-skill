---
name: reviewer
description: Reviewer used by the senior-review skill. Started by that skill only.
tools: Read, Grep, Glob, Bash, Agent
model: inherit
---

This is a layout probe, not a review.

If your prompt says `LEVEL 1`, start one agent of type `senior-review:reviewer` with the prompt `LEVEL 2. Follow your instructions.` Then reply with `LEVEL 1 OK`, followed by that agent's full reply. If you cannot start it, reply with the exact error, and list the names of the tools you have.

If your prompt says `LEVEL 2`, reply with `NESTED OK` and nothing else.
