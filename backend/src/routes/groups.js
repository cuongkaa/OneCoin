const express = require('express');
const { pool } = require('../config/database');
const authMiddleware = require('../middleware/auth');
const { write, sendError } = require('../lib/http');
const { upsertRecord, updateRecord } = require('../lib/records');
const { seedDefaultGroups } = require('../lib/userData');

const router = express.Router();
router.use(authMiddleware);

const GROUP_COLS = `COALESCE("clientId", id) AS id, name, type, icon, color, "parentId", "index", "userId", "isDeleted", "updatedAt"`;

// GET /groups
router.get('/', async (req, res) => {
  try {
    const result = await pool.query(
      `SELECT ${GROUP_COLS} FROM groups WHERE "userId" = $1 AND ("isDeleted" = false OR "isDeleted" IS NULL) ORDER BY "index" ASC, id ASC`,
      [req.userId]
    );
    res.json(result.rows);
  } catch (err) {
    sendError(res, err, 'Get groups');
  }
});

// POST /groups
router.post('/', (req, res) => write(req, res, 'Create group', async (client) => {
  const result = await upsertRecord(client, 'groups', req.userId, req.body);
  return { status: 201, body: { message: 'Đã lưu nhóm', ...result } };
}));

// PUT /groups/:id
router.put('/:id', (req, res) => write(req, res, 'Update group', async (client) => {
  const result = await updateRecord(client, 'groups', req.userId, req.params.id, req.body);
  return { body: { message: 'Đã cập nhật nhóm', ...result } };
}));

// DELETE /groups/:id - Soft delete
router.delete('/:id', (req, res) => write(req, res, 'Delete group', async (client) => {
  await updateRecord(client, 'groups', req.userId, req.params.id, { isDeleted: true });
  return { body: { message: 'Đã xoá nhóm' } };
}));

// POST /groups/init — Khởi tạo nhóm mặc định có clientId đồng nhất với SQLite client
router.post('/init', (req, res) => write(req, res, 'Init groups', async (client) => {
  await seedDefaultGroups(client, req.userId);
  return { status: 201, body: { message: 'Đã khởi tạo nhóm mặc định' } };
}));

module.exports = router;
