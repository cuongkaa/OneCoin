import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../model/TransactionModel.dart';
import '../../services/StreakGamificationService.dart';
import '../../utils/Utils.dart';
import '../../utils/theme_provider.dart';
import 'MilestonesScreen.dart';

class _IslandSpriteSpec {
  final String itemId;
  final String fullAssetPath;
  final String baseAssetPath;
  final Offset center; // Tọa độ cố định tuyệt đối trên khung 1080 x 1480
  final double width;
  final Offset patrolOffset;
  final double patrolRadiusX;
  final double patrolRadiusY;

  const _IslandSpriteSpec({
    required this.itemId,
    required this.fullAssetPath,
    this.baseAssetPath = 'assets/images/islands/island_base_grass.png',
    required this.center,
    required this.width,
    this.patrolOffset = const Offset(0, -14),
    this.patrolRadiusX = 52,
    this.patrolRadiusY = 24,
  });
}

class SavingsIslandScreen extends StatefulWidget {
  const SavingsIslandScreen({super.key});

  @override
  State<SavingsIslandScreen> createState() => _SavingsIslandScreenState();
}

class _SavingsIslandScreenState extends State<SavingsIslandScreen>
    with TickerProviderStateMixin {
  static const Size _sceneSize = Size(1080, 1480);

  // 8 Hòn đảo ĐƯỢC CỐ ĐỊNH VỊ TRÍ TUYỆT ĐỐI (không kéo lệch tay), vẫn dập dềnh sóng nước mượt mà!
  static const List<_IslandSpriteSpec> _islands = [
    // 0: Đảo Đồng Cỏ & Hoa Anh Đào
    _IslandSpriteSpec(
      itemId: 'meadow_flowers',
      fullAssetPath: 'assets/images/islands/island_01_meadow.png',
      center: Offset(540, 805),
      width: 336,
      patrolOffset: Offset(-8, -18),
      patrolRadiusX: 62,
      patrolRadiusY: 28,
    ),
    // 1: Đảo Rừng Thông
    _IslandSpriteSpec(
      itemId: 'oak_trees',
      fullAssetPath: 'assets/images/islands/island_02_pine.png',
      center: Offset(846, 945),
      width: 258,
      patrolOffset: Offset(0, -10),
      patrolRadiusX: 46,
      patrolRadiusY: 21,
    ),
    // 2: Đảo Lửa Trại
    _IslandSpriteSpec(
      itemId: 'cozy_tent',
      fullAssetPath: 'assets/images/islands/island_03_camp.png',
      center: Offset(234, 945),
      width: 258,
      patrolOffset: Offset(0, -8),
      patrolRadiusX: 46,
      patrolRadiusY: 21,
    ),
    // 3: Đảo Hồ Sen Pha Lê
    _IslandSpriteSpec(
      itemId: 'pond_bridge',
      fullAssetPath: 'assets/images/islands/island_04_pond.png',
      center: Offset(862, 685),
      width: 262,
      patrolOffset: Offset(0, -12),
      patrolRadiusX: 52,
      patrolRadiusY: 24,
    ),
    // 4: Đảo Biệt Thự Ngói Đỏ
    _IslandSpriteSpec(
      itemId: 'red_roof_house',
      fullAssetPath: 'assets/images/islands/island_05_cottage.png',
      center: Offset(222, 682),
      width: 260,
      patrolOffset: Offset(-10, 4),
      patrolRadiusX: 46,
      patrolRadiusY: 21,
    ),
    // 5: Đảo Cối Xay Gió Hoa Vàng
    _IslandSpriteSpec(
      itemId: 'windmill',
      fullAssetPath: 'assets/images/islands/island_06_windmill.png',
      center: Offset(795, 468),
      width: 256,
      patrolOffset: Offset(0, 6),
      patrolRadiusX: 46,
      patrolRadiusY: 21,
    ),
    // 6: Đảo Hải Đăng & Cầu Vồng
    _IslandSpriteSpec(
      itemId: 'lighthouse_rainbow',
      fullAssetPath: 'assets/images/islands/island_07_lighthouse.png',
      center: Offset(295, 468),
      width: 254,
      patrolOffset: Offset(4, 8),
      patrolRadiusX: 45,
      patrolRadiusY: 20,
    ),
    // 7: Ốc Đảo Kim Tự Tháp Vàng ★ Siêu Hiếm
    _IslandSpriteSpec(
      itemId: 'golden_castle',
      fullAssetPath: 'assets/images/islands/island_08_pyramids.png',
      baseAssetPath: 'assets/images/islands/island_base_sand.png',
      center: Offset(545, 355),
      width: 272,
      patrolOffset: Offset(0, 8),
      patrolRadiusX: 50,
      patrolRadiusY: 23,
    ),
  ];

  static const ColorFilter _lockedSilhouetteFilter = ColorFilter.matrix(<double>[
    0.11, 0.11, 0.11, 0, 14,
    0.14, 0.17, 0.18, 0, 28,
    0.19, 0.23, 0.29, 0, 48,
    0,    0,    0,    0.92, 0,
  ]);

  late final AnimationController _ambientController;
  late final AnimationController _mochiJumpController;
  late final AnimationController _buildBurstController;
  late final AnimationController _cameraController;

  Matrix4 _currentMatrix = Matrix4.identity();
  Animation<Matrix4>? _cameraAnim;
  final ScrollController _cardsScrollController = ScrollController();

  int _selectedIslandIndex = 0;
  int? _zoomedIslandIndex; // null = Toàn cảnh 8 Đảo cố định; != null = Đang phóng to đảo đó ra giữa màn hình!
  int _lastMochiIslandIndex = 0;
  int _jumpFromIslandIndex = 0;
  int _jumpToIslandIndex = 0;
  int? _burstIslandIndex;
  int _lastObservedSerial = 0;

  Size _viewportSize = Size.zero;
  bool _didInitCamera = false;

  @override
  void initState() {
    super.initState();
    _ambientController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 7200),
    )..repeat();

    _mochiJumpController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
      value: 1.0,
    );

    _buildBurstController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
      value: 1.0,
    );

    _cameraController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    )..addListener(() {
        if (_cameraAnim != null) {
          setState(() {
            _currentMatrix = _cameraAnim!.value;
          });
        }
      });
  }

  @override
  void dispose() {
    _ambientController.dispose();
    _mochiJumpController.dispose();
    _buildBurstController.dispose();
    _cameraController.dispose();
    _cardsScrollController.dispose();
    super.dispose();
  }

  /// Ma trận Toàn cảnh 8 Đảo cố định ngay ngắn giữa màn hình
  Matrix4 _overviewMatrix() {
    final vw = _viewportSize.width > 0 ? _viewportSize.width : 392.0;
    final vh = _viewportSize.height > 0 ? _viewportSize.height : 740.0;

    const topSafe = 108.0;
    const bottomSafe = 238.0;
    final usableH = math.max(240.0, vh - topSafe - bottomSafe);

    final scaleX = vw / _sceneSize.width;
    final scaleY = usableH / 880.0;
    final scale = math.min(scaleX, scaleY).clamp(0.26, 1.15);

    final tx = (vw - _sceneSize.width * scale) / 2.0;
    final visibleCenterY = topSafe + usableH * 0.50;
    const sceneMidY = 665.0;
    final ty = visibleCenterY - (sceneMidY * scale);

    return Matrix4.identity()
      ..translate(tx, ty)
      ..scale(scale);
  }

  /// Ma trận Phóng to 1 Đảo bất kỳ ra CHÍNH GIỮA màn hình!
  Matrix4 _zoomSingleIslandMatrix(int index) {
    final vw = _viewportSize.width > 0 ? _viewportSize.width : 392.0;
    final vh = _viewportSize.height > 0 ? _viewportSize.height : 740.0;

    const topSafe = 104.0;
    const bottomSafe = 234.0;
    final usableH = math.max(240.0, vh - topSafe - bottomSafe);
    final visibleCenterY = topSafe + usableH * 0.50;

    final spec = _islands[index];
    // Phóng lớn để đảo chiếm ~74% chiều ngang màn hình (cực kỳ rõ nét từng vật phẩm!)
    final zoomScale = ((vw * 0.74) / spec.width).clamp(0.75, 1.45);
    final tx = (vw / 2.0) - (spec.center.dx * zoomScale);
    final ty = visibleCenterY - ((spec.center.dy - 12.0) * zoomScale);

    return Matrix4.identity()
      ..translate(tx, ty)
      ..scale(zoomScale);
  }

  void _animateCameraTo(Matrix4 target) {
    _cameraAnim = Matrix4Tween(
      begin: _currentMatrix,
      end: target,
    ).animate(
      CurvedAnimation(parent: _cameraController, curve: Curves.easeOutCubic),
    );
    _cameraController.forward(from: 0);
  }

  /// Chạm vào 1 đảo:
  /// - Nếu đảo ĐÃ MỞ KHÓA: Phóng to đảo đó ra chính giữa màn hình! (Nếu đang phóng to chính nó rồi thì thu về toàn cảnh)
  /// - Nếu đảo CHƯA MỞ KHÓA: Giữ khung toàn cảnh, chỉ chọn thẻ bên dưới để báo mốc tiền cần đạt!
  void _onTapIsland(int index, {required bool isUnlocked, bool scrollCard = true}) {
    if (index < 0 || index >= _islands.length) return;
    HapticFeedback.selectionClick();

    setState(() {
      _selectedIslandIndex = index;
      if (isUnlocked) {
        if (_zoomedIslandIndex == index) {
          _zoomedIslandIndex = null;
          _animateCameraTo(_overviewMatrix());
        } else {
          _zoomedIslandIndex = index;
          _animateCameraTo(_zoomSingleIslandMatrix(index));
        }
      } else {
        _zoomedIslandIndex = null;
        _animateCameraTo(_overviewMatrix());
      }
    });

    if (scrollCard && _cardsScrollController.hasClients) {
      final offset = (index * 176.0 - 36.0).clamp(
        0.0,
        _cardsScrollController.position.maxScrollExtent,
      );
      _cardsScrollController.animateTo(
        offset,
        duration: const Duration(milliseconds: 340),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _zoomOutToOverview() {
    HapticFeedback.lightImpact();
    setState(() => _zoomedIslandIndex = null);
    _animateCameraTo(_overviewMatrix());
  }

  void _triggerMochiIslandMigration(int fromIdx, int toIdx) {
    _jumpFromIslandIndex = fromIdx;
    _jumpToIslandIndex = toIdx;
    _lastMochiIslandIndex = toIdx;
    _selectedIslandIndex = toIdx;
    // Khi Mochi nhảy sang đảo mới, thu góc máy toàn cảnh để thấy rõ đường bay cầu vồng qua biển!
    _zoomedIslandIndex = null;
    _animateCameraTo(_overviewMatrix());

    HapticFeedback.mediumImpact();
    _mochiJumpController.forward(from: 0.0);

    if (_cardsScrollController.hasClients) {
      final offset = (toIdx * 176.0 - 36.0).clamp(
        0.0,
        _cardsScrollController.position.maxScrollExtent,
      );
      _cardsScrollController.animateTo(
        offset,
        duration: const Duration(milliseconds: 380),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _triggerBuildBurstOnIsland(int islandIdx, {required bool migrated}) {
    setState(() {
      _burstIslandIndex = islandIdx;
      _selectedIslandIndex = islandIdx;
      // Nếu đang xây thêm vật phẩm thứ 2 hoặc thứ 3 trên cùng 1 đảo -> Phóng to đảo đó ra giữa màn hình để thấy rõ vật phẩm mới mọc lên!
      if (!migrated) {
        _zoomedIslandIndex = islandIdx;
        _animateCameraTo(_zoomSingleIslandMatrix(islandIdx));
      }
    });
    HapticFeedback.mediumImpact();
    _buildBurstController.forward(from: 0.0);
  }

  String _shortVnd(double vnd) {
    if (vnd <= 0) return '0đ';
    if (vnd >= 1000000) {
      final tr = vnd / 1000000.0;
      return tr == tr.roundToDouble()
          ? '${tr.toInt()}tr'
          : '${tr.toStringAsFixed(1)}tr';
    }
    return '${(vnd / 1000).round()}k';
  }

  void _showGuideDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Row(
          children: [
            Text('🏝️ ', style: TextStyle(fontSize: 22)),
            Expanded(
              child: Text(
                'Cơ chế Xây Đảo & Phóng To',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17.5),
              ),
            ),
          ],
        ),
        content: const Text(
          '• 8 Hòn đảo được neo cố định ngay ngắn trên biển, không bị xô lệch khi chạm.\n\n'
          '• Chạm 1 lần vào bất kỳ đảo nào đã mở khóa để PHÓNG TO đảo đó ra chính giữa màn hình (chạm lần nữa hoặc bấm nút Thu nhỏ để về toàn cảnh).\n\n'
          '• Mỗi đảo gồm 3 bậc xây dựng (1/3 → 2/3 → 3/3): từ đảo cỏ trống mọc dần từng vật phẩm cho tới khi hoàn thành đại công trình!',
          style: TextStyle(fontSize: 13.5, height: 1.45),
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppPalette.primary,
              foregroundColor: Colors.white,
              shape: const StadiumBorder(),
            ),
            child: const Text('Tuyệt vời!'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final txList = context.watch<TransactionModelProxy>().getAll();
    final streakService = context.watch<StreakGamificationService>();
    final stats = StreakGamificationService.computeFromTransactions(txList);

    final catalog = StreakGamificationService.islandCatalog;
    final effectiveExpense = streakService.effectiveExpenseVnd(stats);
    final nextStage = streakService.nextStageToUnlock(stats);

    final stageCounts = List<int>.generate(
      catalog.length,
      (i) => streakService.unlockedStageCountForIsland(i, stats),
    );
    final unlockedIslandCount = stageCounts.where((c) => c > 0).length;
    final totalBuiltItems = stageCounts.fold<int>(0, (s, c) => s + c);

    final targetMochiIdx = streakService.activeMochiIslandIndex(stats);
    final didMigrate = targetMochiIdx != _lastMochiIslandIndex;

    if (didMigrate) {
      final prevIdx = _lastMochiIslandIndex;
      _lastMochiIslandIndex = targetMochiIdx;
      _lastObservedSerial = streakService.upgradeEventSerial;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _triggerMochiIslandMigration(prevIdx, targetMochiIdx);
          _buildBurstController.forward(from: 0.0);
          setState(() => _burstIslandIndex = targetMochiIdx);
        }
      });
    } else if (streakService.upgradeEventSerial != _lastObservedSerial) {
      _lastObservedSerial = streakService.upgradeEventSerial;
      final upgradedIdx = streakService.lastUpgradedIslandIndex;
      if (upgradedIdx != null && !streakService.previewAllIslandItems) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _triggerBuildBurstOnIsland(upgradedIdx, migrated: false);
          }
        });
      }
    }

    final selectedMeta = catalog[_selectedIslandIndex];
    final selectedStagesBuilt = stageCounts[_selectedIslandIndex];
    final selectedUnlocked = selectedStagesBuilt > 0;

    return Scaffold(
      backgroundColor: const Color(0xFF1F78AD),
      body: Column(
        children: [
          // ── 1. HEADER BAR KÈM BÉ MOCHI MẦM CÂY LẤP LÓ ──
          _buildMochiSproutHeader(
            context: context,
            streakDays: stats.currentStreak,
            isDark: isDark,
          ),

          // ── 2. KHUNG ĐẠI DƯƠNG CỐ ĐỊNH VỊ TRÍ (KHÔNG BỊ KÉO LỆCH TAY!) ──
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final newSize =
                    Size(constraints.maxWidth, constraints.maxHeight);
                if ((!_didInitCamera ||
                        (newSize.height - _viewportSize.height).abs() > 20) &&
                    newSize.width > 0) {
                  _viewportSize = newSize;
                  _didInitCamera = true;
                  _currentMatrix = _zoomedIslandIndex != null
                      ? _zoomSingleIslandMatrix(_zoomedIslandIndex!)
                      : _overviewMatrix();
                } else {
                  _viewportSize = newSize;
                }

                return Stack(
                  fit: StackFit.expand,
                  children: [
                    // 2A. Nền đại dương Ghibli phủ kín 100% màn hình; chạm ra ngoài mặt biển khi đang phóng to sẽ thu nhỏ về Toàn cảnh!
                    Positioned.fill(
                      child: GestureDetector(
                        onTap: _zoomedIslandIndex != null
                            ? _zoomOutToOverview
                            : null,
                        child: Image.asset(
                          'assets/images/islands/ocean_backdrop.jpg',
                          fit: BoxFit.cover,
                          alignment: const Alignment(0, -0.15),
                          filterQuality: FilterQuality.medium,
                        ),
                      ),
                    ),

                    // 2B. KHUNG 8 ĐẢO CỐ ĐỊNH + CHUYỂN ĐỘNG CAMERA PHÓNG TO MƯỢT MÀ (KHÔNG DÙNG InteractiveViewer KÉO LỆCH!)
                    Positioned.fill(
                      child: ClipRect(
                        child: OverflowBox(
                          alignment: Alignment.topLeft,
                          minWidth: 0,
                          minHeight: 0,
                          maxWidth: double.infinity,
                          maxHeight: double.infinity,
                          child: Transform(
                            transform: _currentMatrix,
                            alignment: Alignment.topLeft,
                            child: RepaintBoundary(
                              child: SizedBox(
                                width: _sceneSize.width,
                                height: _sceneSize.height,
                                child: AnimatedBuilder(
                                  animation: Listenable.merge([
                                    _ambientController,
                                    _mochiJumpController,
                                    _buildBurstController,
                                  ]),
                                  builder: (context, _) {
                                    final phase = _ambientController.value;
                                    return Stack(
                                      clipBehavior: Clip.none,
                                      children: [
                                        // Vùng nước trống quanh đảo để chạm thu nhỏ khi đang zoom
                                        if (_zoomedIslandIndex != null)
                                          Positioned.fill(
                                            child: GestureDetector(
                                              behavior:
                                                  HitTestBehavior.translucent,
                                              onTap: _zoomOutToOverview,
                                              child: const SizedBox.expand(),
                                            ),
                                          ),

                                        // Sóng bọt biển, Hải âu, Cầu vồng & Thuyền buồm
                                        Positioned.fill(
                                          child: IgnorePointer(
                                            child: CustomPaint(
                                              painter:
                                                  _ArchipelagoUnderlayPainter(
                                                islands: _islands,
                                                stageCounts: stageCounts,
                                                selectedIndex:
                                                    _selectedIslandIndex,
                                                activeMochiIndex:
                                                    targetMochiIdx,
                                                phase: phase,
                                              ),
                                            ),
                                          ),
                                        ),

                                        // 8 Hòn đảo 3D xây dựng trực quan từng bậc 1/3 -> 2/3 -> 3/3
                                        ..._buildSortedIslandWidgets(
                                          catalog: catalog,
                                          stageCounts: stageCounts,
                                          phase: phase,
                                        ),

                                        // Nhân vật Mochi chạy nhảy liên tục + Pháo sáng nâng cấp vật phẩm mới!
                                        Positioned.fill(
                                          child: IgnorePointer(
                                            child: CustomPaint(
                                              painter: _LivingMochiAndFxPainter(
                                                islands: _islands,
                                                stageCounts: stageCounts,
                                                activeMochiIndex:
                                                    targetMochiIdx,
                                                jumpFromIndex:
                                                    _jumpFromIslandIndex,
                                                jumpToIndex: _jumpToIslandIndex,
                                                migrationProgress:
                                                    _mochiJumpController.value,
                                                burstIslandIndex:
                                                    _burstIslandIndex,
                                                burstProgress:
                                                    _buildBurstController.value,
                                                phase: phase,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    );
                                  },
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),

                    // 2C. Viền lá xanh & hoa cúc 4 góc màn hình
                    const Positioned.fill(
                      child: IgnorePointer(
                        child: CustomPaint(
                          painter: _CornerFoliageFramePainter(),
                        ),
                      ),
                    ),

                    // ── 3. TOP FLOATING PILLS & CONTROLS ──
                    Positioned(
                      top: 8,
                      left: 12,
                      right: 12,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6.5,
                                ),
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? AppPalette.darkCard
                                      : Colors.white,
                                  borderRadius: BorderRadius.circular(22),
                                  boxShadow: [
                                    BoxShadow(
                                      color:
                                          Colors.black.withValues(alpha: 0.14),
                                      blurRadius: 10,
                                      offset: const Offset(0, 3),
                                    ),
                                  ],
                                ),
                                child: Text(
                                  '🏝️ Đảo $unlockedIslandCount/8 • 🎁 $totalBuiltItems/24',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 11,
                                    vertical: 6.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFEF3C7),
                                    borderRadius: BorderRadius.circular(22),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black
                                            .withValues(alpha: 0.12),
                                        blurRadius: 10,
                                        offset: const Offset(0, 3),
                                      ),
                                    ],
                                  ),
                                  child: Text(
                                    nextStage != null
                                        ? '💰 ${_shortVnd(effectiveExpense)} / ${_shortVnd(nextStage.requiredExpenseVnd)} (${nextStage.emoji})'
                                        : '👑 Đã xây đủ 24/24 vật phẩm!',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: Color(0xFF92400E),
                                      fontWeight: FontWeight.w800,
                                      fontSize: 11.5,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Material(
                                color:
                                    isDark ? AppPalette.darkCard : Colors.white,
                                shape: const CircleBorder(),
                                elevation: 3,
                                child: InkWell(
                                  customBorder: const CircleBorder(),
                                  onTap: _zoomOutToOverview,
                                  child: const Padding(
                                    padding: EdgeInsets.all(7.5),
                                    child: Icon(
                                      Icons.zoom_out_map_rounded,
                                      size: 18,
                                      color: AppPalette.primaryDark,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 5),
                              Material(
                                color:
                                    isDark ? AppPalette.darkCard : Colors.white,
                                shape: const CircleBorder(),
                                elevation: 3,
                                child: InkWell(
                                  customBorder: const CircleBorder(),
                                  onTap: () => _showGuideDialog(context),
                                  child: const Padding(
                                    padding: EdgeInsets.all(7.5),
                                    child: Icon(
                                      Icons.help_outline_rounded,
                                      size: 18,
                                      color: AppPalette.fabSlate,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 7),

                          // Hàng nút: Thu nhỏ về 8 đảo (nếu đang phóng to) + Thêm 1 vật phẩm thử + Full 8 Đảo
                          Align(
                            alignment: Alignment.centerRight,
                            child: Wrap(
                              alignment: WrapAlignment.end,
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                if (_zoomedIslandIndex != null)
                                  GestureDetector(
                                    onTap: _zoomOutToOverview,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 11,
                                        vertical: 6.5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppPalette.fabSlate,
                                        borderRadius: BorderRadius.circular(20),
                                        boxShadow: [
                                          BoxShadow(
                                            color: Colors.black
                                                .withValues(alpha: 0.16),
                                            blurRadius: 8,
                                            offset: const Offset(0, 2),
                                          ),
                                        ],
                                      ),
                                      child: const Text(
                                        '🔍 Thu nhỏ về 8 Đảo',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w800,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ),
                                GestureDetector(
                                  onTap: () {
                                    streakService.advanceDemoStage(stats);
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 6.5,
                                    ),
                                    decoration: BoxDecoration(
                                      color:
                                          Colors.white.withValues(alpha: 0.96),
                                      borderRadius: BorderRadius.circular(20),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black
                                              .withValues(alpha: 0.14),
                                          blurRadius: 8,
                                          offset: const Offset(0, 2),
                                        ),
                                      ],
                                    ),
                                    child: Text(
                                      streakService.demoStageCount > 0
                                          ? '⚡ +1 Vật phẩm ($totalBuiltItems/24)'
                                          : '⚡ +1 Vật phẩm (Thử)',
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w800,
                                        color: AppPalette.fabSlate,
                                      ),
                                    ),
                                  ),
                                ),
                                GestureDetector(
                                  onTap: () {
                                    final next =
                                        !streakService.previewAllIslandItems;
                                    streakService.setPreviewAll(next);
                                    _zoomOutToOverview();
                                  },
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 220),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 13,
                                      vertical: 6.5,
                                    ),
                                    decoration: BoxDecoration(
                                      gradient:
                                          streakService.previewAllIslandItems
                                              ? const LinearGradient(
                                                  colors: [
                                                    Color(0xFFFBBF24),
                                                    Color(0xFFD97706),
                                                  ],
                                                )
                                              : LinearGradient(
                                                  colors: [
                                                    Colors.white.withValues(
                                                        alpha: 0.95),
                                                    const Color(0xFFECFAFB),
                                                  ],
                                                ),
                                      borderRadius: BorderRadius.circular(20),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black
                                              .withValues(alpha: 0.15),
                                          blurRadius: 8,
                                          offset: const Offset(0, 2),
                                        ),
                                      ],
                                    ),
                                    child: Text(
                                      streakService.previewAllIslandItems
                                          ? '✨ Tắt Full 8 Đảo'
                                          : '✨ Full 8 Đảo',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w800,
                                        color:
                                            streakService.previewAllIslandItems
                                                ? Colors.white
                                                : AppPalette.primaryDark,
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

                    // ── 4. BOTTOM ISLAND BUILD STAGES PANEL + 8-ISLAND CAROUSEL ──
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: SafeArea(
                        top: false,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              margin:
                                  const EdgeInsets.symmetric(horizontal: 12),
                              padding:
                                  const EdgeInsets.fromLTRB(14, 11, 14, 11),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? AppPalette.darkCard
                                    : Colors.white.withValues(alpha: 0.97),
                                borderRadius: BorderRadius.circular(22),
                                boxShadow: [
                                  BoxShadow(
                                    color:
                                        Colors.black.withValues(alpha: 0.18),
                                    blurRadius: 18,
                                    offset: const Offset(0, 5),
                                  ),
                                ],
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Container(
                                        width: 40,
                                        height: 40,
                                        decoration: BoxDecoration(
                                          color: selectedUnlocked
                                              ? const Color(0xFFFEF3C7)
                                              : Colors.grey
                                                  .withValues(alpha: 0.14),
                                          shape: BoxShape.circle,
                                        ),
                                        child: Center(
                                          child: Text(
                                            selectedUnlocked
                                                ? selectedMeta.emoji
                                                : '🔒',
                                            style:
                                                const TextStyle(fontSize: 20),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              '${selectedMeta.islandName} ($selectedStagesBuilt/3 vật phẩm)',
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w800,
                                                fontSize: 14,
                                              ),
                                            ),
                                            Text(
                                              selectedUnlocked
                                                  ? selectedMeta.mochiStory
                                                  : 'Đạt mốc chi tiêu ${Utils.currencyFormat(selectedMeta.unlockExpenseVnd)} để mở khóa đảo này!',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                color: isDark
                                                    ? AppPalette
                                                        .textSecondaryDark
                                                    : AppPalette
                                                        .textSecondaryLight,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (selectedUnlocked &&
                                          targetMochiIdx !=
                                              _selectedIslandIndex)
                                        Padding(
                                          padding:
                                              const EdgeInsets.only(left: 6),
                                          child: ElevatedButton(
                                            onPressed: () {
                                              final prev = targetMochiIdx;
                                              streakService.moveMochiToIsland(
                                                _selectedIslandIndex,
                                              );
                                              _triggerMochiIslandMigration(
                                                prev,
                                                _selectedIslandIndex,
                                              );
                                            },
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor:
                                                  AppPalette.primary,
                                              foregroundColor: Colors.white,
                                              visualDensity:
                                                  VisualDensity.compact,
                                              elevation: 0,
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 10,
                                                vertical: 6,
                                              ),
                                              shape: const StadiumBorder(),
                                            ),
                                            child: const Text(
                                              '🐾 Gọi Mochi',
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ),
                                        )
                                      else if (targetMochiIdx ==
                                          _selectedIslandIndex)
                                        Container(
                                          margin:
                                              const EdgeInsets.only(left: 6),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 9,
                                            vertical: 4,
                                          ),
                                          decoration: BoxDecoration(
                                            color: AppPalette.income
                                                .withValues(alpha: 0.14),
                                            borderRadius:
                                                BorderRadius.circular(14),
                                          ),
                                          child: const Text(
                                            '🌱 Mochi ở đây',
                                            style: TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w800,
                                              color: AppPalette.income,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 9),

                                  // 3 Ô Vật Phẩm Xây Dựng theo Mốc Tiền
                                  Row(
                                    children: List.generate(
                                      selectedMeta.buildStages.length,
                                      (sIdx) {
                                        final stage =
                                            selectedMeta.buildStages[sIdx];
                                        final built =
                                            sIdx < selectedStagesBuilt;
                                        return Expanded(
                                          child: Container(
                                            margin: EdgeInsets.only(
                                              right: sIdx < 2 ? 6 : 0,
                                            ),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 6,
                                            ),
                                            decoration: BoxDecoration(
                                              color: built
                                                  ? AppPalette.primarySoft
                                                  : (isDark
                                                      ? AppPalette.darkBg
                                                      : const Color(
                                                          0xFFF1F5F9)),
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                              border: Border.all(
                                                color: built
                                                    ? AppPalette.primary
                                                    : Colors.transparent,
                                              ),
                                            ),
                                            child: Column(
                                              children: [
                                                Text(
                                                  built
                                                      ? '${stage.emoji} ✓'
                                                      : '🔒 ${_shortVnd(stage.requiredExpenseVnd)}',
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w800,
                                                    color: built
                                                        ? AppPalette.primaryDark
                                                        : Colors.grey.shade600,
                                                  ),
                                                ),
                                                const SizedBox(height: 1),
                                                Text(
                                                  stage.name,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.w600,
                                                    color: built
                                                        ? null
                                                        : Colors.grey,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 8),

                            // Dải Thẻ Chọn Nhanh 8 Hòn Đảo (Bấm thẻ đảo đã mở -> Phóng to đảo đó ra chính giữa màn hình!)
                            SizedBox(
                              height: 70,
                              child: ListView.builder(
                                controller: _cardsScrollController,
                                scrollDirection: Axis.horizontal,
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 12),
                                itemCount: catalog.length,
                                itemBuilder: (context, idx) {
                                  final item = catalog[idx];
                                  final builtCount = stageCounts[idx];
                                  final unlocked = builtCount > 0;
                                  final isSelected =
                                      idx == _selectedIslandIndex;
                                  final hasMochi = idx == targetMochiIdx;

                                  return GestureDetector(
                                    onTap: () => _onTapIsland(
                                      idx,
                                      isUnlocked: unlocked,
                                      scrollCard: false,
                                    ),
                                    child: AnimatedContainer(
                                      duration:
                                          const Duration(milliseconds: 200),
                                      width: 168,
                                      margin: const EdgeInsets.only(
                                        right: 9,
                                        bottom: 8,
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 11,
                                        vertical: 7,
                                      ),
                                      decoration: BoxDecoration(
                                        color: isSelected
                                            ? (isDark
                                                ? const Color(0xFF1D3B4C)
                                                : Colors.white)
                                            : (isDark
                                                ? AppPalette.darkCard
                                                : Colors.white
                                                    .withValues(alpha: 0.93)),
                                        borderRadius: BorderRadius.circular(18),
                                        border: Border.all(
                                          color: isSelected
                                              ? const Color(0xFF34D399)
                                              : Colors.transparent,
                                          width: 2.2,
                                        ),
                                        boxShadow: [
                                          BoxShadow(
                                            color: Colors.black
                                                .withValues(alpha: 0.12),
                                            blurRadius: 8,
                                            offset: const Offset(0, 2),
                                          ),
                                        ],
                                      ),
                                      child: Row(
                                        children: [
                                          Text(
                                            unlocked ? item.emoji : '🌑',
                                            style:
                                                const TextStyle(fontSize: 22),
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Column(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Row(
                                                  children: [
                                                    Expanded(
                                                      child: Text(
                                                        item.islandName,
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: const TextStyle(
                                                          fontWeight:
                                                              FontWeight.w800,
                                                          fontSize: 12.5,
                                                        ),
                                                      ),
                                                    ),
                                                    if (hasMochi)
                                                      const Text(
                                                        '🌱',
                                                        style: TextStyle(
                                                            fontSize: 12),
                                                      ),
                                                  ],
                                                ),
                                                const SizedBox(height: 2),
                                                Text(
                                                  unlocked
                                                      ? (builtCount >= 3
                                                          ? 'Hoàn thành 3/3 ✓'
                                                          : 'Đang xây $builtCount/3 • ${_shortVnd(item.completeExpenseVnd)}')
                                                      : '🔒 Mốc ${_shortVnd(item.unlockExpenseVnd)}',
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w700,
                                                    color: unlocked
                                                        ? (builtCount >= 3
                                                            ? AppPalette.income
                                                            : const Color(
                                                                0xFFD97706))
                                                        : Colors.grey,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMochiSproutHeader({
    required BuildContext context,
    required int streakDays,
    required bool isDark,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? AppPalette.darkCard : Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(6, 2, 10, 8),
          child: Row(
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: () => Navigator.pop(context),
              ),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(
                      width: 44,
                      height: 24,
                      child: CustomPaint(painter: _PeekingMochiSproutPainter()),
                    ),
                    Text(
                      'Quần đảo của Mochi',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 18.5,
                        fontWeight: FontWeight.w900,
                        color: isDark
                            ? AppPalette.textPrimaryDark
                            : const Color(0xFF1E293B),
                      ),
                    ),
                  ],
                ),
              ),
              TextButton.icon(
                onPressed: () {
                  Navigator.pushReplacement(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const MilestonesScreen()),
                  );
                },
                icon: const Text('🔥', style: TextStyle(fontSize: 16)),
                label: Text(
                  '$streakDays ngày',
                  style: const TextStyle(
                    color: Color(0xFFD97706),
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Xây dựng hiển thị khác biệt rõ rệt cho từng giai đoạn:
  /// - 0/3: Đảo bóng tối khóa mờ
  /// - 1/3: Phôi Đảo Cỏ/Cát Trống + Vật phẩm xây dựng số 1 mọc lên
  /// - 2/3: Phôi Đảo Cỏ/Cát Trống + Vật phẩm số 1 + Vật phẩm số 2 mọc thêm rõ nét
  /// - 3/3: Đảo 3D Đại Công Trình Hoàn Thiện Rực Rỡ!
  List<Widget> _buildSortedIslandWidgets({
    required List<IslandItemMeta> catalog,
    required List<int> stageCounts,
    required double phase,
  }) {
    final indices = List<int>.generate(_islands.length, (i) => i)
      ..sort(
          (a, b) => _islands[a].center.dy.compareTo(_islands[b].center.dy));

    final widgets = <Widget>[];
    final wave = phase * 2 * math.pi;

    for (final idx in indices) {
      final spec = _islands[idx];
      final meta = catalog[idx];
      final builtCount = stageCounts[idx];
      final isUnlocked = builtCount > 0;
      final bobY = math.sin(wave + idx * 0.85) * 4.5;
      final estHeight = spec.width * 0.90;

      // Hiệu ứng nảy đàn hồi khi đảo này vừa được thêm vật phẩm mới!
      double popScale = 1.0;
      if (_burstIslandIndex == idx && _buildBurstController.value < 1.0) {
        final t = _buildBurstController.value;
        popScale = 1.0 + math.sin(t * math.pi) * 0.10;
      }

      Widget islandVisual;
      if (!isUnlocked) {
        // 0/3: Đảo khóa trong màn sương biển
        islandVisual = ColorFiltered(
          colorFilter: _lockedSilhouetteFilter,
          child: Opacity(
            opacity: 0.86,
            child: Image.asset(
              spec.fullAssetPath,
              width: spec.width,
              fit: BoxFit.contain,
              filterQuality: FilterQuality.medium,
            ),
          ),
        );
      } else if (builtCount < 3) {
        // 1/3 hoặc 2/3: Phôi Đảo Cỏ/Cát Trống + Vẽ từng Vật phẩm xây dựng thực tế tương ứng bậc 1 hoặc bậc 2!
        islandVisual = SizedBox(
          width: spec.width,
          height: estHeight,
          child: Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
              Image.asset(
                spec.baseAssetPath,
                width: spec.width * 0.96,
                fit: BoxFit.contain,
                filterQuality: FilterQuality.medium,
              ),
              Positioned.fill(
                child: CustomPaint(
                  painter: _ProgressiveStagePropsPainter(
                    islandIndex: idx,
                    stageBuilt: builtCount,
                    phase: phase,
                  ),
                ),
              ),
            ],
          ),
        );
      } else {
        // 3/3: Đảo Đại Công Trình Hoàn Chỉnh Rực Rỡ!
        islandVisual = Image.asset(
          spec.fullAssetPath,
          width: spec.width,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.medium,
        );
      }

      widgets.add(
        Positioned(
          left: spec.center.dx - spec.width / 2,
          top: spec.center.dy - estHeight * 0.52 + bobY,
          width: spec.width,
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: () => _onTapIsland(idx, isUnlocked: isUnlocked),
            child: Transform.scale(
              scale: popScale,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  islandVisual,
                  if (!isUnlocked)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0F172A).withValues(alpha: 0.84),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.38),
                        ),
                      ),
                      child: Text(
                        '🔒 ${_shortVnd(meta.unlockExpenseVnd)}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    )
                  else if (builtCount < 3)
                    Positioned(
                      bottom: 4,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color:
                              const Color(0xFFFEF3C7).withValues(alpha: 0.96),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFFF59E0B)),
                        ),
                        child: Text(
                          '🔨 Vật phẩm $builtCount/3',
                          style: const TextStyle(
                            color: Color(0xFF92400E),
                            fontSize: 13,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return widgets;
  }
}

/// Vẽ trực quan từng Vật phẩm xây dựng mọc lên trên Phôi Đảo Trống ở giai đoạn 1/3 và 2/3!
class _ProgressiveStagePropsPainter extends CustomPainter {
  final int islandIndex;
  final int stageBuilt; // 1 hoặc 2
  final double phase;

  _ProgressiveStagePropsPainter({
    required this.islandIndex,
    required this.stageBuilt,
    required this.phase,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height * 0.42;
    final wave = phase * 2 * math.pi;

    switch (islandIndex) {
      case 0: // Đảo Đồng Cỏ: 1/3 Hàng Rào Gỗ -> 2/3 Thảm Hoa Cúc & Mao Lương
        _drawWoodenFence(canvas, Offset(cx - 58, cy - 16), Offset(cx - 8, cy - 42));
        _drawWoodenFence(canvas, Offset(cx - 66, cy + 4), Offset(cx - 12, cy + 32));
        if (stageBuilt >= 2) {
          for (final off in const [
            Offset(-30, -8),
            Offset(24, -22),
            Offset(38, 6),
            Offset(-12, 22),
            Offset(18, 24),
            Offset(-42, 12),
          ]) {
            _drawDaisyCluster(canvas, Offset(cx, cy) + off);
          }
        }
        break;

      case 1: // Đảo Rừng Thông: 1/3 Lối Mòn Đá & Tảng Đá -> 2/3 Bụi Thảo Mộc & Cây Non
        _drawStonePath(canvas, Offset(cx - 48, cy + 16), Offset(cx + 46, cy - 18));
        _drawBoulder(canvas, Offset(cx - 32, cy - 14), 18);
        if (stageBuilt >= 2) {
          _drawBush(canvas, Offset(cx + 26, cy + 12), 16);
          _drawBush(canvas, Offset(cx - 16, cy + 22), 14);
          _drawSaplingPine(canvas, Offset(cx + 8, cy - 22));
        }
        break;

      case 2: // Đảo Lửa Trại: 1/3 Ghế Gỗ & Đèn Bão -> 2/3 Bếp Lửa Trại Đá Cuội Bập Bùng
        _drawLogBench(canvas, Offset(cx - 18, cy + 14));
        _drawLantern(canvas, Offset(cx - 38, cy - 6), wave);
        if (stageBuilt >= 2) {
          _drawCampfire(canvas, Offset(cx + 26, cy - 2), wave);
        }
        break;

      case 3: // Đảo Hồ Sen: 1/3 Bờ Kè Đá Rêu Phong -> 2/3 Hồ Nước Pha Lê Xanh & Lá Súng
        canvas.drawOval(
          Rect.fromCenter(center: Offset(cx, cy - 2), width: 112, height: 64),
          Paint()..color = const Color(0xFF78716C),
        );
        canvas.drawOval(
          Rect.fromCenter(center: Offset(cx, cy - 2), width: 92, height: 50),
          Paint()
            ..color = stageBuilt >= 2
                ? const Color(0xFF38BDF8)
                : const Color(0xFF57534E),
        );
        if (stageBuilt >= 2) {
          canvas.drawOval(
            Rect.fromCenter(center: Offset(cx - 16, cy - 4), width: 18, height: 11),
            Paint()..color = const Color(0xFF4ADE80),
          );
          canvas.drawOval(
            Rect.fromCenter(center: Offset(cx + 18, cy + 4), width: 16, height: 10),
            Paint()..color = const Color(0xFF22C55E),
          );
        }
        break;

      case 4: // Đảo Biệt Thự: 1/3 Sân Đá Hoa -> 2/3 Cây Táo Chín Đỏ Sum Suê
        _drawStonePath(canvas, Offset(cx - 42, cy + 18), Offset(cx + 14, cy - 8));
        if (stageBuilt >= 2) {
          _drawAppleTree(canvas, Offset(cx - 24, cy - 16));
        }
        break;

      case 5: // Đảo Đồi Gió: 1/3 Hoa Đồng Nội & Tường Đá -> 2/3 Vườn Hướng Dương Vàng
        _drawWoodenFence(canvas, Offset(cx - 36, cy + 16), Offset(cx + 18, cy + 28));
        _drawDaisyCluster(canvas, Offset(cx - 34, cy - 6));
        if (stageBuilt >= 2) {
          for (final off in const [
            Offset(-22, -18),
            Offset(0, -24),
            Offset(24, -16),
            Offset(36, 2),
            Offset(-8, -4),
          ]) {
            _drawSunflower(canvas, Offset(cx, cy) + off);
          }
        }
        break;

      case 6: // Đảo Hải Đăng: 1/3 Rừng Cây Gió Biển -> 2/3 Thân Tháp Hải Đăng Đỏ Trắng
        _drawBush(canvas, Offset(cx - 34, cy - 8), 20);
        _drawBush(canvas, Offset(cx + 32, cy - 4), 18);
        if (stageBuilt >= 2) {
          _drawMiniLighthouse(canvas, Offset(cx, cy + 2));
        }
        break;

      default: // Đảo Kim Tự Tháp: 1/3 Ốc Đảo Cọ & Sao Biển -> 2/3 Rương Kho Báu Vàng Lấp Lánh
        _drawPalm(canvas, Offset(cx - 42, cy - 4));
        canvas.drawCircle(
            Offset(cx - 18, cy + 14), 4.5, Paint()..color = const Color(0xFFEF4444));
        if (stageBuilt >= 2) {
          _drawTreasureChest(canvas, Offset(cx + 14, cy + 2), wave);
        }
        break;
    }
  }

  void _drawWoodenFence(Canvas canvas, Offset a, Offset b) {
    final postPaint = Paint()
      ..color = const Color(0xFF92400E)
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(a, a.translate(0, -18), postPaint);
    canvas.drawLine(b, b.translate(0, -18), postPaint);
    final mid = Offset.lerp(a, b, 0.5)!;
    canvas.drawLine(mid, mid.translate(0, -18), postPaint);
    final railPaint = Paint()
      ..color = const Color(0xFFB45309)
      ..strokeWidth = 3.5;
    canvas.drawLine(a.translate(0, -13), b.translate(0, -13), railPaint);
    canvas.drawLine(a.translate(0, -6), b.translate(0, -6), railPaint);
  }

  void _drawDaisyCluster(Canvas canvas, Offset p) {
    for (int i = 0; i < 5; i++) {
      final a = i * 2 * math.pi / 5;
      canvas.drawCircle(
        p.translate(math.cos(a) * 4.5, math.sin(a) * 4.5),
        2.8,
        Paint()..color = Colors.white,
      );
    }
    canvas.drawCircle(p, 2.8, Paint()..color = const Color(0xFFFACC15));
  }

  void _drawStonePath(Canvas canvas, Offset from, Offset to) {
    for (int i = 0; i <= 5; i++) {
      final p = Offset.lerp(from, to, i / 5.0)!;
      canvas.drawOval(
        Rect.fromCenter(center: p, width: 15, height: 9),
        Paint()..color = const Color(0xFFD6D3D1),
      );
    }
  }

  void _drawBoulder(Canvas canvas, Offset p, double r) {
    canvas.drawOval(
      Rect.fromCenter(center: p, width: r * 1.6, height: r * 1.2),
      Paint()..color = const Color(0xFF9CA3AF),
    );
    canvas.drawOval(
      Rect.fromCenter(
          center: p.translate(-2, -4), width: r * 0.9, height: r * 0.5),
      Paint()..color = const Color(0xFF84CC16),
    );
  }

  void _drawBush(Canvas canvas, Offset p, double r) {
    canvas.drawCircle(p, r, Paint()..color = const Color(0xFF15803D));
    canvas.drawCircle(
        p.translate(-6, -4), r * 0.78, Paint()..color = const Color(0xFF22C55E));
    canvas.drawCircle(
        p.translate(6, -3), r * 0.72, Paint()..color = const Color(0xFF4ADE80));
  }

  void _drawSaplingPine(Canvas canvas, Offset base) {
    canvas.drawRect(
      Rect.fromCenter(center: base, width: 6, height: 12),
      Paint()..color = const Color(0xFF78350F),
    );
    final cone = Path()
      ..moveTo(base.dx - 16, base.dy - 4)
      ..lineTo(base.dx, base.dy - 34)
      ..lineTo(base.dx + 16, base.dy - 4)
      ..close();
    canvas.drawPath(cone, Paint()..color = const Color(0xFF16A34A));
  }

  void _drawLogBench(Canvas canvas, Offset p) {
    final bench = Paint()
      ..color = const Color(0xFF92400E)
      ..strokeWidth = 9
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(p.translate(-16, -6), p.translate(16, 8), bench);
  }

  void _drawLantern(Canvas canvas, Offset p, double wave) {
    canvas.drawCircle(
      p.translate(0, -8),
      10 + math.sin(wave * 4) * 2,
      Paint()..color = const Color(0xFFFEF08A).withValues(alpha: 0.45),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: p.translate(0, -8), width: 10, height: 14),
        const Radius.circular(3),
      ),
      Paint()..color = const Color(0xFFFDE047),
    );
  }

  void _drawCampfire(Canvas canvas, Offset p, double wave) {
    for (int i = 0; i < 7; i++) {
      final a = i * 2 * math.pi / 7;
      canvas.drawCircle(
        p.translate(math.cos(a) * 14, math.sin(a) * 8),
        4.5,
        Paint()..color = const Color(0xFF78716C),
      );
    }
    final flicker = math.sin(wave * 8) * 3;
    final flame = Path()
      ..moveTo(p.dx - 10, p.dy)
      ..quadraticBezierTo(p.dx, p.dy - 28 - flicker, p.dx + 10, p.dy)
      ..close();
    canvas.drawPath(flame, Paint()..color = const Color(0xFFEF4444));
    canvas.drawCircle(
        p.translate(0, -6), 6, Paint()..color = const Color(0xFFFDE047));
  }

  void _drawAppleTree(Canvas canvas, Offset base) {
    canvas.drawRect(
      Rect.fromCenter(center: base, width: 9, height: 22),
      Paint()..color = const Color(0xFF78350F),
    );
    _drawBush(canvas, base.translate(0, -24), 24);
    for (final off in const [
      Offset(-10, -24),
      Offset(8, -28),
      Offset(2, -16),
      Offset(-6, -32),
    ]) {
      canvas.drawCircle(
          base + off, 3.6, Paint()..color = const Color(0xFFEF4444));
    }
  }

  void _drawSunflower(Canvas canvas, Offset p) {
    canvas.drawLine(
      p,
      p.translate(0, 12),
      Paint()
        ..color = const Color(0xFF15803D)
        ..strokeWidth = 2.5,
    );
    canvas.drawCircle(p, 7.5, Paint()..color = const Color(0xFFFACC15));
    canvas.drawCircle(p, 3.6, Paint()..color = const Color(0xFF78350F));
  }

  void _drawMiniLighthouse(Canvas canvas, Offset base) {
    final tower = Path()
      ..moveTo(base.dx - 14, base.dy + 6)
      ..lineTo(base.dx - 9, base.dy - 48)
      ..lineTo(base.dx + 9, base.dy - 48)
      ..lineTo(base.dx + 14, base.dy + 6)
      ..close();
    canvas.drawPath(tower, Paint()..color = Colors.white);
    canvas.drawRect(
      Rect.fromCenter(center: base.translate(0, -14), width: 22, height: 11),
      Paint()..color = const Color(0xFFEF4444),
    );
    canvas.drawRect(
      Rect.fromCenter(center: base.translate(0, -34), width: 19, height: 10),
      Paint()..color = const Color(0xFFEF4444),
    );
    canvas.drawCircle(
      base.translate(0, -53),
      8,
      Paint()..color = const Color(0xFFFDE047),
    );
  }

  void _drawPalm(Canvas canvas, Offset base) {
    final trunk = Path()
      ..moveTo(base.dx, base.dy + 10)
      ..quadraticBezierTo(base.dx - 8, base.dy - 14, base.dx + 4, base.dy - 34);
    canvas.drawPath(
      trunk,
      Paint()
        ..color = const Color(0xFF92400E)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..strokeCap = StrokeCap.round,
    );
    for (final a in const [-2.5, -1.7, -0.8, 0.1, 0.8]) {
      canvas.drawLine(
        base.translate(4, -34),
        base.translate(4 + math.cos(a) * 22, -34 + math.sin(a) * 15),
        Paint()
          ..color = const Color(0xFF16A34A)
          ..strokeWidth = 4.5
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  void _drawTreasureChest(Canvas canvas, Offset p, double wave) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: p, width: 32, height: 22),
        const Radius.circular(5),
      ),
      Paint()..color = const Color(0xFFB45309),
    );
    canvas.drawRect(
      Rect.fromCenter(center: p, width: 32, height: 4),
      Paint()..color = const Color(0xFFFACC15),
    );
    canvas.drawCircle(
      p.translate(0, -14 - math.sin(wave * 4).abs() * 4),
      5,
      Paint()..color = const Color(0xFFFEF08A),
    );
  }

  @override
  bool shouldRepaint(covariant _ProgressiveStagePropsPainter oldDelegate) =>
      oldDelegate.stageBuilt != stageBuilt || oldDelegate.phase != phase;
}

class _PeekingMochiSproutPainter extends CustomPainter {
  const _PeekingMochiSproutPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final bottom = size.height;

    final bodyRect = Rect.fromCenter(
      center: Offset(cx, bottom - 5),
      width: 30,
      height: 22,
    );
    canvas.drawOval(bodyRect, Paint()..color = const Color(0xFFFFFBEB));
    canvas.drawOval(
      bodyRect,
      Paint()
        ..color = const Color(0xFF94A3B8)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3,
    );

    canvas.drawCircle(
        Offset(cx - 5.5, bottom - 7), 1.8, Paint()..color = Colors.black87);
    canvas.drawCircle(
        Offset(cx + 5.5, bottom - 7), 1.8, Paint()..color = Colors.black87);
    canvas.drawCircle(
      Offset(cx - 8.5, bottom - 5),
      2.3,
      Paint()..color = const Color(0xFFFDA4AF).withValues(alpha: 0.75),
    );
    canvas.drawCircle(
      Offset(cx + 8.5, bottom - 5),
      2.3,
      Paint()..color = const Color(0xFFFDA4AF).withValues(alpha: 0.75),
    );

    final leftLeaf = Path()
      ..moveTo(cx, bottom - 16)
      ..quadraticBezierTo(cx - 8, bottom - 24, cx - 2, bottom - 22)
      ..close();
    final rightLeaf = Path()
      ..moveTo(cx, bottom - 16)
      ..quadraticBezierTo(cx + 8, bottom - 24, cx + 2, bottom - 22)
      ..close();
    final leafPaint = Paint()..color = const Color(0xFF4ADE80);
    canvas.drawPath(leftLeaf, leafPaint);
    canvas.drawPath(rightLeaf, leafPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _ArchipelagoUnderlayPainter extends CustomPainter {
  final List<_IslandSpriteSpec> islands;
  final List<int> stageCounts;
  final int selectedIndex;
  final int activeMochiIndex;
  final double phase;

  _ArchipelagoUnderlayPainter({
    required this.islands,
    required this.stageCounts,
    required this.selectedIndex,
    required this.activeMochiIndex,
    required this.phase,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final wave = phase * 2 * math.pi;

    _drawSeagull(
      canvas,
      Offset(175 + math.sin(wave) * 35, 225 + math.cos(wave * 2) * 8),
      wingFlap: math.sin(wave * 6),
      scale: 1.15,
    );
    _drawSeagull(
      canvas,
      Offset(285 + math.cos(wave) * 28, 265 + math.sin(wave * 2) * 6),
      wingFlap: math.cos(wave * 6),
      scale: 0.95,
    );
    _drawSeagull(
      canvas,
      Offset(770 + math.sin(wave + 1.2) * 26, 245 + math.cos(wave * 2) * 6),
      wingFlap: math.sin(wave * 6 + 1.0),
      scale: 0.90,
    );

    if (stageCounts[6] >= 3 || stageCounts[4] >= 3) {
      final rainbowRect = Rect.fromCenter(
        center: const Offset(165, 610),
        width: 345,
        height: 265,
      );
      const colors = [
        Color(0xFFEF4444),
        Color(0xFFF59E0B),
        Color(0xFFFDE047),
        Color(0xFF4ADE80),
        Color(0xFF38BDF8),
        Color(0xFFA855F7),
      ];
      for (int i = 0; i < colors.length; i++) {
        canvas.drawArc(
          rainbowRect.deflate(i * 6.5),
          math.pi * 1.05,
          math.pi * 0.88,
          false,
          Paint()
            ..color = colors[i].withValues(alpha: 0.82)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 6.5
            ..strokeCap = StrokeCap.round,
        );
      }
    }

    for (int i = 0; i < islands.length; i++) {
      final spec = islands[i];
      final unlocked = stageCounts[i] > 0;
      final isSelected = i == selectedIndex;
      final hasMochi = i == activeMochiIndex;
      final pulse = math.sin(wave * 2 + i) * 5.0;
      final waterCenter = spec.center.translate(0, spec.width * 0.16);
      final ringW = spec.width * 1.06 + pulse;
      final ringH = spec.width * 0.58 + pulse * 0.5;

      canvas.drawOval(
        Rect.fromCenter(
          center: waterCenter,
          width: ringW * 1.12,
          height: ringH * 1.14,
        ),
        Paint()
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18)
          ..color = unlocked
              ? const Color(0xFF67E8F9).withValues(alpha: 0.42)
              : const Color(0xFF0F172A).withValues(alpha: 0.35),
      );

      canvas.drawOval(
        Rect.fromCenter(center: waterCenter, width: ringW, height: ringH),
        Paint()
          ..color = Colors.white.withValues(alpha: unlocked ? 0.65 : 0.22)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4,
      );
      canvas.drawOval(
        Rect.fromCenter(
          center: waterCenter,
          width: ringW * 1.12,
          height: ringH * 1.12,
        ),
        Paint()
          ..color = Colors.white.withValues(alpha: unlocked ? 0.32 : 0.12)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );

      if (isSelected || hasMochi) {
        canvas.drawOval(
          Rect.fromCenter(
            center: waterCenter,
            width: ringW * 1.18,
            height: ringH * 1.18,
          ),
          Paint()
            ..color = (hasMochi
                    ? const Color(0xFF6EE7B7)
                    : const Color(0xFF7DD3FC))
                .withValues(alpha: 0.92)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3.8,
        );
      }
    }

    for (int i = 1; i < islands.length; i++) {
      if (stageCounts[i] <= 0) continue;
      final from = islands[0].center;
      final to = islands[i].center;
      for (final t in const [0.36, 0.50, 0.64]) {
        final p = Offset.lerp(from, to, t)!;
        canvas.drawOval(
          Rect.fromCenter(center: p, width: 15, height: 8.5),
          Paint()..color = Colors.white.withValues(alpha: 0.72),
        );
      }
    }

    if (stageCounts.where((c) => c > 0).length >= 2) {
      _drawSailboat(
        canvas,
        Offset(
          618 + math.cos(wave) * 28,
          585 + math.sin(wave * 2) * 9,
        ),
      );
    }
  }

  void _drawSeagull(
    Canvas canvas,
    Offset pos, {
    required double wingFlap,
    double scale = 1.0,
  }) {
    final p = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2 * scale
      ..strokeCap = StrokeCap.round;
    final wingY = wingFlap * 6.0 * scale;
    final path = Path()
      ..moveTo(pos.dx - 18 * scale, pos.dy + wingY)
      ..quadraticBezierTo(
          pos.dx - 7 * scale, pos.dy - 8 * scale, pos.dx, pos.dy)
      ..quadraticBezierTo(pos.dx + 7 * scale, pos.dy - 8 * scale,
          pos.dx + 18 * scale, pos.dy + wingY);
    canvas.drawPath(path, p);
  }

  void _drawSailboat(Canvas canvas, Offset p) {
    canvas.drawOval(
      Rect.fromCenter(center: p.translate(0, 14), width: 64, height: 16),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    final hull = Path()
      ..moveTo(p.dx - 24, p.dy + 2)
      ..lineTo(p.dx + 24, p.dy + 2)
      ..lineTo(p.dx + 16, p.dy + 14)
      ..lineTo(p.dx - 16, p.dy + 14)
      ..close();
    canvas.drawPath(hull, Paint()..color = const Color(0xFF9A3412));

    final mainSail = Path()
      ..moveTo(p.dx - 2, p.dy - 40)
      ..lineTo(p.dx - 20, p.dy)
      ..lineTo(p.dx - 2, p.dy)
      ..close();
    final jibSail = Path()
      ..moveTo(p.dx + 1, p.dy - 36)
      ..lineTo(p.dx + 18, p.dy)
      ..lineTo(p.dx + 1, p.dy)
      ..close();
    canvas.drawPath(mainSail, Paint()..color = Colors.white);
    canvas.drawPath(jibSail, Paint()..color = const Color(0xFFF1F5F9));
  }

  @override
  bool shouldRepaint(covariant _ArchipelagoUnderlayPainter oldDelegate) => true;
}

class _LivingMochiAndFxPainter extends CustomPainter {
  final List<_IslandSpriteSpec> islands;
  final List<int> stageCounts;
  final int activeMochiIndex;
  final int jumpFromIndex;
  final int jumpToIndex;
  final double migrationProgress;
  final int? burstIslandIndex;
  final double burstProgress;
  final double phase;

  _LivingMochiAndFxPainter({
    required this.islands,
    required this.stageCounts,
    required this.activeMochiIndex,
    required this.jumpFromIndex,
    required this.jumpToIndex,
    required this.migrationProgress,
    required this.burstIslandIndex,
    required this.burstProgress,
    required this.phase,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final wave = phase * 2 * math.pi;

    // 1. Hiệu ứng hạt trên các đảo hoàn thiện
    if (stageCounts[0] >= 3) {
      final center = islands[0].center;
      final petalPaint = Paint()..color = const Color(0xFFF9A8D4);
      for (int i = 0; i < 8; i++) {
        final t = (phase + i * 0.125) % 1.0;
        final px = center.dx + 65 - t * 110 + math.sin(wave + i) * 12;
        final py = center.dy - 85 + t * 115;
        canvas.drawOval(
          Rect.fromCenter(center: Offset(px, py), width: 7, height: 4.5),
          petalPaint,
        );
      }
    }

    if (stageCounts[2] >= 2) {
      final fireBase = islands[2].center.translate(38, -8);
      for (int i = 0; i < 5; i++) {
        final t = (phase * 2 + i * 0.2) % 1.0;
        final fx = fireBase.dx + math.sin(wave * 3 + i) * 8;
        final fy = fireBase.dy - t * 42;
        canvas.drawCircle(
          Offset(fx, fy),
          3.2 * (1 - t),
          Paint()..color = const Color(0xFFFDE047).withValues(alpha: 1 - t),
        );
      }
    }

    if (stageCounts[6] >= 2) {
      final topLight = islands[6].center.translate(-4, -92);
      final angle = math.sin(wave) * 0.28 - 0.15;
      canvas.save();
      canvas.translate(topLight.dx, topLight.dy);
      canvas.rotate(angle);
      final beam = Path()
        ..moveTo(0, 0)
        ..lineTo(145, -32)
        ..lineTo(145, 32)
        ..close();
      canvas.drawPath(
        beam,
        Paint()
          ..shader = LinearGradient(
            colors: [
              const Color(0xFFFEF08A).withValues(alpha: 0.45),
              const Color(0xFFFEF08A).withValues(alpha: 0.0),
            ],
          ).createShader(const Rect.fromLTWH(0, -32, 145, 64)),
      );
      canvas.restore();
    }

    if (stageCounts[7] >= 3) {
      final pyr = islands[7].center;
      for (int i = 0; i < 6; i++) {
        final twinkle = (math.sin(wave * 3 + i * 1.1) + 1) / 2;
        final sx = pyr.dx + math.cos(i * 1.05) * 95;
        final sy = pyr.dy - 35 + math.sin(i * 1.05) * 55;
        canvas.drawCircle(
          Offset(sx, sy),
          2.0 + twinkle * 3.0,
          Paint()
            ..color =
                const Color(0xFFFEF08A).withValues(alpha: 0.35 + twinkle * 0.6),
        );
      }
    }

    // 2. PHÁO SÁNG VÀNG RỰC RỠ KHI VỪA XÂY THÊM VẬT PHẨM MỚI!
    if (burstIslandIndex != null && burstProgress < 1.0) {
      final bCenter = islands[burstIslandIndex!].center.translate(0, -18);
      final alpha = (1.0 - burstProgress).clamp(0.0, 1.0);
      canvas.drawCircle(
        bCenter,
        40 + burstProgress * 145,
        Paint()
          ..color = const Color(0xFFFACC15).withValues(alpha: alpha * 0.85)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6 * alpha,
      );
      for (int k = 0; k < 10; k++) {
        final ang = k * 2 * math.pi / 10;
        final dist = 25 + burstProgress * 125;
        final sp = bCenter.translate(
          math.cos(ang) * dist,
          math.sin(ang) * dist * 0.65,
        );
        canvas.drawCircle(
          sp,
          6.5 * alpha,
          Paint()..color = const Color(0xFFFEF08A).withValues(alpha: alpha),
        );
      }
    }

    // 3. CHUYỂN ĐỘNG CHẠY NHẢY LIÊN TỤC CỦA MOCHI
    final isMigrating = migrationProgress < 1.0 &&
        jumpFromIndex != jumpToIndex &&
        jumpFromIndex < islands.length &&
        jumpToIndex < islands.length;

    if (isMigrating) {
      final t = Curves.easeInOutCubic.transform(migrationProgress);
      final startSpec = islands[jumpFromIndex];
      final endSpec = islands[jumpToIndex];
      final startPos = startSpec.center + startSpec.patrolOffset;
      final endPos = endSpec.center + endSpec.patrolOffset;

      final groundPos = Offset.lerp(startPos, endPos, t)!;
      final arcHeight = math.sin(t * math.pi) * 165.0;
      final facingRight = endPos.dx >= startPos.dx;

      for (int s = 1; s <= 4; s++) {
        final trailT = (t - s * 0.055).clamp(0.0, 1.0);
        final tp = Offset.lerp(startPos, endPos, trailT)!
            .translate(0, -math.sin(trailT * math.pi) * 165.0);
        canvas.drawCircle(
          tp,
          6.0 - s,
          Paint()..color = const Color(0xFFFEF08A).withValues(alpha: 0.75),
        );
      }

      _drawJumpingMochi(
        canvas: canvas,
        groundPos: groundPos,
        jumpHeight: arcHeight,
        squashX: 0.90,
        stretchY: 1.14,
        facingRight: facingRight,
        isBlinking: false,
      );
      return;
    }

    final hostSpec = islands[activeMochiIndex.clamp(0, islands.length - 1)];
    final islandBobY = math.sin(wave + activeMochiIndex * 0.85) * 4.5;
    final orbitCenter =
        hostSpec.center + hostSpec.patrolOffset + Offset(0, islandBobY);

    final orbitAngle = wave;
    final groundPos = Offset(
      orbitCenter.dx + math.cos(orbitAngle) * hostSpec.patrolRadiusX,
      orbitCenter.dy + math.sin(orbitAngle) * hostSpec.patrolRadiusY,
    );

    final facingRight = -math.sin(orbitAngle) >= 0;
    final hopSin = math.sin(wave * 8).abs();
    final jumpHeight = hopSin * 19.0;
    final squashX = 1.12 - hopSin * 0.20;
    final stretchY = 0.88 + hopSin * 0.22;
    final isBlinking = (phase > 0.47 && phase < 0.51);

    if (hopSin < 0.18) {
      canvas.drawCircle(
        groundPos.translate(-14, 2),
        4.2,
        Paint()..color = Colors.white.withValues(alpha: 0.65),
      );
      canvas.drawCircle(
        groundPos.translate(14, 2),
        4.2,
        Paint()..color = Colors.white.withValues(alpha: 0.65),
      );
    }

    _drawJumpingMochi(
      canvas: canvas,
      groundPos: groundPos,
      jumpHeight: jumpHeight,
      squashX: squashX,
      stretchY: stretchY,
      facingRight: facingRight,
      isBlinking: isBlinking,
    );
  }

  void _drawJumpingMochi({
    required Canvas canvas,
    required Offset groundPos,
    required double jumpHeight,
    required double squashX,
    required double stretchY,
    required bool facingRight,
    required bool isBlinking,
  }) {
    final shadowScale = (1.0 - (jumpHeight / 190.0)).clamp(0.35, 1.0);
    canvas.drawOval(
      Rect.fromCenter(
        center: groundPos.translate(0, 5),
        width: 44 * shadowScale,
        height: 18 * shadowScale,
      ),
      Paint()..color = Colors.black.withValues(alpha: 0.26 * shadowScale),
    );

    final bodyCenter = groundPos.translate(0, -14 - jumpHeight);

    canvas.save();
    canvas.translate(bodyCenter.dx, bodyCenter.dy);
    if (!facingRight) {
      canvas.scale(-1.0, 1.0);
    }
    canvas.scale(squashX, stretchY);

    final footPaint = Paint()..color = const Color(0xFFFDE68A);
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(-10, 16), width: 11, height: 8),
      footPaint,
    );
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(10, 15), width: 11, height: 8),
      footPaint,
    );

    final mochiRect = Rect.fromCenter(
      center: Offset.zero,
      width: 46,
      height: 36,
    );
    canvas.drawOval(
      mochiRect,
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0xFFFFFFFF), Color(0xFFFFFBEB), Color(0xFFE2E8F0)],
          stops: [0.0, 0.72, 1.0],
          center: Alignment(-0.25, -0.35),
        ).createShader(mochiRect),
    );
    canvas.drawOval(
      mochiRect,
      Paint()
        ..color = const Color(0xFF64748B).withValues(alpha: 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8,
    );

    canvas.drawOval(
      Rect.fromCenter(center: const Offset(-22, 2), width: 10, height: 7),
      Paint()..color = Colors.white,
    );
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(22, -2), width: 10, height: 7),
      Paint()..color = Colors.white,
    );

    final eyePaint = Paint()
      ..color = const Color(0xFF1E293B)
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;

    if (isBlinking) {
      canvas.drawLine(const Offset(-6, -1), const Offset(-1, -1), eyePaint);
      canvas.drawLine(const Offset(6, -1), const Offset(11, -1), eyePaint);
    } else {
      canvas.drawCircle(const Offset(-3, -1), 3.1, eyePaint);
      canvas.drawCircle(const Offset(9, -1), 3.1, eyePaint);
      canvas.drawCircle(
          const Offset(-2, -2), 1.1, Paint()..color = Colors.white);
      canvas.drawCircle(
          const Offset(10, -2), 1.1, Paint()..color = Colors.white);
    }

    final blush = Paint()
      ..color = const Color(0xFFF472B6).withValues(alpha: 0.65);
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(-8, 4), width: 7.5, height: 4.5),
      blush,
    );
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(13, 4), width: 7.5, height: 4.5),
      blush,
    );

    canvas.drawArc(
      Rect.fromCenter(center: const Offset(3, 2), width: 8, height: 6),
      0.15 * math.pi,
      0.70 * math.pi,
      false,
      Paint()
        ..color = const Color(0xFF1E293B)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round,
    );

    final leftLeaf = Path()
      ..moveTo(0, -17)
      ..quadraticBezierTo(-13, -30, -3, -27)
      ..close();
    final rightLeaf = Path()
      ..moveTo(0, -17)
      ..quadraticBezierTo(13, -30, 3, -27)
      ..close();
    canvas.drawPath(leftLeaf, Paint()..color = const Color(0xFF22C55E));
    canvas.drawPath(rightLeaf, Paint()..color = const Color(0xFF4ADE80));

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _LivingMochiAndFxPainter oldDelegate) => true;
}

class _CornerFoliageFramePainter extends CustomPainter {
  const _CornerFoliageFramePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    _drawLeafCluster(canvas, const Offset(-6, 155), angle: 0.45, scale: 0.95);
    _drawLeafCluster(canvas, Offset(w + 6, 135), angle: 2.65, scale: 0.95);
    _drawLeafCluster(
        canvas, Offset(-4, h - 225), angle: -0.35, scale: 1.0, withDaisy: true);
    _drawLeafCluster(canvas, Offset(w + 4, h - 225),
        angle: -2.75, scale: 1.0, withDaisy: true);
  }

  void _drawLeafCluster(
    Canvas canvas,
    Offset origin, {
    required double angle,
    double scale = 1.0,
    bool withDaisy = false,
  }) {
    canvas.save();
    canvas.translate(origin.dx, origin.dy);
    canvas.rotate(angle);
    canvas.scale(scale);

    for (final rot in const [-0.38, 0.0, 0.38]) {
      canvas.save();
      canvas.rotate(rot);
      final leaf = Path()
        ..moveTo(0, 0)
        ..quadraticBezierTo(24, -13, 46, 0)
        ..quadraticBezierTo(24, 13, 0, 0)
        ..close();
      canvas.drawPath(
        leaf,
        Paint()
          ..shader = const LinearGradient(
            colors: [Color(0xFF15803D), Color(0xFF4ADE80)],
          ).createShader(const Rect.fromLTWH(0, -14, 46, 28)),
      );
      canvas.restore();
    }

    if (withDaisy) {
      const dp = Offset(22, 10);
      for (int p = 0; p < 6; p++) {
        final a = p * math.pi / 3;
        canvas.drawCircle(
          dp.translate(math.cos(a) * 5.2, math.sin(a) * 5.2),
          3.2,
          Paint()..color = Colors.white,
        );
      }
      canvas.drawCircle(dp, 3.0, Paint()..color = const Color(0xFFFACC15));
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
