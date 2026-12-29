const bcrypt = require('bcryptjs');
const express = require('express');
const { pool } = require('../config/database');
const authMiddleware = require('../middleware/auth');
const { HttpError, write, sendError } = require('../lib/http');
const { upsertMany } = require('../lib/records');
const { wipeUserData } = require('../lib/userData');

const router = express.Router();
router.use(authMiddleware);

// Thứ tự quan trọng: khoản vay phải có trước các lần thanh toán của nó
const KINDS = ['wallets', 'groups', 'transactions', 'budgets', 'loans', 'loanPayments', 'reminders'];

// POST /sync/upload - Đưa toàn bộ dữ liệu trên máy lên (một transaction)
router.post('/upload', (req, res) => write(req, res, 'Sync upload', async (client) => {
  const stats = {};
  for (const kind of KINDS) {
    const rows = req.body?.[kind];
    if (rows !== undefined && !Array.isArray(rows)) throw new HttpError(400, `"${kind}" phải là danh sách`);
    stats[kind] = await upsertMany(client, kind, req.userId, rows || []);
  }
  return { body: { message: 'Đồng bộ dữ liệu thành công', stats } };
}));

// DELETE /sync/data - Xoá toàn bộ dữ liệu của chính mình, phải nhập lại mật khẩu
router.delete('/data', (req, res) => write(req, res, 'Wipe data', async (client) => {
  const { password } = req.body || {};
  if (typeof password !== 'string' || !password) throw new HttpError(400, 'Vui lòng nhập mật khẩu');
  const { rows } = await client.query('SELECT password FROM users WHERE id = $1', [req.userId]);
  // 403 chứ không phải 401, vì 401 khiến app tưởng phiên hết hạn
  if (!(await bcrypt.compare(password, rows[0].password))) throw new HttpError(403, 'Mật khẩu không đúng');
  await wipeUserData(client, req.userId);
  return { body: { message: 'Đã xoá toàn bộ dữ liệu trên đám mây' } };
}));

// GET /sync/download - Trả về đúng clientId để giữ nguyên liên kết khóa ngoại trên SQLite
router.get('/download', async (req, res) => {
  try {
    const { since } = req.query;

    let extraFilter = '';
    const params = [req.userId];
    if (since) {
      const sinceMs = Date.parse(since);
      if (Number.isNaN(sinceMs)) throw new HttpError(400, 'Tham số since không hợp lệ');
      // Lùi 60 giây để không sót bản ghi đang commit dở lúc tải lần trước.
      // Đổi múi giờ ngay trong SQL vì cột "updatedAt" không kèm múi giờ.
      extraFilter = ' AND "updatedAt" > to_timestamp($2)::timestamp';
      params.push(sinceMs / 1000 - 60);
    } else {
      // Khi tải toàn bộ lần đầu, chỉ lấy các bản ghi chưa xóa mềm
      extraFilter = ' AND ("isDeleted" = false OR "isDeleted" IS NULL)';
    }

    const syncedAt = new Date().toISOString();
    const [wallets, groups, transactions, budgets, loans, loanPayments, reminders] = await Promise.all([
      pool.query(
        `SELECT COALESCE("clientId", id) AS id, name, icon, currency, balance, "isReport", "index", "isDeleted", "updatedAt" FROM wallets WHERE "userId" = $1${extraFilter} ORDER BY id ASC`,
        params
      ),
      pool.query(
        `SELECT COALESCE("clientId", id) AS id, name, type, icon, color, "parentId", "index", "isDeleted", "updatedAt" FROM groups WHERE "userId" = $1${extraFilter} ORDER BY id ASC`,
        params
      ),
      pool.query(
        `SELECT id, title, amount, unit, type, date, note, "addToReport", "notifyDate", "walletId", "groupId", "categorySource", "excludeFromReport", "isDeleted", "updatedAt" FROM transactions_table WHERE "userId" = $1${extraFilter}`,
        params
      ),
      pool.query(
        `SELECT COALESCE("clientId", id) AS id, title, budget, unit, type, "fromDate", "toDate", note, "isRepeat", "walletId", "groupId", "budgetType", "isDeleted", "updatedAt" FROM budgets WHERE "userId" = $1${extraFilter} ORDER BY id ASC`,
        params
      ),
      pool.query(
        `SELECT id, "personName", amount, "paidAmount", type, date, "dueDate", note, status, currency, "walletId", "phoneNumber", "remindBeforeDays", "remindTime", "isDeleted", "updatedAt" FROM loans WHERE "userId" = $1${extraFilter}`,
        params
      ),
      pool.query(
        `SELECT id, "loanId", amount, date, note, "walletId", "isDeleted", "updatedAt" FROM loan_payments WHERE "userId" = $1${extraFilter}`,
        params
      ),
      pool.query(
        `SELECT id, title, amount, type, "dueDate", "remindBeforeDays", "remindTime", "isPaid", note, "isDeleted", "updatedAt" FROM reminders WHERE "userId" = $1${extraFilter}`,
        params
      ),
    ]);

    res.json({
      wallets: wallets.rows,
      groups: groups.rows,
      transactions: transactions.rows,
      budgets: budgets.rows,
      loans: loans.rows,
      loanPayments: loanPayments.rows,
      reminders: reminders.rows,
      syncedAt,
    });
  } catch (err) {
    sendError(res, err, 'Sync download');
  }
});

module.exports = router;
