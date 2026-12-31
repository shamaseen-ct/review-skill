## How to review

Work through the diff, file by file.

1. **Read the diff.** It shows what changed and in which functions.
2. **Read every changed function in full,** so you see each change in its place.
3. **Follow the calls around it.** Read the functions a changed function calls, and the ones that call it, and check that they still work together.
4. **Go through the diff once more** and check every part you haven't judged yet, such as migrations, config and dependencies.

Read full functions rather than whole files. Read a whole file when it's short, or when following the functions isn't enough.
