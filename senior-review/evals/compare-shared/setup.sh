. "$(dirname "$0")/../base.sh"

# summarize() already has three callers: a page, a cron command and a job.
mkdir -p src/jobs
cat > src/summary.js <<'EOF'
'use strict';

function summarize(orders) {
  const total = orders.reduce((sum, order) => sum + order.total, 0);
  return { count: orders.length, total };
}

module.exports = { summarize };
EOF
cat > src/summary-routes.js <<'EOF'
'use strict';

const store = require('./store');
const { route } = require('./router');
const { requireStaff } = require('./access');
const { summarize } = require('./summary');

route('GET', '/customers/:id/summary', ({ params }) => {
  requireStaff();
  const customerId = Number(params.id);
  const orders = store.where('orders', (order) => order.customerId === customerId);
  return { status: 200, body: summarize(orders) };
});
EOF
echo "require('./summary-routes');" >> src/routes.js
cat > cli/daily-report.js <<'EOF'
'use strict';

// Cron runs this every morning and mails what it prints.
const store = require('../src/store');
const { summarize } = require('../src/summary');

function dailyReport() {
  return summarize(store.where('orders', () => true));
}

module.exports = { dailyReport };

if (require.main === module) {
  console.log(JSON.stringify(dailyReport(), null, 2));
}
EOF
cat > src/jobs/queue.js <<'EOF'
'use strict';

const { runAs } = require('../session');

const waiting = [];

// Jobs are stored as JSON and run later, as the user who queued them.
function push(name, payload, user) {
  waiting.push(JSON.stringify({ name, payload, user }));
}

function work(handlers) {
  const results = [];
  while (waiting.length > 0) {
    const { name, payload, user } = JSON.parse(waiting.shift());
    results.push(runAs(user, () => handlers[name](payload)));
  }
  return results;
}

module.exports = { push, work };
EOF
cat > src/jobs/mail-summary.js <<'EOF'
'use strict';

const store = require('../store');
const { currentUser } = require('../session');
const { push } = require('./queue');
const { summarize } = require('../summary');

// Only what the mail needs goes in the queue, to keep it small.
function queueMail(orders) {
  const slim = orders.map(({ id, total }) => ({ id, total }));
  push('mail-summary', { orders: slim }, currentUser());
}

function mailSummary({ orders }) {
  return store.insert('outbox', { to: currentUser().email, summary: summarize(orders) });
}

module.exports = { queueMail, mailSummary };
EOF
save "Summaries of orders"

# Bugs: the command has no logged-in user, the job's orders have no status, and
# an empty list gives an average of NaN.
# Looks wrong but is right: /my/summary only needs a login, it filters by user.
git switch -q -c feature/better-summaries
cat > src/summary.js <<'EOF'
'use strict';

const { currentUser } = require('./session');

function summarize(orders) {
  const total = orders.reduce((sum, order) => sum + order.total, 0);
  return {
    preparedFor: currentUser().name,
    count: orders.length,
    open: orders.filter((order) => order.status === 'open').length,
    total,
    average: Math.round(total / orders.length),
  };
}

module.exports = { summarize };
EOF
cat >> src/summary-routes.js <<'EOF'

route('GET', '/my/summary', () => {
  requireLogin();
  const orders = store.where('orders', (order) => order.customerId === currentUser().id);
  return { status: 200, body: summarize(orders) };
});
EOF
sed -e "s/{ requireStaff }/{ requireLogin, requireStaff }/" \
  -e "s/^const { summarize }/const { currentUser } = require('.\/session');\n&/" \
  src/summary-routes.js > routes.tmp
mv routes.tmp src/summary-routes.js
cat > test/summary.test.js <<'EOF'
'use strict';

const test = require('node:test');
const assert = require('node:assert');
const store = require('../src/store');
const { handle } = require('../src/router');
require('../src/routes');

test('a customer sees a summary of their own orders', () => {
  store.clear();
  store.insert('orders', { customerId: 2, status: 'open', total: 1000 });
  store.insert('orders', { customerId: 2, status: 'cancelled', total: 2000 });
  store.insert('orders', { customerId: 3, status: 'open', total: 9000 });
  const { body } = handle('GET', '/my/summary', { id: 2, role: 'customer', name: 'Ada' });
  assert.deepStrictEqual(body, {
    preparedFor: 'Ada',
    count: 2,
    open: 1,
    total: 3000,
    average: 1500,
  });
});
EOF
save "Show more in order summaries, and give customers their own"
