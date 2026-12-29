const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const { spawnSync } = require('node:child_process');
const path = require('node:path');
const { start, stop, call, newUser, pool } = require('./helper');
const { initDatabase } = require('../../src/scripts/initDb');
const { sslConfig } = require('../../src/config/database');

before(start);
after(stop);

test('5.2: refresh token chỉ lưu dạng băm; token cũ vẫn dùng được sau nâng cấp', async () => {
  const u = await newUser();
  const stored = async () => (await pool.query('SELECT token FROM refresh_tokens WHERE "userId" = $1', [u.id])).rows;
  assert.match((await stored())[0].token, /^[0-9a-f]{64}$/);
  await pool.query('UPDATE refresh_tokens SET token = $2 WHERE "userId" = $1', [u.id, u.refreshToken]); // như bản cũ
  await initDatabase();
  const r = await call('POST', '/auth/refresh', { body: { refreshToken: u.refreshToken } });
  assert.equal(r.status, 200);
  assert.equal((await call('POST', '/auth/refresh', { body: { refreshToken: (await stored())[0].token } })).status, 401);
  await call('POST', '/auth/logout', { token: r.body.token, body: { refreshToken: r.body.refreshToken } });
  assert.equal((await stored()).length, 0);
});

test('5.2: production không mở CORS cho nguồn lạ', () => {
  const probe = (env) => spawnSync(process.execPath, ['-e', `
    const app = require('./src/server');
    const s = app.listen(0, async () => {
      const r = await fetch('http://127.0.0.1:' + s.address().port + '/nope', { headers: { Origin: 'https://evil.test' } });
      console.log('ORIGIN=' + r.headers.get('access-control-allow-origin'));
      process.exit(0);
    });`], { cwd: path.join(__dirname, '../..'), encoding: 'utf8', env: { ...process.env, NODE_ENV: 'production', ...env } }).stdout;
  assert.match(probe({ CORS_ORIGINS: '' }), /ORIGIN=null/);
  assert.match(probe({ CORS_ORIGINS: 'https://app.test' }), /ORIGIN=null/);
  assert.match(probe({ CORS_ORIGINS: 'https://evil.test' }), /ORIGIN=https:\/\/evil\.test/);
});

test('5.2: chế độ TLS tới CSDL', () => {
  assert.equal(sslConfig({}), false);
  assert.equal(sslConfig({ DB_SSL: 'verify' }).rejectUnauthorized, true);
  assert.deepEqual(sslConfig({ DB_CA_CERT: 'a\\nb' }), { rejectUnauthorized: true, ca: 'a\nb' });
});
