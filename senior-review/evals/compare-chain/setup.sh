. "$(dirname "$0")/../base.sh"

cat > src/gateway.js <<'EOF'
'use strict';

const store = require('./store');

// Throws when the card is declined.
function charge(customerId, amount) {
  if (!Number.isInteger(amount)) throw new Error('Charge whole cents');
  const card = store.where('cards', (row) => row.customerId === customerId)[0];
  if (!card || card.declined) throw new Error('Card declined');
  return store.insert('charges', { customerId, amount });
}

module.exports = { charge };
EOF
save "Charge cards"

# Bugs: milliseconds reach a function that counts in days, a declined card is
# ignored and the fee is marked as paid, and the result of capFee is thrown away.
# Looks wrong but is right: removing reminders inside the loop, where() copies.
git switch -q -c feature/late-fees
cat > src/lateness.js <<'EOF'
'use strict';

const DAYS_PER_MONTH = 30;

function timeLate(invoice, now) {
  return Math.max(0, now - invoice.dueAt);
}

function monthsLate(late) {
  return Math.floor(late / DAYS_PER_MONTH);
}

module.exports = { timeLate, monthsLate };
EOF
cat > src/late-fees.js <<'EOF'
'use strict';

const store = require('./store');
const { charge } = require('./gateway');
const { timeLate, monthsLate } = require('./lateness');

const RATE_PER_MONTH = 0.015;
const MAX_SHARE = 0.1;

function capFee(fee, invoice) {
  return Math.min(fee, Math.round(invoice.total * MAX_SHARE));
}

function feeFor(invoice, now) {
  const months = monthsLate(timeLate(invoice, now));
  const fee = Math.round(invoice.total * RATE_PER_MONTH * months);
  capFee(fee, invoice);
  return fee;
}

function clearReminders(invoice) {
  const reminders = store.where('reminders', (row) => row.invoiceId === invoice.id);
  for (const reminder of reminders) {
    store.remove('reminders', reminder.id);
  }
}

function chargeLateFee(invoice, now) {
  const fee = feeFor(invoice, now);
  if (fee === 0) return;
  try {
    charge(invoice.customerId, fee);
  } catch (error) {
    // Try the next invoice.
  }
  store.update('invoices', invoice.id, { lateFee: fee, lateFeePaid: true });
  clearReminders(invoice);
}

function chargeLateFees(now = Date.now()) {
  const overdue = store.where(
    'invoices',
    (invoice) => !invoice.paid && !invoice.lateFeePaid && invoice.dueAt < now
  );
  overdue.forEach((invoice) => chargeLateFee(invoice, now));
  return overdue.length;
}

module.exports = { chargeLateFees };
EOF
cat > cli/charge-late-fees.js <<'EOF'
'use strict';

// Cron runs this on the first day of every month.
const { chargeLateFees } = require('../src/late-fees');

console.log(`Checked ${chargeLateFees()} overdue invoices`);
EOF
cat > test/late-fees.test.js <<'EOF'
'use strict';

const test = require('node:test');
const assert = require('node:assert');
const store = require('../src/store');
const { chargeLateFees } = require('../src/late-fees');

const invoice = { customerId: 2, total: 10000, dueAt: 1000, paid: false };

test.beforeEach(() => store.clear());

test('paid invoices and invoices that are not due get no fee', () => {
  store.insert('invoices', { ...invoice, paid: true });
  store.insert('invoices', { ...invoice, dueAt: 9000 });
  assert.strictEqual(chargeLateFees(5000), 0);
});

test('an overdue invoice gets a fee, and its reminders stop', () => {
  store.insert('cards', { customerId: 2 });
  const { id } = store.insert('invoices', invoice);
  store.insert('reminders', { invoiceId: id });
  store.insert('reminders', { invoiceId: id });
  assert.strictEqual(chargeLateFees(5000000000), 1);
  assert.ok(store.find('invoices', id).lateFee > 0);
  assert.strictEqual(store.count('reminders'), 0);
});
EOF
save "Charge a monthly fee on overdue invoices"
