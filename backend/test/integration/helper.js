// Chạy app Express thật trên một PostgreSQL DÙNG RIÊNG CHO KIỂM THỬ.
// Bắt buộc TEST_DATABASE_URL trỏ tới DB có tên chứa "test" để không bao giờ chạm DB thật.
const url = process.env.TEST_DATABASE_URL;
if (!url) throw new Error('Thiếu TEST_DATABASE_URL');
if (!/test/i.test(new URL(url).pathname)) {
  throw new Error('TEST_DATABASE_URL phải trỏ tới database có tên chứa "test"');
}
process.env.DATABASE_URL = url;
process.env.DB_SSL = 'false';
process.env.JWT_SECRET = 'integration-test-secret-0123456789abcdef';
process.env.NODE_ENV = 'test';
process.env.GEMINI_API_KEY = '';
delete process.env.CORS_ORIGINS;

const app = require('../../src/server');
const { pool } = require('../../src/config/database');
const { initDatabase } = require('../../src/scripts/initDb');

let server;
let base;
let ipCounter = Math.floor(Math.random() * 60000);

async function start() {
  await initDatabase();
  await new Promise((resolve) => { server = app.listen(0, '127.0.0.1', resolve); });
  base = `http://127.0.0.1:${server.address().port}`;
}

async function stop() {
  await new Promise((resolve) => server.close(resolve));
  await pool.end();
}

async function call(method, path, { body, raw, token, ip, headers } = {}) {
  ipCounter++;
  const response = await fetch(base + path, {
    method,
    headers: {
      'Content-Type': 'application/json',
      Connection: 'close',
      // Mỗi lời gọi một IP để không vướng rate limit (trừ test về rate limit)
      'X-Forwarded-For': ip || `10.${(ipCounter >> 16) & 255}.${(ipCounter >> 8) & 255}.${ipCounter & 255}`,
      ...(token ? { Authorization: `Bearer ${token}` } : {}),
      ...headers,
    },
    body: raw ?? (body === undefined ? undefined : JSON.stringify(body)),
  });
  return { status: response.status, headers: response.headers, body: await response.json().catch(() => null) };
}

let userCounter = 0;
async function newUser() {
  const username = `u${Date.now().toString(36)}${process.pid.toString(36)}${userCounter++}`;
  const r = await call('POST', '/auth/register', {
    body: { username, email: `${username}@test.local`, password: 'secret123' },
  });
  if (r.status !== 201) throw new Error(`register: ${r.status}`);
  return { username, id: r.body.user.id, token: r.body.token, refreshToken: r.body.refreshToken };
}

const tx = (id, extra = {}) => ({
  id, title: 't', amount: 50000, unit: 'VND', type: 'expense', date: '2026-12-01', walletId: 1, groupId: 1, ...extra,
});

module.exports = { start, stop, call, newUser, tx, pool };
