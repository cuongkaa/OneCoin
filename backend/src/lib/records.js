const { HttpError } = require('./http');

const INT_MAX = 2147483647;
const MAX_AMOUNT = 1e15;
const TEN_YEARS_MS = 10 * 365 * 24 * 3600 * 1000;

const str = (max, fallback = null) => ({ type: 'str', max, fallback });
const num = (fallback = null) => ({ type: 'num', fallback });
const int = (fallback = null) => ({ type: 'int', fallback });
const bool = (fallback) => ({ type: 'bool', fallback });

// intKey: client dùng id số riêng của từng người dùng, lưu ở cột "clientId".
const RECORDS = {
  wallets: {
    table: 'wallets', label: 'ví', intKey: true,
    columns: { name: str(255), icon: str(255), currency: str(10, 'VND'), balance: num(0), isReport: bool(true), index: int(0) },
  },
  groups: {
    table: 'groups', label: 'nhóm', intKey: true,
    columns: { name: str(255), type: str(50, 'expense'), icon: str(255), color: str(20), parentId: int(), index: int(1) },
  },
  transactions: {
    table: 'transactions_table', label: 'giao dịch',
    columns: {
      title: str(255), amount: num(0), unit: str(10, 'VND'), type: str(50, 'expense'), date: str(50), note: str(10000),
      addToReport: bool(true), notifyDate: str(50), walletId: int(), groupId: int(), categorySource: str(50),
      excludeFromReport: bool(false),
    },
  },
  budgets: {
    table: 'budgets', label: 'ngân sách', intKey: true,
    columns: {
      title: str(255), budget: num(0), unit: str(10, 'VND'), type: str(50, 'expense'), fromDate: str(50), toDate: str(50),
      note: str(10000), isRepeat: bool(false), walletId: int(), groupId: int(), budgetType: str(50, 'month'),
    },
  },
  loans: {
    table: 'loans', label: 'khoản vay',
    columns: {
      personName: str(255), amount: num(0), paidAmount: num(0), type: str(50, 'borrow'), date: str(50), dueDate: str(50),
      note: str(10000), status: str(50, 'unpaid'), currency: str(10, 'VND'), walletId: int(), phoneNumber: str(50),
      remindBeforeDays: int(), remindTime: str(10),
    },
  },
  loanPayments: {
    table: 'loan_payments', label: 'thanh toán khoản vay',
    columns: { loanId: str(255), amount: num(0), date: str(50), note: str(10000), walletId: int() },
  },
  reminders: {
    table: 'reminders', label: 'nhắc nhở',
    columns: {
      title: str(255), amount: num(0), type: str(50), dueDate: str(50), remindBeforeDays: int(0),
      remindTime: str(10, '08:00'), isPaid: bool(false), note: str(10000),
    },
  },
};

function coerce(name, spec, value) {
  if (value === null) return null;
  const bad = (why) => new HttpError(400, `Trường "${name}" ${why}`);
  switch (spec.type) {
    case 'str': {
      if (typeof value === 'object') throw bad('phải là chuỗi');
      const text = String(value);
      if (text.length > spec.max) throw bad(`dài quá ${spec.max} ký tự`);
      if (text.includes('\u0000')) throw bad('chứa ký tự không hợp lệ');
      return text;
    }
    case 'num':
    case 'int': {
      const isNumeric = typeof value === 'number' || (typeof value === 'string' && value.trim() !== '');
      const n = isNumeric ? Number(value) : NaN;
      if (!Number.isFinite(n) || Math.abs(n) > MAX_AMOUNT) throw bad('phải là số hợp lệ');
      if (spec.type === 'int' && (!Number.isInteger(n) || Math.abs(n) > INT_MAX)) throw bad('phải là số nguyên hợp lệ');
      return n;
    }
    default:
      if (value === true || value === 1 || value === '1' || value === 'true') return true;
      if (value === false || value === 0 || value === '0' || value === 'false') return false;
      throw bad('phải là true/false');
  }
}

/** Chỉ lấy các trường có mặt trong body: vắng mặt = giữ nguyên, null = xoá trống. */
function pickValues(spec, body) {
  const values = {};
  for (const [name, column] of Object.entries(spec.columns)) {
    // App bản cũ gửi khoá nhóm là '"index"' (kèm ngoặc kép)
    const raw = body[name] === undefined ? body[`"${name}"`] : body[name];
    if (raw === undefined) continue;
    const value = coerce(name, column, raw);
    if (value === null && column.fallback !== null) continue; // cột bắt buộc có giá trị
    values[name] = value;
  }
  return values;
}

