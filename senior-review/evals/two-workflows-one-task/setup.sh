. "$(dirname "$0")/../base.sh"
. "$(dirname "$0")/../order-csv.sh"

# Two features, and the task asks for both of them.
git switch -q -c feature/share-orders
add_order_csv
save "Download an order as CSV"
cat > src/share.js <<'EOF'
'use strict';

const store = require('./store');
const { route } = require('./router');
const { requireOwnerOrStaff } = require('./access');
const { HttpError } = require('./errors');
const { getOrder } = require('./orders');

const EMAIL = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
const MAX_PER_ORDER = 5;

// The mail worker picks up rows from "outbox" and sends them.
function shareOrder(order, email) {
  if (typeof email !== 'string' || !EMAIL.test(email)) {
    throw new HttpError(422, 'Enter one email address');
  }
  const sent = store.where('outbox', (mail) => mail.orderId === order.id);
  if (sent.length >= MAX_PER_ORDER) throw new HttpError(429, 'Shared too many times');
  return store.insert('outbox', {
    orderId: order.id,
    to: email,
    subject: `Order ${order.id}`,
    text: `Status: ${order.status}. Total: ${(order.total / 100).toFixed(2)}.`,
  });
}

route('POST', '/orders/:id/share', ({ params, body }) => {
  const order = getOrder(params.id);
  requireOwnerOrStaff(order);
  shareOrder(order, body.email);
  return { status: 202, body: null };
});
EOF
echo "require('./share');" >> src/routes.js
cat > test/share.test.js <<'EOF'
'use strict';

const test = require('node:test');
const assert = require('node:assert');
const store = require('../src/store');
const { handle } = require('../src/router');
require('../src/routes');

const owner = { id: 2, role: 'customer' };
const share = (user, email) => handle('POST', '/orders/1/share', user, { email });

test.beforeEach(() => {
  store.clear();
  store.insert('orders', { customerId: 2, status: 'open', total: 5000 });
});

test('an owner can email an order, up to five times', () => {
  for (let i = 0; i < 5; i++) assert.strictEqual(share(owner, 'a@example.com').status, 202);
  assert.strictEqual(share(owner, 'a@example.com').status, 429);
  assert.match(store.find('outbox', 1).text, /50\.00/);
});

test('strangers and bad addresses are refused', () => {
  assert.strictEqual(share({ id: 3, role: 'customer' }, 'a@example.com').status, 403);
  assert.strictEqual(share(owner, 'a@example.com, b@example.com').status, 422);
});
EOF
save "Email an order to a colleague"
