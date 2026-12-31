# Adds "notes on orders", which no case's task asks for. Anyone can add a note
# to anyone's order: that's the bug in it. Sourced by setup.sh.

add_order_notes() {
  cat > src/notes.js <<'EOF'
'use strict';

const store = require('./store');
const { route } = require('./router');
const { requireOwnerOrStaff } = require('./access');
const { HttpError } = require('./errors');
const { getOrder } = require('./orders');

const MAX_LENGTH = 500;

function addNote(orderId, text) {
  if (typeof text !== 'string' || text.trim() === '') throw new HttpError(422, 'Write a note');
  if (text.length > MAX_LENGTH) throw new HttpError(422, 'This note is too long');
  return store.insert('notes', { orderId, text: text.trim() });
}

route('GET', '/orders/:id/notes', ({ params }) => {
  const order = getOrder(params.id);
  requireOwnerOrStaff(order);
  return { status: 200, body: store.where('notes', (note) => note.orderId === order.id) };
});

route('POST', '/orders/:id/notes', ({ params, body }) => {
  const order = getOrder(params.id);
  return { status: 201, body: addNote(order.id, body.text) };
});
EOF
  echo "require('./notes');" >> src/routes.js
}
