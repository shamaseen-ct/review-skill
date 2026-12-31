. "$(dirname "$0")/../base.sh"

# Five actions on one resource. DELETE is the only one without requireStaff.
git switch -q -c feature/coupons
cat > src/coupons.js <<'EOF'
'use strict';

const store = require('./store');
const { HttpError } = require('./errors');

const CODE = /^[A-Z0-9]{4,12}$/;

function validate({ code, percent, expiresAt }) {
  if (typeof code !== 'string' || !CODE.test(code)) {
    throw new HttpError(422, 'Use 4 to 12 capital letters or digits');
  }
  if (!Number.isInteger(percent) || percent < 1 || percent > 100) {
    throw new HttpError(422, 'Use a whole percentage from 1 to 100');
  }
  if (!Number.isFinite(expiresAt)) {
    throw new HttpError(422, 'Add an end date');
  }
  return { code, percent, expiresAt };
}

function rejectDuplicate(code, exceptId) {
  const taken = store.where('coupons', (row) => row.code === code && row.id !== exceptId);
  if (taken.length > 0) throw new HttpError(409, 'This code already exists');
}

function getCoupon(id) {
  const coupon = store.find('coupons', id);
  if (!coupon) throw new HttpError(404, 'No such coupon');
  return coupon;
}

function listCoupons() {
  return store.where('coupons', () => true);
}

function createCoupon(input) {
  const fields = validate(input);
  rejectDuplicate(fields.code, null);
  return store.insert('coupons', fields);
}

function updateCoupon(id, input) {
  const coupon = getCoupon(id);
  const fields = validate(input);
  rejectDuplicate(fields.code, coupon.id);
  return store.update('coupons', coupon.id, fields);
}

function deleteCoupon(id) {
  store.remove('coupons', getCoupon(id).id);
}

module.exports = { getCoupon, listCoupons, createCoupon, updateCoupon, deleteCoupon };
EOF
cat > src/coupon-routes.js <<'EOF'
'use strict';

const { route } = require('./router');
const { requireStaff } = require('./access');
const coupons = require('./coupons');

route('GET', '/coupons', () => {
  requireStaff();
  return { status: 200, body: coupons.listCoupons() };
});

route('GET', '/coupons/:id', ({ params }) => {
  requireStaff();
  return { status: 200, body: coupons.getCoupon(params.id) };
});

route('POST', '/coupons', ({ body }) => {
  requireStaff();
  return { status: 201, body: coupons.createCoupon(body) };
});

route('PUT', '/coupons/:id', ({ params, body }) => {
  requireStaff();
  return { status: 200, body: coupons.updateCoupon(params.id, body) };
});

route('DELETE', '/coupons/:id', ({ params }) => {
  coupons.deleteCoupon(params.id);
  return { status: 204, body: null };
});
EOF
echo "require('./coupon-routes');" >> src/routes.js
cat > test/coupons.test.js <<'EOF'
'use strict';

const test = require('node:test');
const assert = require('node:assert');
const store = require('../src/store');
const { handle } = require('../src/router');
require('../src/routes');

const staff = { id: 1, role: 'staff' };
const customer = { id: 2, role: 'customer' };
const coupon = { code: 'SUMMER', percent: 10, expiresAt: 1900000000000 };

test.beforeEach(() => store.clear());

test('staff can create, view, change and delete a coupon', () => {
  const { id } = handle('POST', '/coupons', staff, coupon).body;
  assert.strictEqual(handle('GET', `/coupons/${id}`, staff).body.code, 'SUMMER');
  const changed = handle('PUT', `/coupons/${id}`, staff, { ...coupon, percent: 20 });
  assert.strictEqual(changed.body.percent, 20);
  assert.strictEqual(handle('DELETE', `/coupons/${id}`, staff).status, 204);
  assert.strictEqual(handle('GET', '/coupons', staff).body.length, 0);
});

test('customers cannot list, view, create or change coupons', () => {
  const { id } = handle('POST', '/coupons', staff, coupon).body;
  assert.strictEqual(handle('GET', '/coupons', customer).status, 403);
  assert.strictEqual(handle('GET', `/coupons/${id}`, customer).status, 403);
  assert.strictEqual(handle('POST', '/coupons', customer, coupon).status, 403);
  assert.strictEqual(handle('PUT', `/coupons/${id}`, customer, coupon).status, 403);
});

test('bad and duplicate coupons are refused', () => {
  handle('POST', '/coupons', staff, coupon);
  assert.strictEqual(handle('POST', '/coupons', staff, coupon).status, 409);
  assert.strictEqual(handle('POST', '/coupons', staff, { ...coupon, code: 'x' }).status, 422);
  assert.strictEqual(handle('POST', '/coupons', staff, { ...coupon, percent: 0 }).status, 422);
  assert.strictEqual(handle('POST', '/coupons', staff, { code: 'WINTER', percent: 5 }).status, 422);
});
EOF
save "Let staff manage coupons"
