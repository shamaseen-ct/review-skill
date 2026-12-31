. "$(dirname "$0")/../base.sh"
. "$(dirname "$0")/../order-csv.sh"

git switch -q -c wip
add_order_csv
save "wip"
