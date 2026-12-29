const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const { start, stop, call, newUser, tx, pool } = require('./helper');

before(start);
after(stop);

test('5.4: dữ liệu sai trả 400, không phải 500', async () => {
  const u = await newUser();
  const post = (path, body) => call('POST', path, { token: u.token, body }).then((r) => r.status);
  assert.equal(await post('/transactions', tx('x', { amount: 'abc' })), 400);
  assert.equal(await post('/transactions', tx('x', { amount: 1e300 })), 400);
  assert.equal(await post('/transactions', tx('x', { title: 'a'.repeat(300) })), 400);
  assert.equal(await post('/transactions', tx('x', { walletId: 99999999999 })), 400);
  assert.equal(await post('/transactions', tx('x', { note: 'a\u0000b' })), 400);
  assert.equal(await post('/transactions', { amount: 1 }), 400);
  assert.equal(await post('/wallets', { id: 'abc', name: 'x' }), 400);
  assert.equal(await post('/reminders', { title: 'x' }), 400);
  assert.equal(await post('/sync/upload', { wallets: 'x' }), 400);
  assert.equal((await call('POST', '/transactions', { token: u.token, raw: '{hỏng' })).status, 400);
  assert.equal((await call('PUT', '/transactions/khong-co', { token: u.token, body: { note: 'x' } })).status, 404);
  assert.equal(await post('/transactions', tx(`ok-${u.id}`, { amount: '12.5' })), 201);
});

test('5.4: gửi null thì xoá trống được ghi chú, không gửi thì giữ nguyên', async () => {
  const u = await newUser();
  const id = `n-${u.id}`;
  await call('POST', '/transactions', { token: u.token, body: tx(id, { note: 'abc' }) });
  const note = async () => (await call('GET', `/transactions/${id}`, { token: u.token })).body.note;
  await call('PUT', `/transactions/${id}`, { token: u.token, body: { amount: 1 } });
  assert.equal(await note(), 'abc');
  await call('PUT', `/transactions/${id}`, { token: u.token, body: { note: null } });
  assert.equal(await note(), null);
});

test('5.4: CSDL mất kết nối trả 503, không trả 401 khiến app đăng xuất', async () => {
  const u = await newUser();
  const real = pool.query;
  pool.query = async () => { throw Object.assign(new Error('down'), { code: 'ECONNREFUSED' }); };
  try {
    assert.equal((await call('GET', '/wallets', { token: u.token })).status, 503);
  } finally {
    pool.query = real;
  }
  assert.equal((await call('GET', '/wallets', { token: u.token })).status, 200);
});

test('5.5: gửi lại nhắc hẹn và tạo lại giao dịch đã xoá', async () => {
  const u = await newUser();
  const r = { id: `r-${u.id}`, title: 'Điện', amount: 100, isPaid: 0, dueDate: '2026-12-30' };
  assert.equal((await call('POST', '/reminders', { token: u.token, body: r })).status, 201);
  assert.equal((await call('POST', '/reminders', { token: u.token, body: { ...r, isPaid: 1 } })).status, 201);
  assert.equal((await call('GET', '/reminders', { token: u.token })).body[0].isPaid, true);
  const id = `re-${u.id}`;
  await call('POST', '/transactions', { token: u.token, body: tx(id) });
  await call('DELETE', `/transactions/${id}`, { token: u.token });
  await call('POST', '/transactions', { token: u.token, body: tx(id) });
  assert.equal((await call('GET', `/transactions/${id}`, { token: u.token })).status, 200);
});

test('lỗi giữa chừng không để lại dấu "đã xử lý"', async () => {
  const u = await newUser();
  const requestId = `retry-${u.id}`;
  const send = (amount) => call('POST', '/transactions', { token: u.token, body: tx(`i-${u.id}`, { amount, requestId }) });
  assert.equal((await send('hỏng')).status, 400);
  assert.equal((await send(5)).status, 201);
  assert.equal((await send(5)).status, 409);
});
