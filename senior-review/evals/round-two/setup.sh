. "$(dirname "$0")/../base.sh"
. "$(dirname "$0")/../order-csv.sh"
. "$(dirname "$0")/../order-notes.sh"

# The branch has grown since round 1, and round 1 turned a finding down.
git switch -q -c feature/order-csv
add_order_csv
save "Download an order as CSV"
add_order_notes
save "Add notes to orders"
cat > "$(notes_file)" <<'EOF'
task: let customers download an order as a CSV file
task-source: the user
first-review: 3 files, +37 lines
unrelated-workflows: Order notes = skip

## Round 1
| Table | Priority | Category | Where | Code | Description | Verdict |
|---|---|---|---|---|---|---|
| Main | Low | Code quality | src/csv.js:3 | const HEADER = 'id,status,total'; | The CSV header repeats the field names instead of building them from one list | Don't: three fixed columns are easier to read this way |
EOF
