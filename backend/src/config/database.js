require('dotenv').config();
const { Pool } = require('pg');

/**
 * TLS tới CSDL. Có DB_CA_CERT (nội dung PEM) hoặc DB_SSL=verify thì xác minh chứng chỉ;
 * DB_SSL=true chỉ mã hoá, không chống được kẻ giả mạo máy chủ CSDL.
 */
function sslConfig(env = process.env) {
  if (env.DB_CA_CERT) return { rejectUnauthorized: true, ca: env.DB_CA_CERT.replace(/\\n/g, '\n') };
  if (env.DB_SSL === 'verify') return { rejectUnauthorized: true };
  if (env.DB_SSL === 'true') {
    console.warn('⚠️ DB_SSL=true không xác minh chứng chỉ CSDL. Nên đặt DB_SSL=verify hoặc DB_CA_CERT.');
    return { rejectUnauthorized: false };
  }
  return false;
}

const pool = new Pool({
  connectionString: process.env.DATABASE_URL,
  ssl: sslConfig(),
  max: 10,
  idleTimeoutMillis: 30000,
  connectionTimeoutMillis: 10000,
});

pool.on('connect', () => {
  console.log('Connected to PostgreSQL');
});

pool.on('error', (err) => {
  console.error('PostgreSQL pool error:', err);
});

module.exports = { pool, sslConfig };
