/**
 * Database Initialization Script (PostgreSQL / Supabase)
 * Run this once to create all tables:
 *   node src/scripts/initDb.js
 */
require('dotenv').config();
const { pool } = require('../config/database');

async function initDatabase() {
  const client = await pool.connect();
  try {
    console.log('Connected to PostgreSQL. Creating/migrating tables...');

    // Users table
    await client.query(`
      CREATE TABLE IF NOT EXISTS users (
        id VARCHAR(255) PRIMARY KEY,
        username VARCHAR(100) UNIQUE NOT NULL,
        email VARCHAR(255) UNIQUE NOT NULL,
        password VARCHAR(255) NOT NULL,
        "displayName" VARCHAR(255),
        role VARCHAR(20) DEFAULT 'user',
        "isLocked" BOOLEAN DEFAULT false,
        "createdAt" TIMESTAMP DEFAULT NOW()
      );
      ALTER TABLE users ADD COLUMN IF NOT EXISTS "displayName" VARCHAR(255);
      ALTER TABLE users ADD COLUMN IF NOT EXISTS role VARCHAR(20) DEFAULT 'user';
      ALTER TABLE users ADD COLUMN IF NOT EXISTS "isLocked" BOOLEAN DEFAULT false;
      ALTER TABLE users ADD COLUMN IF NOT EXISTS "createdAt" TIMESTAMP DEFAULT NOW();
    `);

    // Wallets table (thêm clientId để giữ nguyên ID ví cục bộ theo từng user)
    await client.query(`
      CREATE TABLE IF NOT EXISTS wallets (
        id SERIAL PRIMARY KEY,
        "clientId" INT,
        name VARCHAR(255),
        icon VARCHAR(255),
        currency VARCHAR(10) DEFAULT 'VND',
        balance DOUBLE PRECISION DEFAULT 0,
        "isReport" BOOLEAN DEFAULT true,
        "index" INT DEFAULT 0,
        "userId" VARCHAR(255) NOT NULL REFERENCES users(id),
        "isDeleted" BOOLEAN DEFAULT false,
        "updatedAt" TIMESTAMP DEFAULT NOW()
      );
      ALTER TABLE wallets ADD COLUMN IF NOT EXISTS "clientId" INT;
      UPDATE wallets SET "clientId" = id WHERE "clientId" IS NULL;
      CREATE UNIQUE INDEX IF NOT EXISTS idx_wallets_user_client ON wallets ("userId", "clientId");
    `);

    // Groups table (thêm clientId để giữ nguyên ID nhóm danh mục theo từng user)
    await client.query(`
      CREATE TABLE IF NOT EXISTS groups (
        id SERIAL PRIMARY KEY,
        "clientId" INT,
        name VARCHAR(255),
        type VARCHAR(50),
        icon VARCHAR(255),
        color VARCHAR(20),
        "parentId" INT,
        "index" INT DEFAULT 1,
        "userId" VARCHAR(255) NOT NULL REFERENCES users(id),
        "isDeleted" BOOLEAN DEFAULT false,
        "updatedAt" TIMESTAMP DEFAULT NOW()
      );
      ALTER TABLE groups ADD COLUMN IF NOT EXISTS "clientId" INT;
      UPDATE groups SET "clientId" = id WHERE "clientId" IS NULL;
      CREATE UNIQUE INDEX IF NOT EXISTS idx_groups_user_client ON groups ("userId", "clientId");
    `);

    // Transactions table (bổ sung categorySource cho mô hình ML)
    await client.query(`
      CREATE TABLE IF NOT EXISTS transactions_table (
        id VARCHAR(255) PRIMARY KEY,
        title VARCHAR(255),
        amount DOUBLE PRECISION,
        unit VARCHAR(10) DEFAULT 'VND',
        type VARCHAR(50),
        date VARCHAR(50),
        note TEXT,
        "addToReport" BOOLEAN DEFAULT true,
        "notifyDate" VARCHAR(50),
        "walletId" INT,
        "groupId" INT,
        "categorySource" VARCHAR(50),
        "userId" VARCHAR(255) NOT NULL REFERENCES users(id),
        "isDeleted" BOOLEAN DEFAULT false,
        "updatedAt" TIMESTAMP DEFAULT NOW()
      );
      ALTER TABLE transactions_table ADD COLUMN IF NOT EXISTS "categorySource" VARCHAR(50);
      -- "addToReport" bị các bản app cũ lưu ngược nghĩa nên không dùng để lọc báo cáo
      ALTER TABLE transactions_table ADD COLUMN IF NOT EXISTS "excludeFromReport" BOOLEAN DEFAULT false;
    `);

    // Budgets table (thêm clientId để không bị nhân bản khi đồng bộ)
    await client.query(`
      CREATE TABLE IF NOT EXISTS budgets (
        id SERIAL PRIMARY KEY,
        "clientId" INT,
        title VARCHAR(255),
        budget DOUBLE PRECISION,
        unit VARCHAR(10) DEFAULT 'VND',
        type VARCHAR(50),
        "fromDate" VARCHAR(50),
        "toDate" VARCHAR(50),
        note TEXT,
        "isRepeat" BOOLEAN DEFAULT false,
        "walletId" INT,
        "groupId" INT,
        "budgetType" VARCHAR(50) DEFAULT 'month',
        "userId" VARCHAR(255) NOT NULL REFERENCES users(id),
        "isDeleted" BOOLEAN DEFAULT false,
        "updatedAt" TIMESTAMP DEFAULT NOW()
      );
      ALTER TABLE budgets ADD COLUMN IF NOT EXISTS "clientId" INT;
      UPDATE budgets SET "clientId" = id WHERE "clientId" IS NULL;
      CREATE UNIQUE INDEX IF NOT EXISTS idx_budgets_user_client ON budgets ("userId", "clientId");
    `);

    // Reminders table
    await client.query(`
      CREATE TABLE IF NOT EXISTS reminders (
        id VARCHAR(255) PRIMARY KEY,
        title VARCHAR(255),
        amount DOUBLE PRECISION,
        type VARCHAR(50),
        "dueDate" VARCHAR(50),
        "remindBeforeDays" INT DEFAULT 0,
        "remindTime" VARCHAR(10) DEFAULT '08:00',
        "isPaid" BOOLEAN DEFAULT false,
        note TEXT,
        "userId" VARCHAR(255) NOT NULL REFERENCES users(id),
        "isDeleted" BOOLEAN DEFAULT false,
        "updatedAt" TIMESTAMP DEFAULT NOW()
      )
    `);

    // Loans table
    await client.query(`
      CREATE TABLE IF NOT EXISTS loans (
        id VARCHAR(255) PRIMARY KEY,
        "personName" VARCHAR(255),
        amount DOUBLE PRECISION,
        "paidAmount" DOUBLE PRECISION DEFAULT 0,
        type VARCHAR(50),
        date VARCHAR(50),
        "dueDate" VARCHAR(50),
        note TEXT,
        status VARCHAR(50) DEFAULT 'unpaid',
        currency VARCHAR(10) DEFAULT 'VND',
        "walletId" INT,
        "phoneNumber" VARCHAR(50),
        "remindBeforeDays" INT,
        "remindTime" VARCHAR(10),
        "userId" VARCHAR(255) NOT NULL REFERENCES users(id),
        "isDeleted" BOOLEAN DEFAULT false,
        "updatedAt" TIMESTAMP DEFAULT NOW()
      )
    `);

    // Loan Payments table
    await client.query(`
      CREATE TABLE loan_payments_dummy_check (x int);
      DROP TABLE loan_payments_dummy_check;
    `).catch(() => {});

    await client.query(`
      CREATE TABLE IF NOT EXISTS loan_payments (
        id VARCHAR(255) PRIMARY KEY,
        "loanId" VARCHAR(255) REFERENCES loans(id),
        amount DOUBLE PRECISION,
        date VARCHAR(50),
        note TEXT,
        "walletId" INT,
        "userId" VARCHAR(255) NOT NULL REFERENCES users(id),
        "isDeleted" BOOLEAN DEFAULT false,
        "updatedAt" TIMESTAMP DEFAULT NOW()
      )
    `);

    // App Notifications table
    await client.query(`
      CREATE TABLE IF NOT EXISTS app_notifications (
        id VARCHAR(255) PRIMARY KEY,
        title VARCHAR(255),
        body TEXT,
        type VARCHAR(50),
        date VARCHAR(50),
        "isRead" BOOLEAN DEFAULT false,
        "referenceId" VARCHAR(255),
        "userId" VARCHAR(255) NOT NULL REFERENCES users(id)
      )
    `);

    // Processed Requests table (Idempotency)
    await client.query(`
      CREATE TABLE IF NOT EXISTS processed_requests (
        id SERIAL PRIMARY KEY,
        "requestId" VARCHAR(255) UNIQUE NOT NULL,
        "userId" VARCHAR(255),
        endpoint VARCHAR(500),
        "processedAt" TIMESTAMP DEFAULT NOW()
      )
    `);

    // Refresh Tokens table
    await client.query(`
      CREATE TABLE IF NOT EXISTS refresh_tokens (
        id SERIAL PRIMARY KEY,
        "userId" VARCHAR(255) NOT NULL REFERENCES users(id),
        token VARCHAR(255) UNIQUE NOT NULL,
        "deviceId" VARCHAR(255),
        "userAgent" VARCHAR(500),
        "expiresAt" TIMESTAMP,
        "createdAt" TIMESTAMP DEFAULT NOW()
      );
      ALTER TABLE refresh_tokens ADD COLUMN IF NOT EXISTS "deviceId" VARCHAR(255);
      ALTER TABLE refresh_tokens ADD COLUMN IF NOT EXISTS "userAgent" VARCHAR(500);
      ALTER TABLE refresh_tokens ADD COLUMN IF NOT EXISTS "expiresAt" TIMESTAMP;
      ALTER TABLE refresh_tokens ADD COLUMN IF NOT EXISTS "createdAt" TIMESTAMP DEFAULT NOW();
      -- Token cũ lưu dạng uuid 36 ký tự: đổi sang bản băm SHA-256, người dùng không bị đăng xuất
      UPDATE refresh_tokens SET token = encode(sha256(token::bytea), 'hex') WHERE length(token) = 36;
    `);

    // "editedAt": thời điểm người dùng sửa (ms), để thiết bị gửi muộn không ghi đè bản mới hơn
    for (const table of ['wallets', 'groups', 'transactions_table', 'budgets', 'loans', 'loan_payments', 'reminders']) {
      await client.query(`
        ALTER TABLE ${table} ADD COLUMN IF NOT EXISTS "editedAt" BIGINT;
        CREATE INDEX IF NOT EXISTS idx_${table}_user_updated ON ${table} ("userId", "updatedAt");
      `);
    }
    await client.query(`
      CREATE INDEX IF NOT EXISTS idx_transactions_user_wallet ON transactions_table ("userId", "walletId");
      CREATE INDEX IF NOT EXISTS idx_loan_payments_loan ON loan_payments ("loanId");
      CREATE INDEX IF NOT EXISTS idx_refresh_tokens_user ON refresh_tokens ("userId");
      CREATE INDEX IF NOT EXISTS idx_processed_requests_time ON processed_requests ("processedAt");
    `);

    // Data Deletion Requests table
    await client.query(`
      CREATE TABLE IF NOT EXISTS data_deletion_requests (
        id SERIAL PRIMARY KEY,
        "userId" VARCHAR(255) NOT NULL REFERENCES users(id) ON DELETE CASCADE,
        status VARCHAR(20) DEFAULT 'pending',
        "createdAt" TIMESTAMP DEFAULT NOW(),
        "processedAt" TIMESTAMP
      )
    `);

    console.log('🎉 All PostgreSQL tables & indexes verified successfully!');
  } finally {
    client.release();
  }
}

if (require.main === module) {
  initDatabase()
    .then(() => pool.end())
    .catch(async (err) => {
      console.error('❌ Database initialization failed:', err);
      await pool.end();
      process.exitCode = 1;
    });
}

module.exports = { initDatabase };
