. "$(dirname "$0")/../base.sh"

# The discount is fully tested, but in a flow test with an unrelated name.
# The migration runs once, so it needs no test.
git switch -q -c feature/order-discount
cat > src/checkout.js <<'EOF'
'use strict';

const store = require('./store');
const { route } = require('./router');
const { requireLogin } = require('./access');
const { currentUser } = require('./session');
const { HttpError } = require('./errors');

const DISCOUNT_FROM = 10000;

// Orders of 100.00 or more get 10% off, rounded to a whole cent.
function discountFor(total) {
  return total >= DISCOUNT_FROM ? Math.round(total / 10) : 0;
}

route('POST', '/orders', ({ body }) => {
  requireLogin();
  if (!Number.isInteger(body.total) || body.total <= 0) throw new HttpError(422, 'Bad total');
  const discount = discountFor(body.total);
  const order = store.insert('orders', {
    customerId: currentUser().id,
    status: 'open',
    total: body.total - discount,
    discount,
    createdAt: Date.now(),
  });
  return { status: 201, body: order };
});

module.exports = { discountFor };
EOF
echo "require('./checkout');" >> src/routes.js
mkdir -p test/flows migrations
cat > test/flows/buying.test.js <<'EOF'
'use strict';

const test = require('node:test');
const assert = require('node:assert');
const store = require('../../src/store');
const { handle } = require('../../src/router');
require('../../src/routes');

const customer = { id: 2, role: 'customer' };
const buy = (total, user = customer) => handle('POST', '/orders', user, { total });

test.beforeEach(() => store.clear());

test('what a customer pays', () => {
  assert.strictEqual(buy(9999).body.total, 9999);
  assert.strictEqual(buy(9999).body.discount, 0);
  assert.strictEqual(buy(10000).body.total, 9000);
  assert.strictEqual(buy(10000).body.discount, 1000);
  assert.strictEqual(buy(10005).body.discount, 1001);
  assert.strictEqual(buy(20000).body.total, 18000);
});

test('what a customer cannot buy', () => {
  assert.strictEqual(buy(0).status, 422);
  assert.strictEqual(buy(-5).status, 422);
  assert.strictEqual(buy('100').status, 422);
  assert.strictEqual(buy(5000, null).status, 401);
});
EOF
cat > migrations/001-set-discount-on-old-orders.js <<'EOF'
'use strict';

// Runs once, on release: orders from before discounts existed get a discount of 0.
const store = require('../src/store');

function up() {
  store
    .where('orders', (order) => order.discount === undefined)
    .forEach((order) => store.update('orders', order.id, { discount: 0 }));
}

module.exports = { up };
EOF
save "Give 10% off orders of 100.00 or more"
