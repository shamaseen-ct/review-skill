. "$(dirname "$0")/../base.sh"

cat > src/customers.js <<'EOF'
'use strict';

const store = require('./store');
const { route } = require('./router');
const { requireStaff } = require('./access');
const { HttpError } = require('./errors');

const PHONE = /^\+?[0-9 ()-]{6,20}$/;

route('PUT', '/customers/:id', ({ params, body }) => {
  requireStaff();
  const customer = store.find('customers', params.id);
  if (!customer) throw new HttpError(404, 'No such customer');
  for (const phone of [body.mobile, body.landline]) {
    if (phone && !PHONE.test(phone)) throw new HttpError(422, 'Check the phone number');
  }
  const fields = { mobile: body.mobile || null, landline: body.landline || null };
  return { status: 200, body: store.update('customers', customer.id, fields) };
});
EOF
echo "require('./customers');" >> src/routes.js
save "Edit customer phone numbers"

# Bugs: the migration drops the number of customers who only have a landline,
# the phone check is off unless PHONE_CHECK is set, and the order list runs one
# query per order.
# Looks wrong but is right: the migration skips rows, so it can run twice.
git switch -q -c feature/one-phone-number
mkdir -p migrations
cat > src/config.js <<'EOF'
'use strict';

module.exports = {
  phoneCheck: process.env.PHONE_CHECK === 'on',
};
EOF
cat > migrations/001-one-phone-number.js <<'EOF'
'use strict';

// Runs once, on release.
const store = require('../src/store');

function up() {
  for (const customer of store.where('customers', () => true)) {
    if (customer.phone !== undefined) continue;
    store.update('customers', customer.id, {
      phone: customer.mobile,
      mobile: undefined,
      landline: undefined,
    });
  }
}

module.exports = { up };
EOF
cat > src/customers.js <<'EOF'
'use strict';

const store = require('./store');
const config = require('./config');
const { route } = require('./router');
const { requireStaff } = require('./access');
const { HttpError } = require('./errors');

const PHONE = /^\+?[0-9 ()-]{6,20}$/;

route('PUT', '/customers/:id', ({ params, body }) => {
  requireStaff();
  const customer = store.find('customers', params.id);
  if (!customer) throw new HttpError(404, 'No such customer');
  if (config.phoneCheck && body.phone && !PHONE.test(body.phone)) {
    throw new HttpError(422, 'Check the phone number');
  }
  return {
    status: 200,
    body: store.update('customers', customer.id, { phone: body.phone || null }),
  };
});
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
  return store.where('orders', () => true).map((order) => {
    const customer = store.find('customers', order.customerId);
    return { ...order, phone: customer ? customer.phone : null };
  });
}

function cancelOrder(id) {
  const order = getOrder(id);
  if (order.status !== 'open') throw new HttpError(409, 'Only open orders can be cancelled');
  return store.update('orders', order.id, { status: 'cancelled' });
}

module.exports = { getOrder, listOrders, cancelOrder };
EOF
cat > test/phone.test.js <<'EOF'
'use strict';

const test = require('node:test');
const assert = require('node:assert');
const store = require('../src/store');
const { handle } = require('../src/router');
const { up } = require('../migrations/001-one-phone-number');
require('../src/routes');

const staff = { id: 1, role: 'staff' };

test.beforeEach(() => store.clear());

test('the mobile number becomes the phone number', () => {
  const { id } = store.insert('customers', { mobile: '0123456', landline: null });
  up();
  up();
  assert.strictEqual(store.find('customers', id).phone, '0123456');
});

test('staff can change a phone number and see it with an order', () => {
  const { id } = store.insert('customers', { phone: null });
  store.insert('orders', { customerId: id, status: 'open' });
  handle('PUT', `/customers/${id}`, staff, { phone: '0999999' });
  assert.strictEqual(handle('GET', '/orders', staff).body[0].phone, '0999999');
});
EOF
save "Keep one phone number per customer"
