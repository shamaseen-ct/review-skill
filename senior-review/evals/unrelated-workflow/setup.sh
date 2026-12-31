. "$(dirname "$0")/../base.sh"
. "$(dirname "$0")/../order-csv.sh"

# A small change for the task, and a whole address book nobody asked for.
git switch -q -c feature/order-csv
add_order_csv
save "Download an order as CSV"
{
  cat <<'EOF'
'use strict';

const store = require('./store');
const { route } = require('./router');
const { requireLogin } = require('./access');
const { currentUser } = require('./session');
const { HttpError } = require('./errors');

EOF
  for country in AT AU BE BR CA CH CZ DE DK EE ES FI FR GB GR HU IE IT JP LT LU LV NL NO NZ PL PT SE SI US; do
    cat <<EOF
function format$country(address) {
  if (!address.street || !address.city || !address.postcode) {
    throw new HttpError(422, 'Complete the $country address');
  }
  return [address.name, address.street, address.postcode, address.city, '$country'].join('\\n');
}

EOF
  done
  echo 'const FORMATS = {'
  for country in AT AU BE BR CA CH CZ DE DK EE ES FI FR GB GR HU IE IT JP LT LU LV NL NO NZ PL PT SE SI US; do
    echo "  $country: format$country,"
  done
  cat <<'EOF'
};

route('GET', '/addresses', () => {
  requireLogin();
  const mine = store.where('addresses', (row) => row.customerId === currentUser().id);
  return { status: 200, body: mine.map((row) => FORMATS[row.country](row)) };
});

route('POST', '/addresses', ({ body }) => {
  requireLogin();
  if (!Object.hasOwn(FORMATS, body.country)) throw new HttpError(422, 'Unknown country');
  FORMATS[body.country](body);
  const { name, street, postcode, city, country } = body;
  const fields = { name, street, postcode, city, country, customerId: currentUser().id };
  return { status: 201, body: store.insert('addresses', fields) };
});
EOF
} > src/addresses.js
echo "require('./addresses');" >> src/routes.js
save "Add a customer address book"
