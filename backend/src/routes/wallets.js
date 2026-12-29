const express = require('express');
const { pool } = require('../config/database');
const authMiddleware = require('../middleware/auth');
const { write, sendError } = require('../lib/http');
const { upsertRecord, updateRecord } = require('../lib/records');

const router = express.Router();
router.use(authMiddleware);

const WALLET_COLS = `COALESCE("clientId", id) AS id, name, icon, currency, balance, "isReport", "index", "userId", "isDeleted", "updatedAt"`;

// GET /wallets
router.get('/', async (req, res) => {
  try {
    const result = await pool.query(
      `SELECT ${WALLET_COLS} FROM wallets WHERE "userId" = $1 AND ("isDeleted" = false OR "isDeleted" IS NULL) ORDER BY "index" ASC, id ASC`,
      [req.userId]
    );
    res.json(result.rows);
  } catch (err) {
    sendError(res, err, 'Get wallets');
  }
});

// GET /wallets/:id
router.get('/:id', async (req, res) => {
  try {
    const walletId = parseInt(req.params.id);
    if (Number.isNaN(walletId)) {
      return res.status(400).json({ error: 'Mã ví không hợp lệ' });
    }
    const result = await pool.query(
      `SELECT ${WALLET_COLS} FROM wallets WHERE "clientId" = $1 AND "userId" = $2 AND ("isDeleted" = false OR "isDeleted" IS NULL)`,
      [walletId, req.userId]
    );
    if (result.rows.length === 0) {
      return res.status(404).json({ error: 'Không tìm thấy ví' });
    }
    res.json(result.rows[0]);
  } catch (err) {
    sendError(res, err, 'Get wallet');
  }
});

// POST /wallets
router.post('/', (req, res) => write(req, res, 'Create wallet', async (client) => {
  const result = await upsertRecord(client, 'wallets', req.userId, req.body);
  return { status: 201, body: { message: 'Đã lưu ví', ...result } };
}));

// PUT /wallets/:id
router.put('/:id', (req, res) => write(req, res, 'Update wallet', async (client) => {
  const result = await updateRecord(client, 'wallets', req.userId, req.params.id, req.body);
  return { body: { message: 'Đã cập nhật ví', ...result } };
}));

// DELETE /wallets/:id - Soft delete
router.delete('/:id', (req, res) => write(req, res, 'Delete wallet', async (client) => {
  await updateRecord(client, 'wallets', req.userId, req.params.id, { isDeleted: true });
  return { body: { message: 'Đã xoá ví' } };
}));

module.exports = router;
