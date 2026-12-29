const express = require('express');
const { pool } = require('../config/database');
const authMiddleware = require('../middleware/auth');
const { HttpError, write, sendError } = require('../lib/http');
const { upsertMany, upsertRecord, updateRecord } = require('../lib/records');

const router = express.Router();
router.use(authMiddleware);

// GET /transactions
router.get('/', async (req, res) => {
  try {
    const { walletId, groupId, fromDate, toDate, limit } = req.query;
    let query = 'SELECT * FROM transactions_table WHERE "userId" = $1 AND ("isDeleted" = false OR "isDeleted" IS NULL)';
    const params = [req.userId];
    let paramIdx = 2;

    if (walletId) {
      query += ` AND "walletId" = $${paramIdx++}`;
      params.push(walletId);
    }
    if (groupId) {
      query += ` AND "groupId" = $${paramIdx++}`;
      params.push(groupId);
    }
    if (fromDate) {
      query += ` AND date >= $${paramIdx++}`;
      params.push(fromDate);
    }
    if (toDate) {
      query += ` AND date <= $${paramIdx++}`;
      params.push(toDate);
    }

    query += ' ORDER BY date DESC';

    if (limit) {
      const parsedLimit = Math.min(Math.max(parseInt(limit) || 50, 1), 1000);
      query += ` LIMIT $${paramIdx++}`;
      params.push(parsedLimit);
    }

    const result = await pool.query(query, params);
    res.json(result.rows);
  } catch (err) {
    sendError(res, err, 'Get transactions');
  }
});

// GET /transactions/:id
router.get('/:id', async (req, res) => {
  try {
    const result = await pool.query(
      'SELECT * FROM transactions_table WHERE id = $1 AND "userId" = $2 AND ("isDeleted" = false OR "isDeleted" IS NULL)',
      [req.params.id, req.userId]
    );
    if (result.rows.length === 0) {
      return res.status(404).json({ error: 'Không tìm thấy giao dịch' });
    }
    res.json(result.rows[0]);
  } catch (err) {
    sendError(res, err, 'Get transaction');
  }
});

// POST /transactions
router.post('/', (req, res) => write(req, res, 'Create transaction', async (client) => {
  const result = await upsertRecord(client, 'transactions', req.userId, req.body);
  return { status: 201, body: { message: 'Đã lưu giao dịch', ...result } };
}));

// PUT /transactions/:id
router.put('/:id', (req, res) => write(req, res, 'Update transaction', async (client) => {
  const result = await updateRecord(client, 'transactions', req.userId, req.params.id, req.body);
  return { body: { message: 'Đã cập nhật giao dịch', ...result } };
}));

// DELETE /transactions/:id - Soft delete
router.delete('/:id', (req, res) => write(req, res, 'Delete transaction', async (client) => {
  await updateRecord(client, 'transactions', req.userId, req.params.id, { isDeleted: true });
  return { body: { message: 'Đã xoá giao dịch' } };
}));

// POST /transactions/sync - Gửi nhiều giao dịch trong một transaction
router.post('/sync', (req, res) => write(req, res, 'Sync transactions', async (client) => {
  const { transactions } = req.body || {};
  if (!Array.isArray(transactions)) throw new HttpError(400, 'Dữ liệu không hợp lệ');
  const synced = await upsertMany(client, 'transactions', req.userId, transactions);
  return { body: { message: `Đồng bộ ${synced} giao dịch thành công` } };
}));

module.exports = router;
