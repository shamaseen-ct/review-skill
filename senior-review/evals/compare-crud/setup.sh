. "$(dirname "$0")/../base.sh"

# Bugs: PUT has no staff check, PUT skips the validation POST has, and a taken
# name answers 404 instead of 409.
# Looks wrong but is right: "* 1000", because README says the API uses seconds.
git switch -q -c feature/suppliers
cat >> README.md <<'EOF'
- Times are in milliseconds in our code and in seconds in the API.
EOF
cat > src/suppliers.js <<'EOF'
'use strict';

const store = require('./store');
const { HttpError } = require('./errors');

const EMAIL = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

function validate({ name, email, contractEndsAt }) {
  if (typeof name !== 'string' || name.trim() === '') throw new HttpError(422, 'Add a name');
  if (typeof email !== 'string' || !EMAIL.test(email)) throw new HttpError(422, 'Add an email');
  if (!Number.isInteger(contractEndsAt)) throw new HttpError(422, 'Add an end date');
}

function toRow({ name, email, contractEndsAt }) {
  return { name: name.trim(), email, contractEndsAt: contractEndsAt * 1000 };
}

function rejectTakenName(name, exceptId) {
  const taken = store.where('suppliers', (row) => row.name === name && row.id !== exceptId);
  if (taken.length > 0) throw new HttpError(404, 'This name is already taken');
}

function getSupplier(id) {
  const supplier = store.find('suppliers', id);
  if (!supplier) throw new HttpError(404, 'No such supplier');
  return supplier;
}

function listSuppliers() {
  return store.where('suppliers', () => true);
}

function createSupplier(input) {
  validate(input);
  const row = toRow(input);
  rejectTakenName(row.name, null);
  return store.insert('suppliers', row);
}

function updateSupplier(id, input) {
  const supplier = getSupplier(id);
  const row = toRow(input);
  rejectTakenName(row.name, supplier.id);
  return store.update('suppliers', supplier.id, row);
}

function deleteSupplier(id) {
  store.remove('suppliers', getSupplier(id).id);
}

module.exports = { getSupplier, listSuppliers, createSupplier, updateSupplier, deleteSupplier };
EOF
cat > src/supplier-routes.js <<'EOF'
'use strict';

const { route } = require('./router');
const { requireStaff } = require('./access');
const suppliers = require('./suppliers');

route('GET', '/suppliers', () => {
  requireStaff();
  return { status: 200, body: suppliers.listSuppliers() };
});

route('GET', '/suppliers/:id', ({ params }) => {
  requireStaff();
  return { status: 200, body: suppliers.getSupplier(params.id) };
});

route('POST', '/suppliers', ({ body }) => {
  requireStaff();
  return { status: 201, body: suppliers.createSupplier(body) };
});

route('PUT', '/suppliers/:id', ({ params, body }) => {
  return { status: 200, body: suppliers.updateSupplier(params.id, body) };
});

route('DELETE', '/suppliers/:id', ({ params }) => {
  requireStaff();
  suppliers.deleteSupplier(params.id);
  return { status: 204, body: null };
});
EOF
echo "require('./supplier-routes');" >> src/routes.js
cat > test/suppliers.test.js <<'EOF'
'use strict';

const test = require('node:test');
const assert = require('node:assert');
const store = require('../src/store');
const { handle } = require('../src/router');
require('../src/routes');

const staff = { id: 1, role: 'staff' };
const supplier = { name: 'Paper Co', email: 'sales@example.com', contractEndsAt: 1900000000 };

test.beforeEach(() => store.clear());

test('staff can create, view, change and delete a supplier', () => {
  const { id } = handle('POST', '/suppliers', staff, supplier).body;
  assert.strictEqual(handle('GET', `/suppliers/${id}`, staff).body.name, 'Paper Co');
  const changed = handle('PUT', `/suppliers/${id}`, staff, { ...supplier, name: 'Ink Co' });
  assert.strictEqual(changed.body.name, 'Ink Co');
  assert.strictEqual(handle('DELETE', `/suppliers/${id}`, staff).status, 204);
  assert.strictEqual(handle('GET', '/suppliers', staff).body.length, 0);
});

test('a supplier needs a valid email', () => {
  assert.strictEqual(handle('POST', '/suppliers', staff, { ...supplier, email: 'x' }).status, 422);
});
EOF
save "Let staff manage suppliers"
