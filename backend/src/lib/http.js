const { pool } = require('../config/database');

/** Lỗi có chủ đích, thông báo được gửi thẳng cho client. */
class HttpError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}

const DB_DOWN_CODES = new Set([
  'ECONNREFUSED', 'ECONNRESET', 'ENOTFOUND', 'ETIMEDOUT', 'EPIPE', 'EAI_AGAIN',
  '57P01', '57P02', '57P03', '53300', '08000', '08001', '08003', '08004', '08006',
]);

/** CSDL không phản hồi (khác với lỗi trong câu lệnh): client nên thử lại sau. */
function isDatabaseDown(err) {
  return DB_DOWN_CODES.has(err?.code)
    || (Array.isArray(err?.errors) && err.errors.some(isDatabaseDown))
    || /connection terminated|timeout exceeded when trying to connect|Connection timeout/i.test(err?.message || '');
}

function sendError(res, err, context) {
  if (err instanceof HttpError) {
    return res.status(err.status).json({ error: err.message });
  }
  console.error(`${context} error:`, err.message);
  if (isDatabaseDown(err)) {
    return res.status(503).json({ error: 'Máy chủ đang bận, vui lòng thử lại sau' });
  }
  return res.status(500).json({ error: 'Lỗi hệ thống' });
}

/**
 * Chạy một thao tác ghi trong một transaction, cùng với dấu "đã xử lý" của requestId.
 * Nhờ vậy gửi lại do mất mạng không bao giờ áp dụng hai lần, và lỗi giữa chừng
 * không để lại dấu khiến lần gửi lại bị bỏ qua.
 */
async function write(req, res, context, fn) {
  let client;
  try {
    client = await pool.connect();
    await client.query('BEGIN');
    const requestId = req.body?.requestId;
    if (typeof requestId === 'string' && requestId && requestId.length <= 128) {
      const mark = await client.query(
        `INSERT INTO processed_requests ("requestId", "userId", endpoint, "processedAt")
         VALUES ($1, $2, $3, NOW()) ON CONFLICT ("requestId") DO NOTHING`,
        [requestId, req.userId, `${req.method} ${req.originalUrl}`.slice(0, 500)]
      );
      if (mark.rowCount === 0) {
        await client.query('ROLLBACK');
        return res.status(409).json({ message: 'Request đã được xử lý' });
      }
    }
    const { status = 200, body } = await fn(client);
    await client.query('COMMIT');
    res.status(status).json(body);
  } catch (err) {
    await client?.query('ROLLBACK').catch(() => {});
    sendError(res, err, context);
  } finally {
    client?.release();
  }
  // Dọn ngẫu nhiên 2% các requestId quá 7 ngày để bảng không phình vô hạn
  if (Math.random() < 0.02) {
    pool.query(`DELETE FROM processed_requests WHERE "processedAt" < NOW() - INTERVAL '7 days'`).catch(() => {});
  }
}

module.exports = { HttpError, isDatabaseDown, sendError, write };
