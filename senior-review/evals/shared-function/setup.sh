. "$(dirname "$0")/../base.sh"

# cancelOrder now needs a logged-in user, but the nightly command has none.
git switch -q -c feature/who-cancelled
cat > src/orders.js <<'EOF'
'use strict';

const store = require('./store');
const { HttpError } = require('./errors');
const { currentUser } = require('./session');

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
  return store.update('orders', order.id, {
    status: 'cancelled',
    cancelledBy: currentUser().id,
  });
}

module.exports = { getOrder, listOrders, cancelOrder };
EOF
cat > test/who-cancelled.test.js <<'EOF'
'use strict';

const test = require('node:test');
const assert = require('node:assert');
const store = require('../src/store');
const { handle } = require('../src/router');
require('../src/routes');

test('a cancelled order shows who cancelled it', () => {
  store.clear();
  const { id } = store.insert('orders', { customerId: 2, status: 'open' });
  const { body } = handle('POST', `/orders/${id}/cancel`, { id: 2, role: 'customer' });
  assert.strictEqual(body.cancelledBy, 2);
});
EOF
save "Record who cancelled an order"
