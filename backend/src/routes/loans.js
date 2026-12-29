const express = require('express');
const { pool } = require('../config/database');
const authMiddleware = require('../middleware/auth');
const { write, sendError } = require('../lib/http');
const { upsertRecord, updateRecord } = require('../lib/records');

const router = express.Router();
router.use(authMiddleware);

// GET /loans
router.get('/', async (req, res) => {
  try {
    const { type, status } = req.query;
    let query = 'SELECT * FROM loans WHERE "userId" = $1 AND ("isDeleted" = false OR "isDeleted" IS NULL)';
    const params = [req.userId];
    let paramIdx = 2;

    if (type) {
      query += ` AND type = $${paramIdx++}`;
      params.push(type);
    }
    if (status) {
      query += ` AND status = $${paramIdx++}`;
      params.push(status);
    }

    query += ' ORDER BY date DESC';
    const result = await pool.query(query, params);
    res.json(result.rows);
  } catch (err) {
    sendError(res, err, 'Get loans');
  }
});

// POST /loans
router.post('/', (req, res) => write(req, res, 'Create loan', async (client) => {
  const result = await upsertRecord(client, 'loans', req.userId, req.body);
  return { status: 201, body: { message: 'Đã lưu khoản vay', ...result } };
}));

// PUT /loans/:id
router.put('/:id', (req, res) => write(req, res, 'Update loan', async (client) => {
  const result = await updateRecord(client, 'loans', req.userId, req.params.id, req.body);
  return { body: { message: 'Đã cập nhật khoản vay', ...result } };
}));

// DELETE /loans/:id - Soft delete
router.delete('/:id', (req, res) => write(req, res, 'Delete loan', async (client) => {
  await updateRecord(client, 'loans', req.userId, req.params.id, { isDeleted: true });
  return { body: { message: 'Đã xoá khoản vay' } };
}));

// GET /loans/:id/payments
router.get('/:id/payments', async (req, res) => {
  try {
    const result = await pool.query(
      'SELECT * FROM loan_payments WHERE "loanId" = $1 AND "userId" = $2 AND ("isDeleted" = false OR "isDeleted" IS NULL) ORDER BY date DESC',
      [req.params.id, req.userId]
    );
    res.json(result.rows);
  } catch (err) {
    sendError(res, err, 'Get loan payments');
  }
});

// POST /loans/payments (dùng cho hàng đợi đồng bộ của app)
const savePayment = (req, res) => write(req, res, 'Create loan payment', async (client) => {
  const body = req.params.id ? { ...req.body, loanId: req.params.id } : req.body;
  const result = await upsertRecord(client, 'loanPayments', req.userId, body);
  return { status: 201, body: { message: 'Đã lưu thanh toán khoản vay', ...result } };
});
router.post('/payments', savePayment);
router.post('/:id/payments', savePayment);

// PUT /loans/payments/:paymentId
router.put('/payments/:paymentId', (req, res) => write(req, res, 'Update loan payment', async (client) => {
  const result = await updateRecord(client, 'loanPayments', req.userId, req.params.paymentId, req.body);
  return { body: { message: 'Đã cập nhật thanh toán khoản vay', ...result } };
}));

module.exports = router;
