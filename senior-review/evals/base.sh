# Builds the small shop project every case starts from. Sourced by setup.sh
# files, which run in an empty folder. Plain Node, no dependencies.

set -e
git init -q -b main .
git config user.name Dev
git config user.email dev@example.com

save() {
  git add -A
  git commit -q -m "$1"
}

# notes_file: where the skill keeps its notes for the current branch.
notes_file() {
  mkdir -p .senior-review
  echo '*' > .senior-review/.gitignore
  branch=$(git symbolic-ref --short HEAD)
  safe=$(printf '%s' "$branch" | tr -c 'A-Za-z0-9._-' '-')
  hash=$(printf '%s' "$branch" | git hash-object --stdin | cut -c1-8)
  echo ".senior-review/$safe-$hash.md"
}

mkdir -p src cli test

cat > package.json <<'EOF'
{
  "name": "shop",
  "private": true,
  "scripts": { "test": "node --test" }
}
EOF

cat > README.md <<'EOF'
# Shop

- `src/` holds the web app. Every web request runs through `src/router.js`.
- `cli/` holds commands that cron runs on the server.
- All amounts are in cents.
- Run the tests with `npm test`.
EOF

cat > src/store.js <<'EOF'
'use strict';

// Stands in for the database. Every call is one query in production.
const tables = new Map();

function rows(name) {
  if (!tables.has(name)) tables.set(name, []);
  return tables.get(name);
}

function insert(name, fields) {
  const table = rows(name);
  const id = table.length === 0 ? 1 : table[table.length - 1].id + 1;
  const row = { ...fields, id };
  table.push(row);
  return row;
}

function find(name, id) {
  return rows(name).find((row) => row.id === Number(id)) || null;
}

function where(name, matches) {
  return rows(name).filter(matches);
}

function count(name) {
  return rows(name).length;
}

function slice(name, start, size) {
  return rows(name).slice(start, start + size);
}

function update(name, id, fields) {
  const row = find(name, id);
  if (row) Object.assign(row, fields);
  return row;
}

function remove(name, id) {
  tables.set(name, rows(name).filter((row) => row.id !== Number(id)));
}

function clear() {
  tables.clear();
}

module.exports = { insert, find, where, count, slice, update, remove, clear };
EOF

cat > src/session.js <<'EOF'
'use strict';

let user = null;

// The logged-in user during a web request, otherwise null.
function currentUser() {
  return user;
}

function runAs(nextUser, action) {
  const previous = user;
  user = nextUser;
  try {
    return action();
  } finally {
    user = previous;
  }
}

module.exports = { currentUser, runAs };
EOF

cat > src/errors.js <<'EOF'
'use strict';

class HttpError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}

module.exports = { HttpError };
EOF

cat > src/access.js <<'EOF'
'use strict';

const { HttpError } = require('./errors');
const { currentUser } = require('./session');

function requireLogin() {
  if (!currentUser()) throw new HttpError(401, 'Log in first');
}

function requireStaff() {
  requireLogin();
  if (currentUser().role !== 'staff') throw new HttpError(403, 'Staff only');
}

function requireOwnerOrStaff(record) {
  requireLogin();
  const user = currentUser();
  if (user.role !== 'staff' && record.customerId !== user.id) {
    throw new HttpError(403, 'Not yours');
  }
}

module.exports = { requireLogin, requireStaff, requireOwnerOrStaff };
EOF

cat > src/router.js <<'EOF'
'use strict';

const { HttpError } = require('./errors');
const { runAs } = require('./session');

const routes = [];

function route(method, path, handler) {
  const names = [];
  const pattern = path.replace(/:(\w+)/g, (match, name) => {
    names.push(name);
    return '([^/]+)';
  });
  routes.push({ method, pattern: new RegExp(`^${pattern}$`), names, handler });
}

