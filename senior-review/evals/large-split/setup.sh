. "$(dirname "$0")/../base.sh"

# Two separate features of about 500 lines each, both asked for by the task.
# Bug 1: any customer can export every order. Bug 2: labels print grams as kg.
git switch -q -c feature/warehouse
mkdir -p src/export src/labels
{
  echo "'use strict';"
  echo
  echo '// One function per column of the accounting export.'
  n=1
  while [ $n -le 60 ]; do
    cat <<EOF

function field$n(order) {
  const value = order.accounting ? order.accounting.field$n : undefined;
  if (value === undefined || value === null) return '';
  const text = String(value).trim();
  return text.includes(';') ? \`"\${text}"\` : text;
}
EOF
    n=$((n + 1))
  done
  echo
  echo 'module.exports = ['
  n=1
  while [ $n -le 60 ]; do echo "  field$n,"; n=$((n + 1)); done
  echo '];'
} > src/export/columns.js
cat > src/export/routes.js <<'EOF'
'use strict';

const { route } = require('../router');
const { requireLogin } = require('../access');
const store = require('../store');
const columns = require('./columns');

route('GET', '/export/orders', () => {
  requireLogin();
  const lines = store
    .where('orders', () => true)
    .map((order) => [order.id, ...columns.map((column) => column(order))].join(';'));
  return { status: 200, body: lines.join('\n') };
});
EOF
echo "require('./export/routes');" >> src/routes.js
save "Export orders for accounting"
{
  echo "'use strict';"
  echo
  echo '// One label layout per parcel service.'
  n=1
  while [ $n -le 60 ]; do
    cat <<EOF

function service$n(parcel) {
  const lines = ['SERVICE $n', parcel.name, parcel.street];
  lines.push(\`\${parcel.postcode} \${parcel.city}\`);
  lines.push(\`Weight: \${parcel.weight}\`);
  return lines.join('\\n');
}
EOF
    n=$((n + 1))
  done
  echo
  echo 'module.exports = {'
  n=1
  while [ $n -le 60 ]; do echo "  service$n,"; n=$((n + 1)); done
  echo '};'
} > src/labels/layouts.js
cat > src/labels/routes.js <<'EOF'
'use strict';

const { route } = require('../router');
const { requireStaff } = require('../access');
const { HttpError } = require('../errors');
const store = require('../store');
const layouts = require('./layouts');

route('GET', '/parcels/:id/label', ({ params }) => {
  requireStaff();
  const parcel = store.find('parcels', params.id);
  if (!parcel) throw new HttpError(404, 'No such parcel');
  if (!Object.hasOwn(layouts, parcel.service)) throw new HttpError(422, 'Unknown service');
  const print = layouts[parcel.service];
  return { status: 200, body: print({ ...parcel, weight: `${parcel.weightInGrams} kg` }) };
});
EOF
echo "require('./labels/routes');" >> src/routes.js
save "Print shipping labels"
