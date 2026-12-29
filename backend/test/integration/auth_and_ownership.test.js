const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const { start, stop, call, newUser, tx } = require('./helper');

before(start);
after(stop);

test('từ chối đăng ký trùng, sai định dạng và mật khẩu sai', async () => {
  const u = await newUser();
  const reg = (body) => call('POST', '/auth/register', { body });
  assert.equal((await reg({ username: u.username, email: 'x@test.local', password: 'secret123' })).status, 409);
  assert.equal((await reg({ username: 'ab', email: 'bad', password: '1' })).status, 400);
  assert.equal((await call('POST', '/auth/login', { body: { username: u.username, password: 'sai' } })).status, 401);
  assert.equal((await call('GET', '/wallets')).status, 401);
  assert.equal((await call('GET', '/wallets', { token: 'a.b.c' })).status, 401);
});

test('refresh token chỉ dùng được một lần, kể cả khi gọi song song', async () => {
  const u = await newUser();
  const results = await Promise.all(Array.from({ length: 8 }, () =>
    call('POST', '/auth/refresh', { body: { refreshToken: u.refreshToken } })));
  assert.equal(results.filter((r) => r.status === 200).length, 1);
});

test('người dùng không đọc/ghi được giao dịch của người khác', async () => {
  const [a, b] = [await newUser(), await newUser()];
  const id = `own-${a.id}`;
  assert.equal((await call('POST', '/transactions', { token: a.token, body: tx(id, { amount: 70000 }) })).status, 201);
  assert.equal((await call('GET', `/transactions/${id}`, { token: b.token })).status, 404);
  assert.equal((await call('POST', '/transactions', { token: b.token, body: tx(id, { amount: 1 }) })).status, 403);
  await call('PUT', `/transactions/${id}`, { token: b.token, body: { amount: 1 } });
  await call('POST', '/sync/upload', { token: b.token, body: { transactions: [tx(id, { amount: 1 })] } });
  assert.equal((await call('GET', `/transactions/${id}`, { token: a.token })).body.amount, 70000);
});

test('admin: chặn người thường, khoá tài khoản có hiệu lực ngay', async () => {
  const { pool } = require('./helper');
  const [admin, user] = [await newUser(), await newUser()];
  assert.equal((await call('GET', '/admin/dashboard', { token: user.token })).status, 403);
  await pool.query(`UPDATE users SET role = 'admin' WHERE id = $1`, [admin.id]);
  assert.equal((await call('GET', '/admin/dashboard', { token: admin.token })).status, 200);
  await call('PUT', `/admin/users/${user.id}/lock`, { token: admin.token, body: { isLocked: true } });
  assert.equal((await call('GET', '/wallets', { token: user.token })).status, 403);
});

test('giới hạn dò mật khẩu', async () => {
  const codes = [];
  for (let i = 0; i < 12; i++) {
    codes.push((await call('POST', '/auth/login', { ip: '10.250.0.1', body: { username: 'zz', password: 'zzzzzz' } })).status);
  }
  assert.ok(codes.includes(429));
});