function parseKey(spec, id) {
  if (id === undefined || id === null || id === '') throw new HttpError(400, `Thiếu mã ${spec.label} (id)`);
  if (spec.intKey) {
    const n = Number(id);
    if (!Number.isInteger(n) || n <= 0 || n > INT_MAX) throw new HttpError(400, `Mã ${spec.label} không hợp lệ`);
    return n;
  }
  return coerce('id', str(255), id);
}

/**
 * Thời điểm người dùng thực sự sửa, theo đồng hồ máy chủ. Client gửi "tuổi" của
 * thay đổi thay vì giờ tuyệt đối nên đồng hồ điện thoại sai cũng không ảnh hưởng.
 */
function editedAtOf(body) {
  const age = Number(body?.editAgeMs);
  if (!Number.isFinite(age) || age <= 0) return Date.now();
  return Date.now() - Math.min(Math.round(age), TEN_YEARS_MS);
}

const keyColumn = (spec) => (spec.intKey ? '"clientId"' : 'id');
const quote = (name) => `"${name}"`;

async function assertLoanOwned(client, loanId, userId) {
  const r = await client.query('SELECT 1 FROM loans WHERE id = $1 AND "userId" = $2', [loanId, userId]);
  if (r.rows.length === 0) throw new HttpError(404, 'Không tìm thấy khoản vay hợp lệ');
}

async function recalculateLoan(client, loanId, userId, editedAt) {
  await client.query(
    `UPDATE loans SET
       "paidAmount" = LEAST(p.total, amount),
       status = CASE WHEN p.total >= amount THEN 'paid' WHEN p.total > 0 THEN 'partial' ELSE 'unpaid' END,
       "updatedAt" = NOW(), "editedAt" = GREATEST("editedAt", $3)
     FROM (SELECT COALESCE(SUM(amount), 0) AS total FROM loan_payments
           WHERE "loanId" = $1 AND "userId" = $2 AND "isDeleted" IS NOT TRUE) p
     WHERE id = $1 AND "userId" = $2`,
    [loanId, userId, editedAt]
  );
}

/** Tạo mới hoặc ghi đè bản ghi cùng id. Trả về { id, stale }. */
async function upsertRecord(client, kind, userId, body, editedAt = editedAtOf(body)) {
  const spec = RECORDS[kind];
  const given = pickValues(spec, body || {});
  const isDeleted = body?.isDeleted === undefined || body.isDeleted === null
    ? false : coerce('isDeleted', bool(false), body.isDeleted);
  if (kind === 'loanPayments') {
    if (!given.loanId) throw new HttpError(400, 'Thiếu mã thanh toán hoặc mã khoản vay');
    await assertLoanOwned(client, given.loanId, userId);
  }

  const row = {};
  for (const [name, column] of Object.entries(spec.columns)) row[name] = given[name] ?? column.fallback;

  let key;
  if (spec.intKey && (body?.id === undefined || body.id === null)) {
    // Client không tự cấp id: dùng luôn số thứ tự của máy chủ
    key = Number((await client.query(`SELECT nextval(pg_get_serial_sequence('${spec.table}', 'id')) AS id`)).rows[0].id);
  } else {
    key = parseKey(spec, body?.id);
  }

  const names = Object.keys(row);
  const columns = [keyColumn(spec), ...names.map(quote), '"userId"', '"isDeleted"', '"editedAt"'];
  const params = [key, ...names.map((n) => row[n]), userId, isDeleted, editedAt];
  const updates = Object.keys(given).map((n) => `${quote(n)} = EXCLUDED.${quote(n)}`);
  const conflict = spec.intKey ? '("userId", "clientId")' : '(id)';
  const saved = await client.query(
    `INSERT INTO ${spec.table} AS t (${columns.join(', ')}, "updatedAt")
     VALUES (${params.map((_, i) => `$${i + 1}`).join(', ')}, NOW())
     ON CONFLICT ${conflict} DO UPDATE SET
       ${[...updates, '"isDeleted" = EXCLUDED."isDeleted"', '"editedAt" = EXCLUDED."editedAt"', '"updatedAt" = NOW()'].join(', ')}
     WHERE t."userId" = EXCLUDED."userId" AND (t."editedAt" IS NULL OR t."editedAt" <= EXCLUDED."editedAt")
     RETURNING t."userId"`,
    params
  );
  if (saved.rows.length === 0) {
    const mine = await client.query(
      `SELECT 1 FROM ${spec.table} WHERE ${keyColumn(spec)} = $1 AND "userId" = $2`, [key, userId]
    );
    if (mine.rows.length === 0) throw new HttpError(403, `Không có quyền truy cập ${spec.label} này`);
    return { id: key, stale: true };
  }
  if (kind === 'loanPayments') await recalculateLoan(client, given.loanId, userId, editedAt);
  return { id: key, stale: false };
}

