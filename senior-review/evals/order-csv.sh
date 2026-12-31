# Adds "download an order as CSV" to the current branch. Sourced by setup.sh.

add_order_csv() {
  cat > src/csv.js <<'EOF'
'use strict';

const HEADER = 'id,status,total';

function cell(value) {
  return `"${String(value).replace(/"/g, '""')}"`;
}

function orderToCsv(order) {
  return `${HEADER}\n${[order.id, order.status, order.total].map(cell).join(',')}\n`;
}

module.exports = { orderToCsv };
EOF
  cat >> src/routes.js <<'EOF'

const { orderToCsv } = require('./csv');

route('GET', '/orders/:id/csv', ({ params }) => {
  const order = orders.getOrder(params.id);
  requireOwnerOrStaff(order);
  return { status: 200, body: orderToCsv(order) };
});
EOF
  cat > test/csv.test.js <<'EOF'
'use strict';

const test = require('node:test');
const assert = require('node:assert');
const store = require('../src/store');
const { handle } = require('../src/router');
require('../src/routes');

test.beforeEach(() => store.clear());

test('an owner can download an order as CSV, a stranger cannot', () => {
  const { id } = store.insert('orders', { customerId: 2, status: 'open', total: 5000 });
  const owner = handle('GET', `/orders/${id}/csv`, { id: 2, role: 'customer' });
  assert.strictEqual(owner.body, `id,status,total\n"${id}","open","5000"\n`);
  assert.strictEqual(handle('GET', `/orders/${id}/csv`, { id: 3, role: 'customer' }).status, 403);
});
EOF
}
