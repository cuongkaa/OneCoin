const DEFAULT_GROUPS = [
  { clientId: 1, name: 'Ăn uống', type: 'expense', icon: '59555', color: '#FF5722' },
  { clientId: 2, name: 'Di chuyển', type: 'expense', icon: '57756', color: '#2196F3' },
  { clientId: 3, name: 'Mua sắm', type: 'expense', icon: '59597', color: '#E91E63' },
  { clientId: 4, name: 'Sức khỏe', type: 'expense', icon: '59518', color: '#F44336' },
  { clientId: 5, name: 'Giải trí', type: 'expense', icon: '58923', color: '#9C27B0' },
  { clientId: 6, name: 'Tiền nhà', type: 'expense', icon: '59530', color: '#795548' },
  { clientId: 7, name: 'Tiền nước', type: 'expense', icon: '60048', color: '#00BCD4' },
  { clientId: 8, name: 'Tiền internet', type: 'expense', icon: '58956', color: '#3F51B5' },
  { clientId: 9, name: 'Tiền điện thoại', type: 'expense', icon: '59473', color: '#607D8B' },
  { clientId: 10, name: 'Tiền học', type: 'expense', icon: '59583', color: '#FF9800' },
  { clientId: 11, name: 'Tiền khác', type: 'expense', icon: '57424', color: '#9E9E9E' },
  { clientId: 12, name: 'Lương', type: 'income', icon: '57739', color: '#4CAF50' },
  { clientId: 13, name: 'Thưởng', type: 'income', icon: '58260', color: '#FFEB3B' },
  { clientId: 14, name: 'Lãi', type: 'income', icon: '58893', color: '#8BC34A' },
  { clientId: 15, name: 'Bán đồ', type: 'income', icon: '58737', color: '#FF9800' },
  { clientId: 16, name: 'Khác', type: 'income', icon: '57424', color: '#9E9E9E' },
  { clientId: 17, name: 'Tiền điện', type: 'expense', icon: '57630', color: '#FFC107' },
];

/** Tạo nhóm mặc định; [revive] khôi phục cả nhóm mặc định đã bị xoá. */
async function seedDefaultGroups(client, userId, { revive = false } = {}) {
  for (const g of DEFAULT_GROUPS) {
    await client.query(
      `INSERT INTO groups ("clientId", name, type, icon, color, "index", "userId", "isDeleted", "updatedAt", "editedAt")
       VALUES ($1, $2, $3, $4, $5, 1, $6, false, NOW(), $7)
       ON CONFLICT ("userId", "clientId") DO ${revive
    ? `UPDATE SET name = EXCLUDED.name, type = EXCLUDED.type, icon = EXCLUDED.icon, color = EXCLUDED.color,
         "parentId" = NULL, "isDeleted" = false, "updatedAt" = NOW(), "editedAt" = EXCLUDED."editedAt"`
    : 'NOTHING'}`,
      [g.clientId, g.name, g.type, g.icon, g.color, userId, Date.now()]
    );
  }
}

/**
 * Xoá toàn bộ dữ liệu tài chính của một người dùng.
 * Giữ lại dòng rỗng (đã xoá sạch nội dung) để thiết bị khác biết mà xoá theo khi đồng bộ.
 */
async function wipeUserData(client, userId) {
  const scrub = {
    loan_payments: 'amount = 0, note = NULL, date = NULL',
    loans: '"personName" = NULL, "phoneNumber" = NULL, amount = 0, "paidAmount" = 0, note = NULL, date = NULL, "dueDate" = NULL',
    reminders: 'title = NULL, amount = 0, note = NULL, "dueDate" = NULL',
    budgets: 'title = NULL, budget = 0, note = NULL',
    transactions_table: 'title = NULL, amount = 0, note = NULL, date = NULL, "notifyDate" = NULL',
    groups: 'name = NULL',
    wallets: 'name = NULL, balance = 0',
  };
  for (const [table, content] of Object.entries(scrub)) {
    await client.query(
      `UPDATE ${table} SET ${content}, "isDeleted" = true, "updatedAt" = NOW(), "editedAt" = $2 WHERE "userId" = $1`,
      [userId, Date.now()]
    );
  }
  await client.query('DELETE FROM app_notifications WHERE "userId" = $1', [userId]);
  await seedDefaultGroups(client, userId, { revive: true });
}

module.exports = { seedDefaultGroups, wipeUserData };
