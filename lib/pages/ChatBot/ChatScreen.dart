import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:uuid/uuid.dart';
import '../../model/GroupModel.dart';
import '../../model/ReminderModel.dart';
import '../../model/TransactionModel.dart';
import '../../model/WalletModel.dart';
import '../../services/GeminiService.dart';
import '../../services/StreakGamificationService.dart';
import '../../utils/Utils.dart';
import '../../utils/ai_persona_provider.dart';
import '../../utils/app_localizations.dart';
import '../../utils/currency_provider.dart';
import '../../utils/theme_provider.dart';
import '../../widgets/AiMascotWidget.dart';
import '../../widgets/ChatMessageWidget.dart';
import '../../widgets/ShowTransaction.dart';
import '../../widgets/TransactionPreviewWidget.dart';
import '../Gamification/SavingsIslandScreen.dart';
import '../Transaction/addtransaction/ReceiptScanScreen.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final List<dynamic> _messages = [];
  final stt.SpeechToText _speech = stt.SpeechToText();

  bool _isTyping = false;
  bool _isListening = false;
  bool _speechSubmitted = false;
  bool _hasTypedText = false;
  int? _activeWalletId;

  @override
  void initState() {
    super.initState();
    _textController.addListener(() {
      final nonEmpty = _textController.text.trim().isNotEmpty;
      if (nonEmpty != _hasTypedText && mounted) {
        setState(() => _hasTypedText = nonEmpty);
      }
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final personaProv = context.read<AiPersonaProvider>();
      final walletProxy = context.read<WalletModelProxy>();
      final txProxy = context.read<TransactionModelProxy>();
      final groupProxy = context.read<GroupModelProxy>();

      if (groupProxy.getAll().isEmpty) {
        groupProxy.fetchAll();
      }
      final wallets = walletProxy.getAll();
      setState(() {
        _activeWalletId = txProxy.walletModel.id != 0
            ? txProxy.walletModel.id
            : (wallets.isNotEmpty ? wallets.first.id : 1);

        _messages.add(
          ChatMessage(
            text: _welcomeForPersona(personaProv.persona),
            isUser: false,
          ),
        );
      });
    });
  }

  String _welcomeForPersona(AiPersona persona) {
    switch (persona) {
      case AiPersona.cheerleader:
        return 'Chào bạn yêu! 💖 Hôm nay có khoản thu chi nào, cứ gõ gộp 1 câu (vd: "bữa tối 100k, mua sắm 400k") hoặc bấm 📷 quét mã VietQR cho Mochi nha!';
      case AiPersona.strictMom:
        return 'Khai thật mau! 🩴 Hôm nay quẹt thẻ hay mua trà sữa bao nhiêu rồi? Gõ cả cụm như "ăn trưa 45k, mua áo 250k" hoặc chụp hóa đơn đây mẹ kiểm tra!';
      case AiPersona.wiseAdvisor:
        return 'Xin chào. Bạn có thể nhập nhiều bút toán cùng lúc (vd: "ăn tối 100k, đổ xăng 70k"), nói qua giọng nói hoặc quét hóa đơn VietQR/OCR để hạch toán tức thì.';
    }
  }

  @override
  void dispose() {
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _toggleListening() async {
    if (_isListening) {
      await _speech.stop();
      setState(() => _isListening = false);
      return;
    }

    final available = await _speech.initialize(
      onStatus: (status) {
        if ((status == 'done' || status == 'notListening') && mounted) {
          setState(() => _isListening = false);
        }
      },
      onError: (_) {
        if (mounted) setState(() => _isListening = false);
      },
    );

    if (available) {
      setState(() {
        _isListening = true;
        _speechSubmitted = false;
      });
      await _speech.listen(
        onResult: (result) {
          if (_speechSubmitted) return;
          setState(() {
            _textController.text = result.recognizedWords;
            _textController.selection = TextSelection.fromPosition(
              TextPosition(offset: _textController.text.length),
            );
          });
        },
        localeId: 'vi_VN',
        listenOptions: stt.SpeechListenOptions(
          listenMode: stt.ListenMode.dictation,
          cancelOnError: true,
        ),
        listenFor: const Duration(seconds: 30),
        pauseFor: const Duration(seconds: 3),
      );
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            S.of(context).get('speech_not_available') ??
                'Không thể bật giọng nói. Vui lòng kiểm tra quyền Micro.',
          ),
          backgroundColor: AppPalette.expense,
        ),
      );
    }
  }

  void _scrollToBottom() {
    if (_scrollController.hasClients) {
      Future.delayed(const Duration(milliseconds: 120), () {
        if (_scrollController.hasClients) {
          _scrollController.animateTo(
            _scrollController.position.maxScrollExtent,
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
          );
        }
      });
    }
  }

  Future<void> _maybeShowStreakCelebration() async {
    final streakService = context.read<StreakGamificationService>();
    final shouldCelebrate = await streakService.checkAndMarkDailyCelebration();
    if (!shouldCelebrate || !mounted) return;

    final txList = context.read<TransactionModelProxy>().getAll();
    final stats = StreakGamificationService.computeFromTransactions(txList);
    final persona = context.read<AiPersonaProvider>().persona;

    await showDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 24, 22, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AiMascotWidget(persona: persona, size: 96),
              const SizedBox(height: 10),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '🔥 ${stats.currentStreak > 0 ? stats.currentStreak : 1} ngày chuỗi!',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFFD97706),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Tuyệt vời! Bạn đã giữ lửa hôm nay!',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              const Text(
                'Mỗi ngày ghi chép đều đặn giúp bạn mở khóa thêm công trình mới trên Đảo tiết kiệm.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13.5, color: Colors.grey),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const SavingsIslandScreen(),
                          ),
                        );
                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppPalette.primaryDark,
                        side: const BorderSide(color: AppPalette.mintBorder),
                        shape: const StadiumBorder(),
                      ),
                      child: const Text('🏝️ Thăm đảo'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () => Navigator.pop(ctx),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppPalette.primary,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: const StadiumBorder(),
                      ),
                      child: const Text(
                        'Tiếp tục',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openLiveQrAndReceiptScanner() async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => const ReceiptScanScreen(standaloneMode: true),
      ),
    );
    if (saved == true && mounted) {
      final txProxy = context.read<TransactionModelProxy>();
      final groupProxy = context.read<GroupModelProxy>();
      final personaProv = context.read<AiPersonaProvider>();
      final newest = txProxy.getNewest(1);
      if (newest.isNotEmpty) {
        final tx = newest.first;
        final grp = groupProxy.getById(tx.groupId);
        final reply = personaProv.buildTransactionReply(
          items: [
            {
              'amount': tx.amount ?? 0.0,
              'type': tx.type ?? 'expense',
              'groupName': grp.name ?? 'Chi tiêu',
            }
          ],
          formatMoney: Utils.currencyFormat,
        );
        setState(() {
          _messages.add(ChatMessage(text: '📷 $reply', isUser: false));
          _messages.add({
            'type': 'transaction_preview',
            'transaction': tx,
            'group': grp,
          });
        });
        _scrollToBottom();
        await _maybeShowStreakCelebration();
      }
    }
  }

  Future<void> _handleSubmitted(String text) async {
    final clean = text.trim();
    if (clean.isEmpty) return;
    _speechSubmitted = true;

    if (_isListening) {
      await _speech.stop();
      setState(() => _isListening = false);
    }

    _textController.clear();
    setState(() {
      _messages.add(ChatMessage(text: clean, isUser: true));
      _isTyping = true;
    });
    _scrollToBottom();

    final transactionProxy = context.read<TransactionModelProxy>();
    final groupProxy = context.read<GroupModelProxy>();
    final walletProxy = context.read<WalletModelProxy>();
    final personaProv = context.read<AiPersonaProvider>();

    var groups = groupProxy.getAll();
    if (groups.isEmpty) {
      await groupProxy.fetchAll();
      groups = groupProxy.getAll();
    }

    final s = S.of(context);
    final locale = s.languageCode;
    final currentCurrency = CurrencyProvider.currentCurrency;
    final wallets = walletProxy.getAll();

    try {
      final batch = await GeminiService.parseMultipleTransactions(
        clean,
        groups,
        wallets,
        locale,
        currentCurrency,
        personaCode: personaProv.personaCode,
      );

      if (!mounted) return;
      setState(() => _isTyping = false);

      if (batch.items.isEmpty) {
        setState(() {
          _messages.add(ChatMessage(
            text: 'Mochi chưa đọc ra giao dịch, bạn thử nói rõ số tiền nhé (vd: "ăn trưa 50k")!',
            isUser: false,
          ));
        });
        _scrollToBottom();
        return;
      }

      final first = batch.items.first;

      // 1. CREATE WALLET INTENT
      if (first.intent == ChatIntent.createWallet) {
        final walletName = first.walletName ?? 'Ví mới';
        final walletBalance = first.walletBalance;
        final exists = wallets.any(
          (w) => w.name?.toLowerCase() == walletName.toLowerCase(),
        );
        if (exists) {
          setState(() {
            _messages.add(ChatMessage(
              text: 'Ví "$walletName" đã có sẵn trong danh sách của bạn rồi nha! 📋',
              isUser: false,
            ));
          });
        } else {
          final created = WalletModel(
            walletProxy.getId(),
            name: walletName,
            icon: 'assets/images/icon_wallet_primary.png',
            balance: walletBalance,
            currency: currentCurrency,
            isReport: true,
          );
          await walletProxy.add(created);
          setState(() {
            _activeWalletId = created.id;
            _messages.add(ChatMessage(
              text:
                  '✅ Đã tạo ví "$walletName" với số dư ${Utils.currencyFormat(walletBalance)}!',
              isUser: false,
            ));
          });
        }
        _scrollToBottom();
        return;
      }

      // 2. QUERY TRANSACTIONS INTENT
      if (first.intent == ChatIntent.queryTransactions) {
        final from = first.queryDateFrom ?? DateTime.now();
        final to = first.queryDateTo ?? DateTime.now();
        final found = transactionProxy.getAllByDate(from, to);

        if (found.isEmpty) {
          setState(() {
            _messages.add(ChatMessage(
              text:
                  'Chưa có giao dịch nào được ghi trong khoảng thời gian này 📭',
              isUser: false,
            ));
          });
        } else {
          double totalExp = 0;
          double totalInc = 0;
          for (final t in found) {
            if (t.type == 'expense') {
              totalExp += t.amount ?? 0;
            } else {
              totalInc += t.amount ?? 0;
            }
          }
          final summaryBuf = StringBuffer(
              '📊 Tổng kết: ${found.length} giao dịch');
          if (totalExp > 0) {
            summaryBuf.write('\n💸 Tổng chi: ${Utils.currencyFormat(totalExp)}');
          }
          if (totalInc > 0) {
            summaryBuf.write('\n💰 Tổng thu: ${Utils.currencyFormat(totalInc)}');
          }

          setState(() {
            _messages.add(ChatMessage(
              text: summaryBuf.toString(),
              isUser: false,
            ));
            for (final t in found.take(8)) {
              _messages.add({
                'type': 'transaction_preview',
                'transaction': t,
                'group': groupProxy.getById(t.groupId),
              });
            }
          });
        }
        _scrollToBottom();
        return;
      }

      // 3. MULTI OR SINGLE ADD-TRANSACTION INTENT
      final validItems = batch.items
          .where((it) => it.isRealTransaction && it.amount > 0)
          .toList();

      if (validItems.isEmpty) {
        setState(() {
          _messages.add(ChatMessage(
            text: batch.aiReply ??
                'Bạn hãy nhắn kèm số tiền nhé! Ví dụ: "bữa tối 100k, mua sắm 400k" ✨',
            isUser: false,
          ));
        });
        _scrollToBottom();
        return;
      }

      final createdRecords = <Map<String, dynamic>>[];
      final summaryForPersona = <Map<String, dynamic>>[];

      for (final item in validItems) {
        final matchedGroup = groups.firstWhere(
          (g) => g.id == item.groupId,
          orElse: () => groups.first,
        );

        int walletId = item.walletId;
        if (walletId <= 0 || !wallets.any((w) => w.id == walletId)) {
          walletId = _activeWalletId ??
              (wallets.isNotEmpty ? wallets.first.id : 1);
        }

        final tx = TransactionModel(
          const Uuid().v4(),
          title: matchedGroup.name ?? 'Giao dịch',
          amount: item.amount,
          unit: currentCurrency,
          type: matchedGroup.type ?? 'expense',
          date: item.date.toIso8601String(),
          note: item.note,
          addToReport: true,
          walletId: walletId,
          groupId: matchedGroup.id,
          categorySource: CategorySource.mlSuggestedAccepted,
        );

        await transactionProxy.add(tx);
        final wallet = walletProxy.getById(walletId);
        final nextBalance = tx.type == 'expense'
            ? (wallet.balance ?? 0) - (tx.amount ?? 0)
            : (wallet.balance ?? 0) + (tx.amount ?? 0);
        await walletProxy.updateBalance(wallet, nextBalance);

        createdRecords.add({
          'type': 'transaction_preview',
          'transaction': tx,
          'group': matchedGroup,
        });
        summaryForPersona.add({
          'amount': tx.amount ?? 0.0,
          'type': tx.type ?? 'expense',
          'groupName': matchedGroup.name ?? 'Chi tiêu',
        });
      }

      final replyText = (batch.aiReply != null && batch.aiReply!.trim().isNotEmpty)
          ? batch.aiReply!.trim()
          : personaProv.buildTransactionReply(
              items: summaryForPersona,
              formatMoney: Utils.currencyFormat,
            );

      setState(() {
        _messages.add(ChatMessage(text: replyText, isUser: false));
        _messages.addAll(createdRecords);
      });
      _scrollToBottom();
      await _maybeShowStreakCelebration();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isTyping = false;
        _messages.add(ChatMessage(
          text: 'Có lỗi nhỏ khi phân tích: $e',
          isUser: false,
        ));
      });
      _scrollToBottom();
    }
  }

  // ── FUND TRANSFER MODAL ("Di chuyển quỹ" — ref_32) ──
  Future<void> _showFundTransferSheet() async {
    final walletProxy = context.read<WalletModelProxy>();
    final wallets = walletProxy.getAll();
    if (wallets.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Bạn cần có ít nhất 2 ví để di chuyển quỹ (gõ "tạo ví Tiết Kiệm" để tạo nhanh!).',
          ),
        ),
      );
      return;
    }

    int fromId = wallets.first.id;
    int toId = wallets[1].id;
    final amountCtrl = TextEditingController();
    final noteCtrl = TextEditingController(text: 'Chuyển quỹ nội bộ');

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).cardColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                18,
                20,
                MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    '⇄ Di chuyển quỹ giữa các ví',
                    textAlign: TextAlign.center,
                    style:
                        TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<int>(
                    value: fromId,
                    decoration: const InputDecoration(labelText: 'Từ ví nguồn'),
                    items: wallets
                        .map((w) => DropdownMenuItem(
                              value: w.id,
                              child: Text(
                                '${w.name} (${Utils.currencyFormat(w.balance ?? 0)})',
                              ),
                            ))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setSheetState(() => fromId = v);
                    },
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int>(
                    value: toId,
                    decoration: const InputDecoration(labelText: 'Sang ví đích'),
                    items: wallets
                        .map((w) => DropdownMenuItem(
                              value: w.id,
                              child: Text(
                                '${w.name} (${Utils.currencyFormat(w.balance ?? 0)})',
                              ),
                            ))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setSheetState(() => toId = v);
                    },
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: amountCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'Số tiền chuyển',
                      suffixText: CurrencyProvider.currentCurrency,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: noteCtrl,
                    decoration: const InputDecoration(labelText: 'Ghi chú'),
                  ),
                  const SizedBox(height: 18),
                  ElevatedButton(
                    onPressed: () async {
                      final amt = double.tryParse(
                            amountCtrl.text.replaceAll(RegExp(r'[^0-9.]'), ''),
                          ) ??
                          0;
                      if (amt <= 0 || fromId == toId) return;
                      final src = walletProxy.getById(fromId);
                      final dst = walletProxy.getById(toId);
                      await walletProxy.updateBalance(
                          src, (src.balance ?? 0) - amt);
                      await walletProxy.updateBalance(
                          dst, (dst.balance ?? 0) + amt);
                      if (ctx.mounted) Navigator.pop(ctx);
                      if (mounted) {
                        setState(() {
                          _messages.add(ChatMessage(
                            text:
                                '⇄ Đã chuyển ${Utils.currencyFormat(amt)} từ "${src.name}" sang "${dst.name}" thành công!',
                            isUser: false,
                          ));
                        });
                        _scrollToBottom();
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppPalette.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: const StadiumBorder(),
                    ),
                    child: const Text(
                      'Xác nhận chuyển quỹ',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  // ── RECURRING TRANSACTION MODAL ("Giao dịch định kỳ" — ref_32) ──
  Future<void> _showRecurringSheet({
    String? initialTitle,
    double? initialAmount,
  }) async {
    final titleCtrl = TextEditingController(text: initialTitle ?? '');
    final amountCtrl = TextEditingController(
      text: initialAmount != null ? initialAmount.toStringAsFixed(0) : '',
    );

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).cardColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          18,
          20,
          MediaQuery.of(ctx).viewInsets.bottom + 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              '↻ Thiết lập giao dịch & nhắc hẹn định kỳ',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 17.5, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: titleCtrl,
              decoration: const InputDecoration(
                labelText: 'Tên khoản định kỳ (vd: Tiền nhà, Netflix, Điện)',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: amountCtrl,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: 'Số tiền dự kiến',
                suffixText: CurrencyProvider.currentCurrency,
              ),
            ),
            const SizedBox(height: 18),
            ElevatedButton(
              onPressed: () async {
                final title = titleCtrl.text.trim();
                final amt = double.tryParse(
                      amountCtrl.text.replaceAll(RegExp(r'[^0-9.]'), ''),
                    ) ??
                    0;
                if (title.isEmpty || amt <= 0) return;

                final due = DateTime.now().add(const Duration(days: 30));
                final reminder = Reminder(
                  id: const Uuid().v4(),
                  title: title,
                  amount: amt,
                  type: 'khác',
                  dueDate: due.toIso8601String(),
                  remindBeforeDays: 2,
                  remindTime: '09:00',
                  isPaid: 0,
                  note: 'Tạo từ Trợ lý Mochi AI',
                );
                await context.read<ReminderProvider>().addReminder(reminder);
                if (ctx.mounted) Navigator.pop(ctx);
                if (mounted) {
                  setState(() {
                    _messages.add(ChatMessage(
                      text:
                          '↻ Đã lưu khoản định kỳ "$title" (${Utils.currencyFormat(amt)}) vào Lịch nhắc hẹn hàng tháng!',
                      isUser: false,
                    ));
                  });
                  _scrollToBottom();
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppPalette.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: const StadiumBorder(),
              ),
              child: const Text(
                'Lưu lịch định kỳ',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── AI MEMORY VIEWER & TRAINER ("Bộ nhớ AI" — ref_32) ──
  Future<void> _showAiMemorySheet() async {
    final txProxy = context.read<TransactionModelProxy>();
    final groupProxy = context.read<GroupModelProxy>();
    final groups = groupProxy.getAll();

    // Tổng hợp các quy tắc thói quen cá nhân mà Layer 1 ML đã học
    final learnedMap = <String, String>{};
    for (final tx in txProxy.getAll()) {
      final note = (tx.note ?? '').trim();
      if (note.length < 2) continue;
      if (tx.categorySource == null ||
          tx.categorySource == CategorySource.userManual ||
          tx.categorySource == CategorySource.mlSuggestedAccepted ||
          tx.categorySource == CategorySource.quickChip) {
        final key = note.toLowerCase();
        if (!learnedMap.containsKey(key) && learnedMap.length < 18) {
          learnedMap[note] = groupProxy.getById(tx.groupId).name ?? 'Chi tiêu';
        }
      }
    }

    final keywordCtrl = TextEditingController();
    int selectedGroupId = groups.isNotEmpty ? groups.first.id : 1;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).cardColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          return Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              18,
              20,
              MediaQuery.of(ctx).viewInsets.bottom + 24,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.psychology_rounded,
                        color: AppPalette.primaryDark),
                    SizedBox(width: 8),
                    Text(
                      'Bộ nhớ Học máy Mochi AI (3 Tầng)',
                      style:
                          TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppPalette.primarySoft,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Text(
                    '• Tầng 1: Online Learning học trực tiếp từ thói quen của bạn\n'
                    '• Tầng 2: TF-IDF + Multinomial Naive Bayes huấn luyện sẵn\n'
                    '• Tầng 3: Từ điển Ngữ nghĩa Thương hiệu Việt Nam',
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.4,
                      color: AppPalette.fabSlate,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Thói quen cá nhân đã ghi nhớ:',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                ),
                const SizedBox(height: 8),
                if (learnedMap.isEmpty)
                  const Text(
                    'Chưa có thói quen riêng. Hãy thêm giao dịch hoặc dạy từ khóa mới bên dưới!',
                    style: TextStyle(fontSize: 12.5, color: Colors.grey),
                  )
                else
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 150),
                    child: SingleChildScrollView(
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: learnedMap.entries.map((e) {
                          return Chip(
                            backgroundColor: AppPalette.primarySoft,
                            label: Text(
                              '"${e.key}" → ${e.value}',
                              style: const TextStyle(
                                  fontSize: 12, fontWeight: FontWeight.w600),
                            ),
                            visualDensity: VisualDensity.compact,
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                const Divider(height: 24),
                const Text(
                  'Dạy nhanh quy tắc mới cho Mochi:',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: keywordCtrl,
                  decoration: const InputDecoration(
                    hintText: 'Từ khóa / Quán quen (vd: Highlands, Grab...)',
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<int>(
                  value: selectedGroupId,
                  decoration:
                      const InputDecoration(labelText: 'Gán vào danh mục'),
                  items: groups
                      .map((g) => DropdownMenuItem(
                            value: g.id,
                            child: Text(g.name ?? ''),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setSheetState(() => selectedGroupId = v);
                  },
                ),
                const SizedBox(height: 14),
                ElevatedButton(
                  onPressed: () async {
                    final kw = keywordCtrl.text.trim();
                    if (kw.isEmpty) return;
                    final wallets = context.read<WalletModelProxy>().getAll();
                    // Lưu 1 bản ghi huấn luyện 0đ (không tính vào báo cáo) để Layer 1 Naive Bayes học vĩnh viễn!
                    await txProxy.add(
                      TransactionModel(
                        const Uuid().v4(),
                        title: 'AI Memory Rule',
                        amount: 0,
                        unit: CurrencyProvider.currentCurrency,
                        type: 'expense',
                        date: DateTime.now().toIso8601String(),
                        note: kw,
                        addToReport: false,
                        walletId: wallets.isNotEmpty ? wallets.first.id : 1,
                        groupId: selectedGroupId,
                        categorySource: CategorySource.userManual,
                      ),
                    );
                    if (ctx.mounted) Navigator.pop(ctx);
                    if (mounted) {
                      final grpName =
                          groupProxy.getById(selectedGroupId).name ?? '';
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          backgroundColor: AppPalette.income,
                          content: Text(
                            '🧠 Mochi đã nhớ: "$kw" sẽ luôn thuộc danh mục "$grpName"!',
                          ),
                        ),
                      );
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppPalette.fabSlate,
                    foregroundColor: Colors.white,
                    shape: const StadiumBorder(),
                  ),
                  child: const Text('Lưu vào Bộ nhớ AI'),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final wallets = context.watch<WalletModelProxy>().getAll();
    final personaProv = context.watch<AiPersonaProvider>();

    final activeWallet = wallets.isNotEmpty
        ? wallets.firstWhere(
            (w) => w.id == _activeWalletId,
            orElse: () => wallets.first,
          )
        : WalletModel(1, name: 'Chi Tiêu Hàng Ngày', currency: 'VND');

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        centerTitle: true,
        title: PopupMenuButton<int>(
          onSelected: (id) => setState(() => _activeWalletId = id),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          itemBuilder: (_) => wallets
              .map(
                (w) => PopupMenuItem<int>(
                  value: w.id,
                  child: Text(
                    '👛 ${Utils.translateWalletName(context, w.name)} (${Utils.currencyFormat(w.balance ?? 0)})',
                  ),
                ),
              )
              .toList(),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              color: isDark ? AppPalette.darkCard : AppPalette.primarySoft,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: isDark ? AppPalette.darkBorder : AppPalette.mintBorder,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.account_balance_wallet_rounded,
                  size: 15,
                  color: AppPalette.primaryDark,
                ),
                const SizedBox(width: 6),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 160),
                  child: Text(
                    Utils.translateWalletName(context, activeWallet.name),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: AppPalette.primaryDark,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                const Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 16,
                  color: AppPalette.primaryDark,
                ),
              ],
            ),
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Bộ nhớ AI',
            onPressed: _showAiMemorySheet,
            icon: const Icon(Icons.psychology_outlined,
                color: AppPalette.primaryDark),
          ),
        ],
      ),
      body: Column(
        children: [
          // Persona status pill
          Padding(
            padding: const EdgeInsets.only(top: 2, bottom: 6),
            child: GestureDetector(
              onTap: () {
                final values = AiPersona.values;
                final next = values[
                    (values.indexOf(personaProv.persona) + 1) % values.length];
                personaProv.setPersona(next);
              },
              child: Text(
                '${personaProv.meta.badgeEmoji} ${personaProv.meta.titleVi} • Chạm để đổi tính cách',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: isDark
                      ? AppPalette.textSecondaryDark
                      : AppPalette.textSecondaryLight,
                ),
              ),
            ),
          ),

          // Chat stream
          Expanded(
            child: ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.only(top: 8, bottom: 16),
              itemCount: _messages.length + (_isTyping ? 1 : 0),
              itemBuilder: (context, index) {
                if (index == _messages.length && _isTyping) {
                  return ChatMessageWidget(
                    message:
                        ChatMessage(text: '', isUser: false, isTyping: true),
                  );
                }

                final item = _messages[index];
                if (item is ChatMessage) {
                  return ChatMessageWidget(message: item);
                } else if (item is Map &&
                    item['type'] == 'transaction_preview') {
                  final tx = item['transaction'] as TransactionModel;
                  final grp = item['group'] as GroupModel;
                  return TransactionPreviewWidget(
                    transaction: tx,
                    group: grp,
                    onTransferTap: _showFundTransferSheet,
                    onRecurringTap: () => _showRecurringSheet(
                      initialTitle: tx.note ?? grp.name,
                      initialAmount: tx.amount,
                    ),
                  );
                }
                return const SizedBox.shrink();
              },
            ),
          ),

          // Quick Action Chips Strip (ref_32)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
            child: Row(
              children: [
                _buildQuickActionChip(
                  icon: Icons.swap_horiz_rounded,
                  label: 'Di chuyển quỹ',
                  onTap: _showFundTransferSheet,
                  isDark: isDark,
                ),
                const SizedBox(width: 8),
                _buildQuickActionChip(
                  icon: Icons.event_repeat_rounded,
                  label: 'Giao dịch định kỳ',
                  onTap: _showRecurringSheet,
                  isDark: isDark,
                ),
                const SizedBox(width: 8),
                _buildQuickActionChip(
                  icon: Icons.psychology_outlined,
                  label: 'Bộ nhớ AI',
                  onTap: _showAiMemorySheet,
                  isDark: isDark,
                ),
                const SizedBox(width: 8),
                _buildQuickActionChip(
                  icon: Icons.edit_note_rounded,
                  label: 'Nhập thủ công',
                  onTap: () => ShowTransactionPage(context),
                  isDark: isDark,
                ),
              ],
            ),
          ),

          // Multimodal Input Bar: Text + Mic + Live QR/OCR Camera (ref_32)
          Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
            decoration: BoxDecoration(
              color: isDark ? AppPalette.darkCard : Colors.white,
              border: Border(
                top: BorderSide(
                  color: isDark ? AppPalette.darkBorder : AppPalette.lightBorder,
                ),
              ),
            ),
            child: SafeArea(
              top: false,
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _textController,
                      onSubmitted: _handleSubmitted,
                      decoration: InputDecoration(
                        hintText: s.get('chatbot_hint') ??
                            'bữa tối 100k, mua sắm 400k...',
                        hintStyle: TextStyle(
                          color: Colors.grey.shade400,
                          fontSize: 14,
                        ),
                        fillColor: isDark
                            ? AppPalette.darkBg
                            : const Color(0xFFF7FAF9),
                        filled: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 12,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(28),
                          borderSide: BorderSide(
                            color: isDark
                                ? AppPalette.darkBorder
                                : AppPalette.lightBorder,
                          ),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(28),
                          borderSide: BorderSide(
                            color: isDark
                                ? AppPalette.darkBorder
                                : AppPalette.lightBorder,
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(28),
                          borderSide: const BorderSide(
                            color: AppPalette.primary,
                            width: 1.5,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),

                  // Circular Voice Button (🎤)
                  Container(
                    decoration: BoxDecoration(
                      color: _isListening
                          ? AppPalette.expense
                          : const Color(0xFF232B35),
                      shape: BoxShape.circle,
                    ),
                    child: IconButton(
                      tooltip: 'Nhập bằng giọng nói',
                      icon: Icon(
                        _isListening ? Icons.mic_rounded : Icons.mic_none_rounded,
                        color: Colors.white,
                        size: 21,
                      ),
                      onPressed: _toggleListening,
                    ),
                  ),
                  const SizedBox(width: 6),

                  // Circular Live QR/OCR Camera Button (📷) or Send (➤) when text typed!
                  Container(
                    decoration: BoxDecoration(
                      color: _hasTypedText
                          ? AppPalette.primary
                          : const Color(0xFF232B35),
                      shape: BoxShape.circle,
                    ),
                    child: IconButton(
                      tooltip: _hasTypedText
                          ? 'Gửi tin nhắn'
                          : 'Quét Live VietQR & Hóa đơn OCR',
                      icon: Icon(
                        _hasTypedText
                            ? Icons.arrow_upward_rounded
                            : Icons.camera_alt_outlined,
                        color: Colors.white,
                        size: 21,
                      ),
                      onPressed: _hasTypedText
                          ? () => _handleSubmitted(_textController.text)
                          : _openLiveQrAndReceiptScanner,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickActionChip({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    required bool isDark,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: isDark ? AppPalette.darkCard : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isDark ? AppPalette.darkBorder : AppPalette.mintBorder,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: AppPalette.primaryDark),
            const SizedBox(width: 5),
            Text(
              label,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