/** Gửi hàng loạt; bỏ qua bản ghi của người khác. Trả về số bản ghi đã lưu. */
async function upsertMany(client, kind, userId, rows) {
  let saved = 0;
  for (const row of rows) {
    if (!row || typeof row !== 'object') continue;
    try {
      if (!(await upsertRecord(client, kind, userId, row)).stale) saved++;
    } catch (err) {
      if (!(err instanceof HttpError) || err.status === 400) throw err;
    }
  }
  return saved;
}

/** Sửa đúng một bản ghi của người dùng. Trả về { id, stale }. */
async function updateRecord(client, kind, userId, id, body, editedAt = editedAtOf(body)) {
  const spec = RECORDS[kind];
  const key = parseKey(spec, id);
  const values = pickValues(spec, body || {});
  delete values.loanId; // thanh toán không được chuyển sang khoản vay khác
  if (body?.isDeleted !== undefined && body.isDeleted !== null) {
    values.isDeleted = coerce('isDeleted', bool(false), body.isDeleted);
  }
  const where = `${keyColumn(spec)} = $1 AND "userId" = $2`;

  const current = await client.query(`SELECT "editedAt" FROM ${spec.table} WHERE ${where} FOR UPDATE`, [key, userId]);
  if (current.rows.length === 0) throw new HttpError(404, `Không tìm thấy ${spec.label}`);

  // Số dư ví: cộng phần chênh lệch để hai thiết bị cùng chi tiêu không xoá mất nhau.
  if (kind === 'wallets' && values.balance !== undefined && body.balanceBase !== undefined && body.balanceBase !== null) {
    const delta = values.balance - coerce('balanceBase', num(), body.balanceBase);
    delete values.balance;
    if (delta !== 0) {
      await client.query(
        `UPDATE wallets SET balance = COALESCE(balance, 0) + $3, "updatedAt" = NOW() WHERE ${where}`, [key, userId, delta]
      );
    }
  }

  const { editedAt: last } = current.rows[0];
  if (last !== null && Number(last) > editedAt) return { id: key, stale: true };

  const names = Object.keys(values);
  await client.query(
    `UPDATE ${spec.table} SET
       ${[...names.map((n, i) => `${quote(n)} = $${i + 4}`), '"editedAt" = $3', '"updatedAt" = NOW()'].join(', ')}
     WHERE ${where}`,
    [key, userId, editedAt, ...names.map((n) => values[n])]
  );

  if (values.isDeleted === true) await cascadeDelete(client, kind, key, userId, editedAt);
  if (kind === 'loanPayments') {
    const { rows } = await client.query(`SELECT "loanId" FROM loan_payments WHERE ${where}`, [key, userId]);
    await recalculateLoan(client, rows[0].loanId, userId, editedAt);
  }
  return { id: key, stale: false };
}

async function cascadeDelete(client, kind, key, userId, editedAt) {
  const children = {
    wallets: [['transactions_table', '"walletId"'], ['budgets', '"walletId"']],
    loans: [['loan_payments', '"loanId"']],
  }[kind] || [];
  for (const [table, column] of children) {
    await client.query(
      `UPDATE ${table} SET "isDeleted" = true, "updatedAt" = NOW(), "editedAt" = $3
       WHERE ${column} = $1 AND "userId" = $2 AND "isDeleted" IS NOT TRUE`,
      [key, userId, editedAt]
    );
  }
}

module.exports = { RECORDS, upsertMany, upsertRecord, updateRecord };
