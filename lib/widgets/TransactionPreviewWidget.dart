import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../model/GroupModel.dart';
import '../model/TransactionModel.dart';
import '../model/WalletModel.dart';
import '../utils/Utils.dart';
import '../utils/app_localizations.dart';
import '../utils/theme_provider.dart';

class TransactionPreviewWidget extends StatelessWidget {
  final TransactionModel transaction;
  final GroupModel group;
  final VoidCallback? onTransferTap;
  final VoidCallback? onRecurringTap;

  const TransactionPreviewWidget({
    super.key,
    required this.transaction,
    required this.group,
    this.onTransferTap,
    this.onRecurringTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final formattedAmount = Utils.currencyFormat(transaction.amount ?? 0);
    final wallet =
        context.watch<WalletModelProxy>().getById(transaction.walletId);

    final date = DateTime.tryParse(transaction.date ?? '') ?? DateTime.now();
    final formattedDate = DateFormat('HH:mm • dd/MM/yyyy').format(date);
    final s = S.of(context);
    final isExpense = transaction.type == 'expense';
    final accent = isExpense ? AppPalette.expense : AppPalette.income;

    return GestureDetector(
      onTap: () {
        Navigator.pushNamed(
          context,
          '/DetailTransaction',
          arguments: transaction,
        );
      },
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 7, horizontal: 16),
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: isDark ? AppPalette.darkCard : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isDark ? AppPalette.darkBorder : AppPalette.mintBorder,
          ),
          boxShadow: isDark
              ? const []
              : [
                  BoxShadow(
                    color: AppPalette.primary.withValues(alpha: 0.06),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(Icons.check_circle_rounded, size: 15, color: accent),
                    const SizedBox(width: 5),
                    Text(
                      '${s.get('chatbot_recorded') ?? 'Đã ghi nhận: '}${isExpense ? (s.get('chatbot_expense_label') ?? 'Chi phí') : (s.get('chatbot_income_label') ?? 'Thu nhập')}',
                      style: TextStyle(
                        color: isDark
                            ? AppPalette.textSecondaryDark
                            : AppPalette.textSecondaryLight,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                Text(
                  formattedDate,
                  style: TextStyle(
                    color: isDark
                        ? AppPalette.textSecondaryDark
                        : AppPalette.textSecondaryLight,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.13),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Center(
                    child: Icon(
                      IconData(
                        int.tryParse(group.icon ?? '') ?? 0xe532,
                        fontFamily: 'MaterialIcons',
                      ),
                      color: accent,
                      size: 24,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        Utils.translateGroupName(context, group.name),
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15.5,
                        ),
                      ),
                      if (transaction.note != null &&
                          transaction.note!.isNotEmpty)
                        Text(
                          transaction.note!,
                          style: TextStyle(
                            color: isDark
                                ? AppPalette.textSecondaryDark
                                : AppPalette.textSecondaryLight,
                            fontSize: 13.5,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Icon(
                            Icons.account_balance_wallet_outlined,
                            size: 13,
                            color: AppPalette.primaryDark,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              Utils.translateWalletName(context, wallet.name),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppPalette.primaryDark,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${isExpense ? '-' : '+'}$formattedAmount',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15.5,
                        color: accent,
                      ),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      'Chạm để sửa',
                      style: TextStyle(fontSize: 10.5, color: Colors.grey),
                    ),
                  ],
                ),
              ],
            ),
            if (onTransferTap != null || onRecurringTap != null) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  if (onTransferTap != null)
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: onTransferTap,
                        icon: const Icon(Icons.swap_horiz_rounded,
                            size: 16, color: AppPalette.primaryDark),
                        label: Text(
                          s.get('chatbot_transfer_fund') ?? 'Di chuyển quỹ',
                          style: const TextStyle(
                            color: AppPalette.primaryDark,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 7),
                          side: const BorderSide(color: AppPalette.mintBorder),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                          ),
                        ),
                      ),
                    ),
                  if (onTransferTap != null && onRecurringTap != null)
                    const SizedBox(width: 8),
                  if (onRecurringTap != null)
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: onRecurringTap,
                        icon: const Icon(Icons.event_repeat_rounded,
                            size: 16, color: AppPalette.primaryDark),
                        label: Text(
                          s.get('chatbot_recurring') ?? 'Giao dịch định kỳ',
                          style: const TextStyle(
                            color: AppPalette.primaryDark,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 7),
                          side: const BorderSide(color: AppPalette.mintBorder),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
