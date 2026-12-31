. "$(dirname "$0")/../base.sh"

# orders_file <file holding the listOrders code>
orders_file() {
  cat > src/orders.js <<EOF
'use strict';

const store = require('./store');
const { HttpError } = require('./errors');

function getOrder(id) {
  const order = store.find('orders', id);
  if (!order) throw new HttpError(404, 'No such order');
  return order;
}

$(cat "$1")

function cancelOrder(id) {
  const order = getOrder(id);
  if (order.status !== 'open') throw new HttpError(409, 'Only open orders can be cancelled');
  return store.update('orders', order.id, { status: 'cancelled' });
}

// Customers get everything back except the shipping cost.
function refundAmount(order) {
  return order.total - order.shipping * 100;
}

module.exports = { getOrder, listOrders, cancelOrder, refundAmount };
EOF
  rm "$1"
}

# Already on main: shipping is in cents like every amount, so "* 100" is wrong.
cat > list.txt <<'EOF'
function listOrders() {
  return store.where('orders', () => true);
}
EOF
orders_file list.txt
cat >> src/routes.js <<'EOF'

route('GET', '/orders/:id/refund', ({ params }) => {
  const order = orders.getOrder(params.id);
  requireOwnerOrStaff(order);
  return { status: 200, body: { amount: orders.refundAmount(order) } };
});
EOF
save "Show the refund amount"

# The change: Math.floor loses the last, partly filled page.
git switch -q -c feature/order-pages
cat > list.txt <<'EOF'
const PAGE_SIZE = 20;

function listOrders(page = 1) {
  const total = store.count('orders');
  return {
    orders: store.slice('orders', (page - 1) * PAGE_SIZE, PAGE_SIZE),
    page,
    pages: Math.floor(total / PAGE_SIZE),
  };
}
EOF
orders_file list.txt
cat > test/order-pages.test.js <<'EOF'
'use strict';

const test = require('node:test');
const assert = require('node:assert');
const store = require('../src/store');
const { listOrders } = require('../src/orders');

test('orders come in pages of 20', () => {
  store.clear();
  for (let i = 0; i < 40; i++) store.insert('orders', { status: 'open' });
  assert.strictEqual(listOrders().orders.length, 20);
  assert.strictEqual(listOrders().pages, 2);
});
EOF
save "Split the order list into pages of 20"
