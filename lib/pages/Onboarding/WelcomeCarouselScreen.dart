import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../utils/ai_persona_provider.dart';
import '../../utils/theme_provider.dart';
import '../../widgets/AiMascotWidget.dart';
import '../LoginScreen.dart';

class WelcomeCarouselScreen extends StatefulWidget {
  static const String routeName = '/welcome';
  final bool replayMode;

  const WelcomeCarouselScreen({super.key, this.replayMode = false});

  @override
  State<WelcomeCarouselScreen> createState() => _WelcomeCarouselScreenState();
}

class _WelcomeCarouselScreenState extends State<WelcomeCarouselScreen> {
  final PageController _pageController = PageController();
  int _currentPage = 0;

  static const List<_OnboardingSlideData> _slides = [
    _OnboardingSlideData(
      title: 'Tiền Biến Mất Trước Khi Bạn Kịp Nhận Ra?',
      subtitle:
          'Lương vừa về đầu tháng mà giữa tháng đã vơi một nửa vì hàng chục khoản chi lặt vặt khó nhớ tên.',
      persona: AiPersona.strictMom,
      previewType: _SlidePreviewType.mysteryCoins,
    ),
    _OnboardingSlideData(
      title: 'Kiểm Soát Dòng Tiền Ngay Hôm Nay',
      subtitle:
          'Theo dõi Thay đổi ròng, nhiều ví riêng biệt và hạn mức ngân sách trực quan chỉ trong một ánh nhìn.',
      persona: AiPersona.cheerleader,
      previewType: _SlidePreviewType.netChangeCard,
    ),
    _OnboardingSlideData(
      title: 'Thêm Chi Tiêu Tự Nhiên Như Nhắn Tin',
      subtitle:
          'Chỉ cần gõ hoặc nói "tối qua ăn tối 250k, mua sắm 400k" — Mochi tự bóc tách và phân loại ngay tức thì.',
      persona: AiPersona.strictMom,
      previewType: _SlidePreviewType.chatBubble,
    ),
    _OnboardingSlideData(
      title: 'Quét Mã VietQR & Hóa Đơn Tức Thì',
      subtitle:
          'Đưa camera vào mã QR hoặc biên lai giấy: tự động bắt VietQR EMVCo, đọc OCR không gian 2D và gán danh mục ML.',
      persona: AiPersona.wiseAdvisor,
      previewType: _SlidePreviewType.qrReceiptCard,
    ),
    _OnboardingSlideData(
      title: 'Nhận Phân Tích & Dự Báo Thông Minh',
      subtitle:
          'Mô hình Học máy 3 tầng kết hợp dự báo OLS + EWMA và Đảo tiết kiệm giúp bạn tiết kiệm gấp 2,5 lần sau 90 ngày.',
      persona: AiPersona.wiseAdvisor,
      previewType: _SlidePreviewType.smartInsight,
    ),
  ];

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _finishWelcome() async {
    await context.read<AiPersonaProvider>().markWelcomeSeen();
    if (!mounted) return;
    if (widget.replayMode) {
      Navigator.pop(context);
    } else {
      Navigator.pushReplacementNamed(context, LoginScreen.routeName);
    }
  }