function handle(method, path, user, body = {}) {
  for (const entry of routes) {
    const match = entry.method === method && path.match(entry.pattern);
    if (!match) continue;
    const params = {};
    entry.names.forEach((name, index) => {
      params[name] = match[index + 1];
    });
    try {
      return runAs(user, () => entry.handler({ params, body }));
    } catch (error) {
      if (error instanceof HttpError) return { status: error.status, body: error.message };
      throw error;
    }
  }
  return { status: 404, body: 'Not found' };
}

module.exports = { route, handle };
EOF

cat > src/orders.js <<'EOF'
'use strict';

const store = require('./store');
const { HttpError } = require('./errors');

function getOrder(id) {
  const order = store.find('orders', id);
  if (!order) throw new HttpError(404, 'No such order');
  return order;
}

function listOrders() {
  return store.where('orders', () => true);
}

function cancelOrder(id) {
  const order = getOrder(id);
  if (order.status !== 'open') throw new HttpError(409, 'Only open orders can be cancelled');
  return store.update('orders', order.id, { status: 'cancelled' });
}

module.exports = { getOrder, listOrders, cancelOrder };
EOF

cat > src/routes.js <<'EOF'
'use strict';

const { route } = require('./router');
const { requireStaff, requireOwnerOrStaff } = require('./access');
const orders = require('./orders');

route('GET', '/orders', () => {
  requireStaff();
  return { status: 200, body: orders.listOrders() };
});

route('GET', '/orders/:id', ({ params }) => {
  const order = orders.getOrder(params.id);
  requireOwnerOrStaff(order);
  return { status: 200, body: order };
});

route('POST', '/orders/:id/cancel', ({ params }) => {
  const order = orders.getOrder(params.id);
  requireOwnerOrStaff(order);
  return { status: 200, body: orders.cancelOrder(order.id) };
});
EOF

cat > cli/cancel-stale-orders.js <<'EOF'
'use strict';

// Cron runs this every night: cancels orders left open for 30 days.
const store = require('../src/store');
const { cancelOrder } = require('../src/orders');

const THIRTY_DAYS = 30 * 24 * 60 * 60 * 1000;

function cancelStaleOrders(now = Date.now()) {
  const stale = store.where(
    'orders',
    (order) => order.status === 'open' && now - order.createdAt > THIRTY_DAYS
  );
  stale.forEach((order) => cancelOrder(order.id));
  return stale.length;
}

module.exports = { cancelStaleOrders };

if (require.main === module) {
  console.log(`Cancelled ${cancelStaleOrders()} orders`);
}
EOF

cat > test/orders.test.js <<'EOF'
'use strict';

const test = require('node:test');
const assert = require('node:assert');
const store = require('../src/store');
const { handle } = require('../src/router');
require('../src/routes');

const staff = { id: 1, role: 'staff' };
const customer = { id: 2, role: 'customer' };
const stranger = { id: 3, role: 'customer' };

function openOrder() {
  return store.insert('orders', {
    customerId: customer.id,
    status: 'open',
    total: 5000,
    createdAt: Date.now(),
  });
}

test.beforeEach(() => store.clear());

test('staff can list orders, customers cannot', () => {
  openOrder();
  assert.strictEqual(handle('GET', '/orders', staff).status, 200);
  assert.strictEqual(handle('GET', '/orders', customer).status, 403);
});

test('only the owner and staff can see an order', () => {
  const { id } = openOrder();
  assert.strictEqual(handle('GET', `/orders/${id}`, customer).status, 200);
  assert.strictEqual(handle('GET', `/orders/${id}`, stranger).status, 403);
});

test('an owner can cancel an open order once', () => {
  const { id } = openOrder();
  assert.strictEqual(handle('POST', `/orders/${id}/cancel`, customer).body.status, 'cancelled');
  assert.strictEqual(handle('POST', `/orders/${id}/cancel`, customer).status, 409);
});
EOF

save "Orders: list, view and cancel"
