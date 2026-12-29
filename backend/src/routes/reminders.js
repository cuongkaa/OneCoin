const express = require('express');
const { pool } = require('../config/database');
const authMiddleware = require('../middleware/auth');
const { write, sendError } = require('../lib/http');
const { upsertRecord, updateRecord } = require('../lib/records');

const router = express.Router();
router.use(authMiddleware);

// GET /reminders
router.get('/', async (req, res) => {
  try {
    const result = await pool.query(
      'SELECT * FROM reminders WHERE "userId" = $1 AND ("isDeleted" = false OR "isDeleted" IS NULL) ORDER BY "dueDate" ASC',
      [req.userId]
    );
    res.json(result.rows);
  } catch (err) {
    sendError(res, err, 'Get reminders');
  }
});

// POST /reminders
router.post('/', (req, res) => write(req, res, 'Create reminder', async (client) => {
  const result = await upsertRecord(client, 'reminders', req.userId, req.body);
  return { status: 201, body: { message: 'Đã lưu nhắc nhở', ...result } };
}));

// PUT /reminders/:id
router.put('/:id', (req, res) => write(req, res, 'Update reminder', async (client) => {
  const result = await updateRecord(client, 'reminders', req.userId, req.params.id, req.body);
  return { body: { message: 'Đã cập nhật nhắc nhở', ...result } };
}));

// DELETE /reminders/:id - Soft delete
router.delete('/:id', (req, res) => write(req, res, 'Delete reminder', async (client) => {
  await updateRecord(client, 'reminders', req.userId, req.params.id, { isDeleted: true });
  return { body: { message: 'Đã xoá nhắc nhở' } };
}));

module.exports = router;