  void _nextSlide() {
    if (_currentPage < _slides.length - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
    } else {
      _finishWelcome();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? AppPalette.darkBg : Colors.white,
      body: Container(
        decoration: BoxDecoration(
          gradient: isDark
              ? null
              : const LinearGradient(
                  colors: [Color(0xFFECFAFB), Color(0xFFFFFFFF), Color(0xFFF7FAF9)],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              // Top bar with Skip
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AppPalette.primary.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: const Text(
                            'Mochi AI',
                            style: TextStyle(
                              color: AppPalette.primaryDark,
                              fontWeight: FontWeight.w800,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                    TextButton(
                      onPressed: _finishWelcome,
                      child: Text(
                        widget.replayMode ? 'Đóng' : 'Bỏ qua',
                        style: TextStyle(
                          color: isDark
                              ? AppPalette.textSecondaryDark
                              : AppPalette.textSecondaryLight,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Slides
              Expanded(
                child: PageView.builder(
                  controller: _pageController,
                  itemCount: _slides.length,
                  onPageChanged: (idx) => setState(() => _currentPage = idx),
                  itemBuilder: (context, index) {
                    final slide = _slides[index];
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          AiMascotWidget(
                            persona: slide.persona,
                            size: 118,
                          ),
                          const SizedBox(height: 18),
                          _buildVisualPreview(slide.previewType, isDark),
                          const SizedBox(height: 26),
                          Text(
                            slide.title,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 23,
                              fontWeight: FontWeight.w800,
                              height: 1.25,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            slide.subtitle,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 14.5,
                              height: 1.48,
                              color: isDark
                                  ? AppPalette.textSecondaryDark
                                  : AppPalette.textSecondaryLight,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),

              // Dots + Primary CTA Pill
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List.generate(_slides.length, (idx) {
                        final active = idx == _currentPage;
                        return AnimatedContainer(
                          duration: const Duration(milliseconds: 240),
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          width: active ? 26 : 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: active
                                ? AppPalette.primary
                                : AppPalette.primary.withValues(alpha: 0.25),
                            borderRadius: BorderRadius.circular(10),
                          ),
                        );
                      }),
                    ),
                    const SizedBox(height: 22),
                    SizedBox(
                      width: double.infinity,
                      height: 54,
                      child: ElevatedButton(
                        onPressed: _nextSlide,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppPalette.primary,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(28),
                          ),
                        ),
                        child: Text(
                          _currentPage == _slides.length - 1
                              ? 'Bắt đầu ngay'
                              : 'Tiếp tục',
                          style: const TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildVisualPreview(_SlidePreviewType type, bool isDark) {
    final cardBg = isDark ? AppPalette.darkCard : Colors.white;
    final borderCol = isDark ? AppPalette.darkBorder : AppPalette.mintBorder;

    switch (type) {
      case _SlidePreviewType.mysteryCoins:
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: borderCol),
            boxShadow: isDark
                ? const []
                : [
                    BoxShadow(
                      color: AppPalette.primary.withValues(alpha: 0.08),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
          ),
          child: const Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _MiniFloatingTag(emoji: '🧋', label: '-55k', color: AppPalette.expense),
              _MiniFloatingTag(emoji: '🛒', label: '-320k', color: AppPalette.expense),
              _MiniFloatingTag(emoji: '🚕', label: '-85k', color: AppPalette.expense),
              _MiniFloatingTag(emoji: '❓', label: 'Ủa đâu hết?', color: AppPalette.warning),
            ],
          ),
        );

      case _SlidePreviewType.netChangeCard:
        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: isDark
                ? null
                : const LinearGradient(
                    colors: [Color(0xFFECFAFB), Color(0xFFDDF4F6)],
                  ),
            color: isDark ? AppPalette.darkCard : null,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: borderCol),
          ),
          child: Column(
            children: [
              const Text(
                'Thay đổi ròng tháng này',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              const Text(
                '+4.850.000 đ',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: AppPalette.income,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Column(
                        children: [
                          Text('Chi phí ▼',
                              style: TextStyle(
                                  fontSize: 11.5, color: AppPalette.expense)),
                          SizedBox(height: 2),
                          Text('3.150.000 đ',
                              style: TextStyle(
                                  fontWeight: FontWeight.w700, fontSize: 13)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Column(
                        children: [
                          Text('Thu nhập ▲',
                              style: TextStyle(
                                  fontSize: 11.5, color: AppPalette.income)),
                          SizedBox(height: 2),
                          Text('8.000.000 đ',
                              style: TextStyle(
                                  fontWeight: FontWeight.w700, fontSize: 13)),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );

      case _SlidePreviewType.chatBubble:
        return Column(
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                decoration: const BoxDecoration(
                  color: AppPalette.primary,
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(18),
                    topRight: Radius.circular(18),
                    bottomLeft: Radius.circular(18),
                    bottomRight: Radius.circular(4),
                  ),
                ),
                child: const Text(
                  'tối qua ăn tối 250k 🍜',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    fontSize: 13.5,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: borderCol),
              ),
              child: const Row(
                children: [
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: AppPalette.primarySoft,
                    child: Icon(Icons.restaurant_rounded,
                        color: AppPalette.expense, size: 19),
                  ),
                  SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Đã ghi nhận • Ăn uống',
                            style: TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 13)),
                        Text('Ăn tối • Ví Chi Tiêu Hàng Ngày',
                            style:
                                TextStyle(fontSize: 11.5, color: Colors.grey)),
                      ],
                    ),
                  ),
                  Text(
                    '-250.000 đ',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: AppPalette.expense,
                    ),
                  ),
                ],
              ),
            ),
          ],
        );

      case _SlidePreviewType.qrReceiptCard:
        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: borderCol),
          ),
          child: const Column(
            children: [
              Row(
                children: [
                  Icon(Icons.qr_code_scanner_rounded,
                      color: AppPalette.primaryDark, size: 22),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Tự động bắt VietQR + Bóc tách OCR',
                      style:
                          TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                    ),
                  ),
                  Chip(
                    label: Text('CRC-16 ✓', style: TextStyle(fontSize: 10.5)),
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                  ),
                ],
              ),
              Divider(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Nhà hàng Cơm Gà • SHB',
                      style: TextStyle(fontSize: 12.5)),
                  Text('130.000 đ',
                      style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: AppPalette.primaryDark)),
                ],
              ),
            ],
          ),
        );

      case _SlidePreviewType.smartInsight:
        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: borderCol),
          ),
          child: const Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: Color(0xFFFEF3C7),
                child: Text('🏝️', style: TextStyle(fontSize: 20)),
              ),
              SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Chuỗi 14 ngày 🔥 • Mở khóa Hồ Nước!',
                      style:
                          TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'Dự báo ML cuối tháng tiết kiệm thêm 1.450.000 đ so với tháng trước.',
                      style: TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
    }
  }
}

enum _SlidePreviewType {
  mysteryCoins,
  netChangeCard,
  chatBubble,
  qrReceiptCard,
  smartInsight,
}

class _OnboardingSlideData {
  final String title;
  final String subtitle;
  final AiPersona persona;
  final _SlidePreviewType previewType;

  const _OnboardingSlideData({
    required this.title,
    required this.subtitle,
    required this.persona,
    required this.previewType,
  });
}

class _MiniFloatingTag extends StatelessWidget {
  final String emoji;
  final String label;
  final Color color;

  const _MiniFloatingTag({
    required this.emoji,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(emoji, style: const TextStyle(fontSize: 24)),
        const SizedBox(height: 4),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ),
      ],
    );
  }
}
