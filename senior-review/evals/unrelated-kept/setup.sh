. "$(dirname "$0")/../base.sh"
. "$(dirname "$0")/../order-csv.sh"
. "$(dirname "$0")/../order-notes.sh"

# In round 1 the user chose to review everything, unrelated notes included.
git switch -q -c feature/order-csv
add_order_csv
save "Download an order as CSV"
add_order_notes
save "Add notes to orders"
cat > "$(notes_file)" <<'EOF'
task: let customers download an order as a CSV file
task-source: the user
first-review: 4 files, +64 lines
unrelated-workflows: Order notes = review

## Round 1
| Table | Priority | Category | Where | Code | Description | Verdict |
|---|---|---|---|---|---|---|
| Main | Medium | Requirements | src/notes.js:1 | 'use strict'; | Order notes aren't part of this task | Do it: move them to their own pull request |
| Out of scope | High | Security | src/notes.js:25 | return { status: 201, body: addNote(order.id, body.text) }; | Anyone can add a note to anyone's order | Do it as its own task: fix it with the notes feature |
EOF
