const express = require('express');
const { pool } = require('../config/database');
const authMiddleware = require('../middleware/auth');
const { write, sendError } = require('../lib/http');
const { upsertRecord, updateRecord } = require('../lib/records');

const router = express.Router();
router.use(authMiddleware);

const BUDGET_COLS = `COALESCE("clientId", id) AS id, title, budget, unit, type, "fromDate", "toDate", note, "isRepeat", "walletId", "groupId", "budgetType", "userId", "isDeleted", "updatedAt"`;

// GET /budgets
router.get('/', async (req, res) => {
  try {
    const { walletId } = req.query;
    let query = `SELECT ${BUDGET_COLS} FROM budgets WHERE "userId" = $1 AND ("isDeleted" = false OR "isDeleted" IS NULL)`;
    const params = [req.userId];
    let paramIdx = 2;

    if (walletId) {
      query += ` AND "walletId" = $${paramIdx++}`;
      params.push(walletId);
    }

    query += ' ORDER BY "fromDate" DESC';
    const result = await pool.query(query, params);
    res.json(result.rows);
  } catch (err) {
    sendError(res, err, 'Get budgets');
  }
});

// POST /budgets
router.post('/', (req, res) => write(req, res, 'Create budget', async (client) => {
  const result = await upsertRecord(client, 'budgets', req.userId, req.body);
  return { status: 201, body: { message: 'Đã lưu ngân sách', ...result } };
}));

// PUT /budgets/:id
router.put('/:id', (req, res) => write(req, res, 'Update budget', async (client) => {
  const result = await updateRecord(client, 'budgets', req.userId, req.params.id, req.body);
  return { body: { message: 'Đã cập nhật ngân sách', ...result } };
}));

// DELETE /budgets/:id - Soft delete
router.delete('/:id', (req, res) => write(req, res, 'Delete budget', async (client) => {
  await updateRecord(client, 'budgets', req.userId, req.params.id, { isDeleted: true });
  return { body: { message: 'Đã xoá ngân sách' } };
}));

module.exports = router;
