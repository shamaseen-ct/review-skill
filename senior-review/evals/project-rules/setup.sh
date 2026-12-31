. "$(dirname "$0")/../base.sh"

# The project's own review file: one category off, one extra rule, one ignored
# folder. The change breaks the rule, queries in a loop, and has a bug in the
# ignored folder.
mkdir -p .claude src/legacy
cat > .claude/senior-review.md <<'EOF'
## Settings
- Skip the Performance category.

## Extra rules
- Security: every route under /admin must write a line to the audit log.

## Ignore
- src/legacy/
EOF
cat > src/audit.js <<'EOF'
'use strict';

const store = require('./store');
const { currentUser } = require('./session');

function audit(action, details) {
  return store.insert('audit', { action, details, userId: currentUser().id, at: Date.now() });
}

module.exports = { audit };
EOF
cat > src/admin.js <<'EOF'
'use strict';

const store = require('./store');
const { route } = require('./router');
const { requireStaff } = require('./access');
const { audit } = require('./audit');
const { getOrder } = require('./orders');

route('POST', '/admin/orders/:id/reopen', ({ params }) => {
  requireStaff();
  const order = getOrder(params.id);
  audit('reopen order', { orderId: order.id });
  return { status: 200, body: store.update('orders', order.id, { status: 'open' }) };
});
EOF
echo "require('./admin');" >> src/routes.js
cat > src/legacy/tax.js <<'EOF'
'use strict';

function taxFor(total) {
  return Math.round(total * 0.2);
}

module.exports = { taxFor };
EOF
save "Admin: reopen orders"

git switch -q -c feature/block-customers
cat >> src/admin.js <<'EOF'

route('POST', '/admin/customers/:id/block', ({ params }) => {
  requireStaff();
  const customerId = Number(params.id);
  const open = store.where(
    'orders',
    (order) => order.customerId === customerId && order.status === 'open'
  );
  for (const order of open) {
    const customer = store.find('customers', order.customerId);
    store.update('orders', order.id, { status: 'on hold', heldFor: customer ? customer.name : null });
  }
  const blocked = store.where('blocked', (row) => row.customerId === customerId);
  if (blocked.length === 0) store.insert('blocked', { customerId });
  return { status: 200, body: { held: open.length } };
});
EOF
cat > src/legacy/tax.js <<'EOF'
'use strict';

function taxFor(total) {
  return Math.round(total * 20);
}

module.exports = { taxFor };
EOF
cat > test/block-customers.test.js <<'EOF'
'use strict';

const test = require('node:test');
const assert = require('node:assert');
const store = require('../src/store');
const { handle } = require('../src/router');
require('../src/routes');

const staff = { id: 1, role: 'staff' };

test('blocking a customer puts their open orders on hold', () => {
  store.clear();
  store.insert('customers', { name: 'Ada' });
  const { id } = store.insert('orders', { customerId: 1, status: 'open' });
  assert.strictEqual(handle('POST', '/admin/customers/1/block', staff).body.held, 1);
  assert.strictEqual(store.find('orders', id).heldFor, 'Ada');
  assert.strictEqual(handle('POST', '/admin/customers/1/block', staff).body.held, 0);
  assert.strictEqual(store.where('blocked', () => true).length, 1);
  assert.strictEqual(
    handle('POST', '/admin/customers/1/block', { id: 2, role: 'customer' }).status,
    403
  );
});
EOF
save "Let staff block a customer"
