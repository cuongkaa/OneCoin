const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const { start, stop, call, newUser, tx, pool } = require('./helper');

before(start);
after(stop);

const download = async (u, since) =>
  (await call('GET', `/sync/download${since ? `?since=${encodeURIComponent(since)}` : ''}`, { token: u.token })).body;
const wallet = async (u, id) => (await download(u)).wallets.find((w) => w.id === id);

test('4.3: thay đổi cũ gửi muộn không ghi đè thay đổi mới hơn', async () => {
  const u = await newUser();
  const id = `lww-${u.id}`;
  await call('POST', '/transactions', { token: u.token, body: tx(id, { editAgeMs: 3600e3 }) });
  await call('PUT', `/transactions/${id}`, { token: u.token, body: { note: 'mới', editAgeMs: 1000 } });
  const late = await call('PUT', `/transactions/${id}`, { token: u.token, body: { note: 'cũ', editAgeMs: 60e3 } });
  assert.equal(late.status, 200);
  assert.equal(late.body.stale, true);
  assert.equal((await download(u)).transactions[0].note, 'mới');
  // Tạo gửi lại muộn sau khi máy khác đã xoá: không được sống lại
  await call('PUT', `/transactions/${id}`, { token: u.token, body: { isDeleted: true } });
  assert.equal((await call('POST', '/transactions', { token: u.token, body: tx(id, { editAgeMs: 60e3 }) })).body.stale, true);
  assert.equal((await download(u)).transactions.length, 0);
});

test('4.3: hai máy cùng trừ tiền một ví, số dư cộng dồn đúng và gửi lại không trừ hai lần', async () => {
  const u = await newUser();
  await call('POST', '/wallets', { token: u.token, body: { id: 1, name: 'VCB', balance: 1000 } });
  const put = (body) => call('PUT', '/wallets/1', { token: u.token, body });
  await put({ balance: 900, balanceBase: 1000, requestId: `a-${u.id}` });
  // Máy B chi 300 lúc còn thấy số dư 1000, gửi muộn
  const b = { balance: 700, balanceBase: 1000, name: 'tên cũ', editAgeMs: 60e3, requestId: `b-${u.id}` };
  assert.equal((await put(b)).status, 200);
  assert.equal((await put(b)).status, 409);
  const w = await wallet(u, 1);
  assert.equal(w.balance, 600);
  assert.equal(w.name, 'VCB');
  await put({ balance: 50 }); // app bản cũ gửi số dư tuyệt đối
  assert.equal((await wallet(u, 1)).balance, 50);
});

test('4.4: sửa ví/nhóm/ngân sách chỉ chạm đúng một bản ghi', async () => {
  const u = await newUser();
  for (const [path, field] of [['wallets', 'name'], ['groups', 'name'], ['budgets', 'title']]) {
    const auto = await call('POST', `/${path}`, { token: u.token, body: { [field]: 'tự cấp' } });
    assert.equal(auto.status, 201);
    const table = path;
    const { rows } = await pool.query(`SELECT id FROM ${table} WHERE "userId" = $1 AND "clientId" = $2`, [u.id, auto.body.id]);
    // Bản ghi khác có clientId bằng đúng khoá nội bộ của bản ghi trên
    const clash = rows[0].id === auto.body.id ? rows[0].id + 1000000 : rows[0].id;
    await call('POST', `/${path}`, { token: u.token, body: { id: clash, [field]: 'khác' } });
    assert.equal((await call('PUT', `/${path}/${clash}`, { token: u.token, body: { [field]: 'đã sửa' } })).status, 200);
    const all = (await download(u))[path].filter((r) => ['tự cấp', 'khác', 'đã sửa'].includes(r[field]));
    assert.deepEqual(all.map((r) => r[field]).sort(), ['tự cấp', 'đã sửa'].sort());
    assert.equal((await call('PUT', `/${path}/99999`, { token: u.token, body: { [field]: 'x' } })).status, 404);
  }
});

test('4.5: tải phần thay đổi kể từ lần trước, gồm cả bản ghi đã xoá', async () => {
  const u = await newUser();
  await call('POST', '/transactions', { token: u.token, body: tx(`old-${u.id}`) });
  await pool.query(`UPDATE transactions_table SET "updatedAt" = NOW() - INTERVAL '1 hour' WHERE "userId" = $1`, [u.id]);
  const first = await download(u);
  assert.equal(first.transactions.length, 1);
  await call('POST', '/transactions', { token: u.token, body: tx(`new-${u.id}`) });
  await call('PUT', `/transactions/new-${u.id}`, { token: u.token, body: { isDeleted: true } });
  const delta = await download(u, first.syncedAt);
  assert.deepEqual(delta.transactions.map((t) => [t.id, t.isDeleted]), [[`new-${u.id}`, true]]);
  assert.equal((await call('GET', '/sync/download?since=abc', { token: u.token })).status, 400);
});

test('4.6: xoá toàn bộ dữ liệu cần đúng mật khẩu, không đụng người khác', async () => {
  const [u, other] = [await newUser(), await newUser()];
  for (const x of [u, other]) {
    await call('POST', '/wallets', { token: x.token, body: { id: 1, name: 'Bí mật', balance: 5 } });
    await call('POST', '/transactions', { token: x.token, body: tx(`w-${x.id}`, { note: 'riêng tư' }) });
  }
  const { syncedAt } = await download(u);
  const del = (password) => call('DELETE', '/sync/data', { token: u.token, body: { password } });
  assert.equal((await del('sai')).status, 403);
  assert.equal((await del()).status, 400);
  assert.equal((await download(u)).transactions.length, 1);
  assert.equal((await del('secret123')).status, 200);
  const after1 = await download(u);
  assert.equal(after1.transactions.length + after1.wallets.length, 0);
  assert.equal(after1.groups.length, 17);
  const { rows } = await pool.query('SELECT note, amount FROM transactions_table WHERE "userId" = $1', [u.id]);
  assert.deepEqual(rows, [{ note: null, amount: 0 }]);
  assert.equal((await download(u, syncedAt)).transactions[0].isDeleted, true);
  assert.equal((await download(other)).transactions.length, 1);
  // Dùng lại id ví 1 sau khi xoá
  await call('POST', '/wallets', { token: u.token, body: { id: 1, name: 'Ví chính', balance: 0 } });
  assert.equal((await wallet(u, 1)).name, 'Ví chính');
});

test('vay nợ: trả một phần, trả hết, xoá lần trả; không trả hộ khoản của người khác', async () => {
  const [u, other] = [await newUser(), await newUser()];
  const id = `loan-${u.id}`;
  await call('POST', '/loans', { token: u.token, body: { id, personName: 'An', amount: 100, type: 'borrow' } });
  const pay = (user, pid, amount) => call('POST', '/loans/payments', { token: user.token, body: { id: pid, loanId: id, amount } });
  assert.equal((await pay(other, `x-${id}`, 100)).status, 404);
  await pay(u, `1-${id}`, 40);
  const loan = async () => (await download(u)).loans[0];
  assert.deepEqual([(await loan()).paidAmount, (await loan()).status], [40, 'partial']);
  await pay(u, `2-${id}`, 60);
  assert.equal((await loan()).status, 'paid');
  await call('PUT', `/loans/payments/2-${id}`, { token: u.token, body: { isDeleted: true } });
  assert.equal((await loan()).paidAmount, 40);
  await call('PUT', `/loans/${id}`, { token: u.token, body: { isDeleted: true } });
  assert.equal((await download(u)).loanPayments.length, 0);
});
