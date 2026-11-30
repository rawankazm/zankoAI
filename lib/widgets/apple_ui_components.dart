import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:provider/provider.dart';
import '../services/language_provider.dart';
import '../theme.dart';

/// Renders either a HugeIcon or traditional IconData seamlessly
Widget appIcon(dynamic icon, {Color? color, double size = 20}) {
  if (icon is List<List<dynamic>>) {
    return HugeIcon(icon: icon, color: color, size: size);
  }
  if (icon is IconData) {
    return Icon(icon, color: color, size: size);
  }
  if (icon is Widget) {
    return icon;
  }
  return const SizedBox.shrink();
}

// ─── AppCard Widget ─────────────────────────────────────────────────────────
class AppCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double borderRadius;
  final Color? color;
  final VoidCallback? onTap;
  final List<BoxShadow>? boxShadow;
  final Border? border;

  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.margin,
    this.borderRadius = ZankoRadius.card,
    this.color,
    this.onTap,
    this.boxShadow,
    this.border,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final defaultBg = isDark ? ZankoColors.darkCard : ZankoColors.card;

    Widget content = Container(
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? defaultBg,
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow:
            boxShadow ??
            (isDark
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.35),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ]
                : ZankoShadows.card),
        border:
            border ??
            Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.12)
                  : const Color(0xFFF0F0F6),
              width: 1,
            ),
      ),
      child: child,
    );

    if (onTap != null) {
      return AnimatedScaleButton(onTap: onTap, child: content);
    }

    return content;
  }
}

// ─── AnimatedScaleButton (Micro-interaction wrapper) ────────────────────────
class AnimatedScaleButton extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;

  const AnimatedScaleButton({super.key, required this.child, this.onTap});

  @override
  State<AnimatedScaleButton> createState() => _AnimatedScaleButtonState();
}

class _AnimatedScaleButtonState extends State<AnimatedScaleButton>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 100),
      reverseDuration: const Duration(milliseconds: 150),
    );
    _scaleAnimation = Tween<double>(
      begin: 1.0,
      end: 0.97,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onTapDown(TapDownDetails details) {
    _controller.forward();
  }

  void _onTapUp(TapUpDetails details) {
    _controller.reverse();
    widget.onTap?.call();
  }

  void _onTapCancel() {
    _controller.reverse();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: _onTapDown,
      onTapUp: _onTapUp,
      onTapCancel: _onTapCancel,
      child: ScaleTransition(scale: _scaleAnimation, child: widget.child),
    );
  }
}

// ─── Gradient Button Component ──────────────────────────────────────────────
class GradientButton extends StatelessWidget {
  final String text;
  final dynamic icon;
  final VoidCallback onTap;
  final double height;
  final double borderRadius;

  const GradientButton({
    super.key,
    required this.text,
    this.icon,
    required this.onTap,
    this.height = 52,
    this.borderRadius = ZankoRadius.button,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedScaleButton(
      onTap: onTap,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          color: ZankoColors.primary,
          borderRadius: BorderRadius.circular(borderRadius),
          boxShadow: ZankoShadows.glow,
        ),
        child: Center(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                text,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
              if (icon != null) ...[
                const SizedBox(width: 8),
                appIcon(icon, color: Colors.white, size: 20),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Glassmorphism Container ────────────────────────────────────────────────
class GlassContainer extends StatelessWidget {
  final Widget child;
  final double blur;
  final double opacity;
  final Color color;
  final double borderRadius;
  final EdgeInsetsGeometry? padding;

  const GlassContainer({
    super.key,
    required this.child,
    this.blur = 15.0,
    this.opacity = 0.7,
    this.color = Colors.white,
    this.borderRadius = ZankoRadius.card,
    this.padding = const EdgeInsets.all(20),
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final effectiveColor = isDark ? Colors.black : color;

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: effectiveColor.withValues(alpha: opacity),
            borderRadius: BorderRadius.circular(borderRadius),
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.12)
                  : Colors.white.withValues(alpha: 0.8),
              width: 1.5,
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}

// ─── Apple-style Search Bar ─────────────────────────────────────────────────
class AppleSearchBar extends StatelessWidget {
  final String hintText;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final TextEditingController? controller;
  final VoidCallback? onTap;

  const AppleSearchBar({
    super.key,
    this.hintText = 'Ask AI anything...',
    this.onChanged,
    this.onSubmitted,
    this.controller,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      height: 52,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: isDark ? ZankoColors.darkCard : Colors.white,
        borderRadius: BorderRadius.circular(ZankoRadius.input),
        boxShadow: isDark ? [] : ZankoShadows.card,
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.1)
              : const Color(0xFFEFEFF7),
          width: 1,
        ),
      ),
      child: Center(
        child: Row(
          children: [
            HugeIcon(
              icon: HugeIcons.strokeRoundedAiMagic,
              color: ZankoColors.primary,
              size: 20,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: controller,
                onChanged: onChanged,
                onSubmitted: onSubmitted,
                onTap: onTap,
                style: TextStyle(
                  fontSize: 15,
                  color: isDark ? Colors.white : ZankoColors.textPrimary,
                ),
                decoration: InputDecoration(
                  hintText: hintText,
                  hintStyle: TextStyle(
                    fontSize: 15,
                    color: isDark
                        ? Colors.grey[400]
                        : ZankoColors.textSecondary,
                  ),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: EdgeInsets.zero,
                  isDense: true,
                ),
              ),
            ),
            GestureDetector(
              onTap: () {
                if (controller != null && controller!.text.isNotEmpty) {
                  onSubmitted?.call(controller!.text);
                } else {
                  onTap?.call();
                }
              },
              child: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: ZankoColors.primary,
                  shape: BoxShape.circle,
                  boxShadow: ZankoShadows.glow,
                ),
                child: const HugeIcon(
                  icon: HugeIcons.strokeRoundedArrowUp01,
                  color: Colors.white,
                  size: 20,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Progress Ring Painter ──────────────────────────────────────────────────
class ProgressRing extends StatelessWidget {
  final double value; // 0.0 to 1.0
  final String title;
  final String subtitle;
  final double size;

  const ProgressRing({
    super.key,
    required this.value,
    required this.title,
    required this.subtitle,
    this.size = 120,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: Size(size, size),
            painter: _RingPainter(value: value, isDark: isDark),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: isDark ? Colors.white : ZankoColors.textPrimary,
                  letterSpacing: -0.5,
                ),
              ),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: isDark ? Colors.grey[400]! : ZankoColors.textSecondary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double value;
  final bool isDark;
  _RingPainter({required this.value, required this.isDark});

  @override
  void paint(Canvas canvas, Size size) {
    final strokeWidth = 10.0;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width - strokeWidth) / 2;

    final bgPaint = Paint()
      ..color = isDark
          ? Colors.white.withValues(alpha: 0.12)
          : const Color(0xFFEFEFF7)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius, bgPaint);

    final sweepAngle = 2 * 3.141592653589793 * value;
    final activePaint = Paint()
      ..color = ZankoColors.primary
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -3.141592653589793 / 2,
      sweepAngle,
      false,
      activePaint,
    );
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) =>
      oldDelegate.value != value || oldDelegate.isDark != isDark;
}

// ─── AI Hero Card with Interactive 3D Floating Robot ─────────────────────────
class AIHeroCard extends StatefulWidget {
  final VoidCallback onStartLearning;
  final Function(String action)? onQuickAction;

  const AIHeroCard({
    super.key,
    required this.onStartLearning,
    this.onQuickAction,
  });

  @override
  State<AIHeroCard> createState() => _AIHeroCardState();
}

class _AIHeroCardState extends State<AIHeroCard> with TickerProviderStateMixin {
  late AnimationController _floatController;
  late Animation<double> _floatAnimation;
  late AnimationController _punchController;
  late Animation<double> _punchScale;

  int _quoteIndex = 0;
  bool _showBubble = false;

  List<String> _getAiQuotes(bool isEnglish) {
    if (isEnglish) {
      return const [
        'Hi! I am ready to assist with any university topic 🚀',
        'Ask me a question or paste your lecture to summarize! 💡',
        'Ready to start a new course and boost your grades? ✨',
        'You can speak with me using Voice Tutor! 🎙️',
      ];
    }
    return const [
      'سڵاو! من ئامادەم بۆ شیکارکردنی هەر بابەتێکی زانکۆ 🚀',
      'پرسیارێکم لێبکە یاخود دەقی بابەتەکەت دابنێ بۆ کورتکردنەوە! 💡',
      'ئامادەیت بۆ دەستپێکردنی کۆرسی نوێ و بەرزکردنەوەی نمرەکانت؟ ✨',
      'دەتوانیت لەگەڵم بە دەنگ قسە بکەیت لە بەشی Voice Tutor! 🎙️',
    ];
  }

  @override
  void initState() {
    super.initState();
    _floatController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat(reverse: true);

    _floatAnimation = Tween<double>(begin: -5.0, end: 5.0).animate(
      CurvedAnimation(parent: _floatController, curve: Curves.easeInOutSine),
    );

    _punchController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );

    _punchScale = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(
          begin: 1.0,
          end: 1.25,
        ).chain(CurveTween(curve: Curves.easeOutBack)),
        weight: 45,
      ),
      TweenSequenceItem(
        tween: Tween<double>(
          begin: 1.25,
          end: 1.0,
        ).chain(CurveTween(curve: Curves.elasticOut)),
        weight: 55,
      ),
    ]).animate(_punchController);
  }

  @override
  void dispose() {
    _floatController.dispose();
    _punchController.dispose();
    super.dispose();
  }

  void _onRobotTap() {
    HapticFeedback.mediumImpact();
    _punchController.forward(from: 0.0);
    setState(() {
      _showBubble = true;
      _quoteIndex++;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final langProvider = Provider.of<LanguageProvider>(context);

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 10, 16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF131B2A) : const Color(0xFFF0F6FD),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: isDark ? const Color(0xFF262C36) : const Color(0xFFE2EDFB),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(
              0xFF035EC2,
            ).withValues(alpha: isDark ? 0.2 : 0.04),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Speech Bubble when robot is tapped
          if (_showBubble) ...[
            GestureDetector(
              onTap: () => setState(() => _showBubble = false),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1E293B) : Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: const Color(0xFF035EC2).withValues(alpha: 0.3),
                    width: 1,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.04),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    const HugeIcon(
                      icon: HugeIcons.strokeRoundedAiMagic,
                      color: Color(0xFFE4D27D),
                      size: 16,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _getAiQuotes(
                          langProvider.currentLanguage == AppLanguage.english,
                        )[_quoteIndex %
                            _getAiQuotes(
                              langProvider.currentLanguage ==
                                  AppLanguage.english,
                            ).length],
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: isDark
                              ? Colors.white
                              : ZankoColors.textPrimary,
                        ),
                      ),
                    ),
                    const HugeIcon(
                      icon: HugeIcons.strokeRoundedCancel01,
                      size: 12,
                      color: Colors.grey,
                    ),
                  ],
                ),
              ),
            ),
          ],
          LayoutBuilder(
            builder: (context, constraints) {
              final robotSize = (constraints.maxWidth * 0.45).clamp(110.0, 175.0);
              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          langProvider.translate('ai_tutor_hero_title'),
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.3,
                            color: isDark ? Colors.white : const Color(0xFF17191F),
                            height: 1.25,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          langProvider.translate('ai_tutor_subtitle'),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w400,
                            color: isDark
                                ? const Color(0xFFA6ACB8)
                                : const Color(0xFF6B7280),
                            height: 1.35,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 14),
                        GestureDetector(
                          onTap: widget.onStartLearning,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF035EC2),
                              borderRadius: BorderRadius.circular(16),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(
                                    0xFF035EC2,
                                  ).withValues(alpha: 0.3),
                                  blurRadius: 12,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: Text(
                                    '${langProvider.translate('nav_ai_teacher')} ✨',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                const HugeIcon(
                                  icon: HugeIcons.strokeRoundedArrowRight01,
                                  size: 14,
                                  color: Colors.white,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  // Interactive 3D Floating Robot
                  GestureDetector(
                    onTap: _onRobotTap,
                    child: AnimatedBuilder(
                      animation: Listenable.merge([
                        _floatAnimation,
                        _punchController,
                      ]),
                      builder: (context, child) {
                        return Transform.translate(
                          offset: Offset(0, _floatAnimation.value),
                          child: Transform.scale(
                            scale: _punchScale.value,
                            child: SizedBox(
                              width: robotSize,
                              height: robotSize,
                              child: Image.asset(
                                'assets/images/robot.png',
                                fit: BoxFit.contain,
                                errorBuilder: (context, error, stackTrace) {
                                  return const HugeIcon(
                                    icon: HugeIcons.strokeRoundedAiMagic,
                                    size: 72,
                                    color: Color(0xFF035EC2),
                                  );
                                },
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

// ─── Quick Action Grid Item Card ───────────────────────────────────────────
class QuickActionCard extends StatelessWidget {
  final dynamic icon;
  final String title;
  final Color iconColor;
  final Color bgColor;
  final VoidCallback onTap;

  const QuickActionCard({
    super.key,
    required this.icon,
    required this.title,
    required this.iconColor,
    required this.bgColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: isDark ? bgColor.withValues(alpha: 0.2) : bgColor,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Center(child: appIcon(icon, color: iconColor, size: 20)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: isDark ? Colors.white : ZankoColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Statistic Pill Card ────────────────────────────────────────────────────
class StatisticCard extends StatelessWidget {
  final dynamic icon;
  final String value;
  final String label;
  final Color color;

  const StatisticCard({
    super.key,
    required this.icon,
    required this.value,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: isDark ? 0.18 : 0.08),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isDark ? color.withValues(alpha: 0.25) : Colors.transparent,
          ),
        ),
        child: Column(
          children: [
            appIcon(icon, color: color, size: 20),
            const SizedBox(height: 4),
            Text(
              value,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: isDark ? Colors.white : ZankoColors.textPrimary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w500,
                color: isDark ? Colors.grey[400]! : ZankoColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Course Card ────────────────────────────────────────────────────────────
class CourseCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final double progress; // 0.0 to 1.0
  final dynamic icon;
  final Color gradientStart;
  final Color gradientEnd;
  final VoidCallback onTap;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;
  final DateTime? midtermDate;
  final DateTime? finalDate;

  const CourseCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.progress,
    required this.icon,
    required this.gradientStart,
    required this.gradientEnd,
    required this.onTap,
    this.onEdit,
    this.onDelete,
    this.midtermDate,
    this.finalDate,
  });

  Widget _buildExamBadge({
    required BuildContext context,
    required String label,
    required DateTime? examDate,
    required dynamic icon,
    required Color defaultColor,
    required bool isDark,
  }) {
    if (examDate == null) return const SizedBox.shrink();

    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final examDayStart = DateTime(examDate.year, examDate.month, examDate.day);
    final diffDays = examDayStart.difference(todayStart).inDays;

    String text;
    Color badgeColor;
    Color textColor;

    final langProvider = Provider.of<LanguageProvider>(context, listen: false);
    final daysLeftText = langProvider.translate('days_left');

    if (diffDays < 0) {
      text = langProvider.translate('exam_completed');
      badgeColor = isDark ? Colors.grey.shade800 : Colors.grey.shade200;
      textColor = Colors.grey;
    } else if (diffDays == 0) {
      text = '${langProvider.translate('today_exam')} ⚠️';
      badgeColor = const Color(0xFFFF3B30).withValues(alpha: 0.15);
      textColor = const Color(0xFFFF3B30);
    } else if (diffDays <= 3) {
      text = '$diffDays $daysLeftText 🔥';
      badgeColor = const Color(0xFFFF9500).withValues(alpha: 0.15);
      textColor = const Color(0xFFFF9500);
    } else {
      text = '$diffDays $daysLeftText';
      badgeColor = defaultColor.withValues(alpha: 0.12);
      textColor = defaultColor;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: badgeColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: textColor.withValues(alpha: 0.25),
          width: 0.8,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          appIcon(icon, size: 12, color: textColor),
          const SizedBox(width: 4),
          Text(
            '$label: ',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: textColor,
            ),
          ),
          Text(
            text,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: textColor,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hasExams = midtermDate != null || finalDate != null;

    return AppCard(
      padding: const EdgeInsets.all(16),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF035EC2).withValues(alpha: 0.2)
                      : const Color(0xFFE2EDFB),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Center(
                  child: appIcon(
                    icon,
                    color: const Color(0xFF035EC2),
                    size: 22,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: isDark ? Colors.white : ZankoColors.textPrimary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark
                            ? Colors.grey[400]!
                            : ZankoColors.textSecondary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (onEdit != null || onDelete != null)
                PopupMenuButton<String>(
                  icon: HugeIcon(
                    icon: HugeIcons.strokeRoundedMoreVertical,
                    color: isDark
                        ? Colors.grey[400]
                        : ZankoColors.textSecondary,
                    size: 18,
                  ),
                  onSelected: (val) {
                    if (val == 'edit') onEdit?.call();
                    if (val == 'delete') onDelete?.call();
                  },
                  itemBuilder: (context) => [
                    if (onEdit != null)
                      PopupMenuItem(
                        value: 'edit',
                        child: Row(
                          children: [
                            HugeIcon(
                              icon: HugeIcons.strokeRoundedPencilEdit02,
                              size: 16,
                              color: ZankoColors.primary,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              Provider.of<LanguageProvider>(
                                context,
                                listen: false,
                              ).translate('edit_course'),
                              style: const TextStyle(fontSize: 13),
                            ),
                          ],
                        ),
                      ),
                    if (onDelete != null)
                      PopupMenuItem(
                        value: 'delete',
                        child: Row(
                          children: [
                            const HugeIcon(
                              icon: HugeIcons.strokeRoundedDelete02,
                              size: 16,
                              color: Colors.redAccent,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              Provider.of<LanguageProvider>(
                                context,
                                listen: false,
                              ).translate('delete_course'),
                              style: const TextStyle(
                                fontSize: 13,
                                color: Colors.redAccent,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
            ],
          ),

          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 6,
                    backgroundColor: isDark
                        ? const Color(0xFF262C36)
                        : const Color(0xFFECEEF2),
                    valueColor: const AlwaysStoppedAnimation<Color>(
                      Color(0xFF035EC2),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF035EC2).withValues(alpha: 0.2)
                      : const Color(0xFFE2EDFB),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${(progress * 100).toInt()}%',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF035EC2),
                  ),
                ),
              ),
            ],
          ),

          if (hasExams) ...[
            const SizedBox(height: 12),
            Container(
              height: 1,
              color: isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : Colors.grey.withValues(alpha: 0.15),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if (midtermDate != null)
                  _buildExamBadge(
                    context: context,
                    label: Provider.of<LanguageProvider>(
                      context,
                      listen: false,
                    ).translate('midterm_exam'),
                    examDate: midtermDate,
                    icon: HugeIcons.strokeRoundedClock01,
                    defaultColor: const Color(0xFF007AFF),
                    isDark: isDark,
                  ),
                if (finalDate != null)
                  _buildExamBadge(
                    context: context,
                    label: Provider.of<LanguageProvider>(
                      context,
                      listen: false,
                    ).translate('final_exam'),
                    examDate: finalDate,
                    icon: HugeIcons.strokeRoundedFlag01,
                    defaultColor: const Color(0xFFAF52DE),
                    isDark: isDark,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

// ─── Cute AI Robot Chatbot Icon (Exact Mascot Vector) ────────────────────────
class CuteAiBotIcon extends StatelessWidget {
  final double size;
  final Color color;
  final double strokeWidth;

  const CuteAiBotIcon({
    super.key,
    this.size = 26,
    this.color = Colors.white,
    this.strokeWidth = 2.2,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _CuteAiBotPainter(color: color, strokeWidth: strokeWidth),
      ),
    );
  }
}

class _CuteAiBotPainter extends CustomPainter {
  final Color color;
  final double strokeWidth;

  _CuteAiBotPainter({required this.color, required this.strokeWidth});

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 100.0;
    final sy = size.height / 100.0;

    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // 1. Two Antennas on top with circular caps
    // Left antenna
    canvas.drawLine(Offset(38 * s, 26 * sy), Offset(38 * s, 17 * sy), paint);
    canvas.drawCircle(Offset(38 * s, 12.5 * sy), 4.2 * s, paint);

    // Right antenna
    canvas.drawLine(Offset(62 * s, 26 * sy), Offset(62 * s, 17 * sy), paint);
    canvas.drawCircle(Offset(62 * s, 12.5 * sy), 4.2 * s, paint);

    // 2. Ears (Left and Right rounded side tabs)
    final leftEar = Path()
      ..moveTo(21 * s, 44 * sy)
      ..lineTo(16 * s, 44 * sy)
      ..arcToPoint(Offset(12 * s, 48 * sy), radius: Radius.circular(4 * s))
      ..lineTo(12 * s, 54 * sy)
      ..arcToPoint(Offset(16 * s, 58 * sy), radius: Radius.circular(4 * s))
      ..lineTo(21 * s, 58 * sy);
    canvas.drawPath(leftEar, paint);

    final rightEar = Path()
      ..moveTo(79 * s, 44 * sy)
      ..lineTo(84 * s, 44 * sy)
      ..arcToPoint(Offset(88 * s, 48 * sy), radius: Radius.circular(4 * s))
      ..lineTo(88 * s, 54 * sy)
      ..arcToPoint(Offset(84 * s, 58 * sy), radius: Radius.circular(4 * s))
      ..lineTo(79 * s, 58 * sy);
    canvas.drawPath(rightEar, paint);

    // 3. Head + Speech Bubble Tail
    final headPath = Path()
      ..moveTo(35 * s, 26 * sy)
      ..lineTo(65 * s, 26 * sy)
      ..arcToPoint(Offset(79 * s, 40 * sy), radius: Radius.circular(14 * s))
      ..lineTo(79 * s, 62 * sy)
      ..arcToPoint(Offset(65 * s, 76 * sy), radius: Radius.circular(14 * s))
      ..lineTo(44 * s, 76 * sy)
      ..lineTo(44 * s, 92 * sy)
      ..lineTo(29 * s, 76 * sy)
      ..arcToPoint(Offset(21 * s, 68 * sy), radius: Radius.circular(10 * s))
      ..lineTo(21 * s, 40 * sy)
      ..arcToPoint(Offset(35 * s, 26 * sy), radius: Radius.circular(14 * s))
      ..close();
    canvas.drawPath(headPath, paint);

    // 4. Smiling Eyes (Happy closed eye curves)
    final eyePaint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth * 1.3
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final leftEye = Path()
      ..moveTo(36 * s, 47 * sy)
      ..quadraticBezierTo(42.5 * s, 39 * sy, 49 * s, 47 * sy);
    canvas.drawPath(leftEye, eyePaint);

    final rightEye = Path()
      ..moveTo(51 * s, 47 * sy)
      ..quadraticBezierTo(57.5 * s, 39 * sy, 64 * s, 47 * sy);
    canvas.drawPath(rightEye, eyePaint);

    // 5. Smiling Mouth
    final mouthPaint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth * 1.15
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final mouth = Path()
      ..moveTo(38 * s, 60.5 * sy)
      ..quadraticBezierTo(50 * s, 67.5 * sy, 62 * s, 60.5 * sy);
    canvas.drawPath(mouth, mouthPaint);
  }

  @override
  bool shouldRepaint(covariant _CuteAiBotPainter oldDelegate) {
    return oldDelegate.color != color || oldDelegate.strokeWidth != strokeWidth;
  }
}

// ─── Curved Notch Bottom Navigation Bar (Fluid Cutout & Floating Circle) ────
class GlassBottomNavigation extends StatefulWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;

  const GlassBottomNavigation({
    super.key,
    required this.currentIndex,
    required this.onTap,
  });

  @override
  State<GlassBottomNavigation> createState() => _GlassBottomNavigationState();
}

class _GlassBottomNavigationState extends State<GlassBottomNavigation>
    with TickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _positionAnimation;
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    );
    _positionAnimation = Tween<double>(
      begin: widget.currentIndex.toDouble(),
      end: widget.currentIndex.toDouble(),
    ).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOutCubic),
    );

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 450),
    );
    _pulseAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeOutQuad),
    );

    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        _pulseController.forward(from: 0.0);
      }
    });
  }

  @override
  void didUpdateWidget(covariant GlassBottomNavigation oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.currentIndex != oldWidget.currentIndex) {
      final start = _positionAnimation.value;
      final end = widget.currentIndex.toDouble();
      _pulseController.reset();
      _positionAnimation = Tween<double>(begin: start, end: end).animate(
        CurvedAnimation(parent: _controller, curve: Curves.easeInOutCubic),
      );
      _controller.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final langProvider = Provider.of<LanguageProvider>(context);

    final barColor = isDark ? ZankoColors.darkCard : ZankoColors.card;
    final borderColor =
        isDark ? ZankoColors.darkBorder : const Color(0xFFE2E8F0);
    final inactiveColor = isDark
        ? ZankoColors.darkTextSecondary
        : ZankoColors.textSecondary;

    const double barHeight = 54.0;
    const double barTop = 14.0;
    const double scoopDepth = 22.0;
    const double scoopWidth = 62.0;
    const double circleSize = 44.0;
    const double circleCenterY = 15.0;
    const double horizontalInset = 16.0;

    return Container(
      margin: const EdgeInsets.only(left: 16, right: 16, bottom: 10),
      height: barHeight + barTop,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final totalWidth = constraints.maxWidth;
          final availableWidth = totalWidth - (2 * horizontalInset);
          final tabWidth = availableWidth / 5.0;

          double getTabCenterX(double pos) {
            if (isRtl) {
              return totalWidth - horizontalInset - tabWidth * (pos + 0.5);
            }
            return horizontalInset + tabWidth * (pos + 0.5);
          }

          return AnimatedBuilder(
            animation: Listenable.merge([_controller, _pulseController]),
            builder: (context, child) {
              final currentPos = _positionAnimation.value;
              final activeX = getTabCenterX(currentPos);
              final chatProximity =
                  (1.0 - (currentPos - 2.0).abs()).clamp(0.0, 1.0);
              final effectiveCircleSize = circleSize - (10.0 * chatProximity);
              final effectiveCircleCenterY =
                  circleCenterY + (17.0 * chatProximity);
              final effectiveScoopDepth = scoopDepth * (1.0 - chatProximity);

              // Dynamic Hop Arc & Squash/Stretch Physics
              final t = Curves.easeInOutCubic.transform(_controller.value);
              final hop = math.sin(t * math.pi);
              final hopY = -5.0 * hop;
              final stretchX = 1.0 + (hop * 0.10);
              final stretchY = 1.0 - (hop * 0.06);

              // Landing Aura Pulse (only visible while actively pulsing)
              final isPulsing = _pulseController.isAnimating;
              final pulseVal = _pulseAnimation.value;
              final pulseScale = 1.0 + (pulseVal * 0.38);
              final pulseOpacity =
                  isPulsing ? (1.0 - pulseVal).clamp(0.0, 1.0) : 0.0;

              return Stack(
                clipBehavior: Clip.none,
                children: [
                  // 1. Organic Curved Notch Background with Continuous Tangents
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _CurvedNotchPainter(
                        activeX: activeX,
                        backgroundColor: barColor,
                        borderColor: borderColor,
                        barTop: barTop,
                        scoopWidth: scoopWidth,
                        scoopDepth: effectiveScoopDepth,
                        cornerRadius: 24.0,
                      ),
                    ),
                  ),

                  // 2. Tab Navigation Items with Reactive Motion
                  Positioned(
                    left: horizontalInset,
                    right: horizontalInset,
                    top: barTop,
                    bottom: 0,
                    child: Row(
                      children: List.generate(5, (index) {
                        final tabIndex = index;
                        final dist = (currentPos - tabIndex).abs();
                        final activeRatio = (1.0 - dist.clamp(0.0, 1.0));
                        final inactiveOpacity = dist.clamp(0.0, 1.0);

                        final labelColor = Color.lerp(
                          inactiveColor,
                          isDark
                              ? const Color(0xFF38BDF8)
                              : const Color(0xFF0A63D8),
                          activeRatio,
                        )!;

                        final fontWeight = activeRatio > 0.55
                            ? FontWeight.w700
                            : FontWeight.w500;

                        return Expanded(
                          child: GestureDetector(
                            onTap: () {
                              HapticFeedback.lightImpact();
                              widget.onTap(tabIndex);
                            },
                            behavior: HitTestBehavior.opaque,
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                SizedBox(
                                  height: 22,
                                  child: Center(
                                    child: Transform.translate(
                                      offset: Offset(
                                        0,
                                        (1.0 - inactiveOpacity) * 4.0,
                                      ),
                                      child: Opacity(
                                        opacity: inactiveOpacity,
                                        child: _buildNavIcon(
                                          tabIndex,
                                          color: inactiveColor,
                                          isSelected: false,
                                          isDark: isDark,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Transform.translate(
                                  offset: Offset(0, -2.0 * activeRatio),
                                  child: Transform.scale(
                                    scale: 1.0 + (activeRatio * 0.08),
                                    child: Text(
                                      _getNavLabel(tabIndex, langProvider),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontFamily:
                                            langProvider.fontFamily ??
                                            'DroidKufi',
                                        fontFamilyFallback: const [
                                          'DroidKufi',
                                          'Plus Jakarta Sans',
                                        ],
                                        fontSize: 10.5,
                                        fontWeight: fontWeight,
                                        color: labelColor,
                                        height: 1.15,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 5),
                              ],
                            ),
                          ),
                        );
                      }),
                    ),
                  ),

                  // 3. Gliding Elevated Floating Circle with Hopping Arc & 3D Spring
                  Positioned(
                    left: activeX - (effectiveCircleSize / 2.0),
                    top: (effectiveCircleCenterY - (effectiveCircleSize / 2.0)) +
                        (hopY * (1.0 - chatProximity * 0.6)),
                    width: effectiveCircleSize,
                    height: effectiveCircleSize,
                    child: Stack(
                      alignment: Alignment.center,
                      clipBehavior: Clip.none,
                      children: [
                        // Landing Ripple Aura Wave
                        if (pulseOpacity > 0.02)
                          Transform.scale(
                            scale: pulseScale,
                            child: Opacity(
                              opacity: pulseOpacity * 0.45,
                              child: Container(
                                width: effectiveCircleSize,
                                height: effectiveCircleSize,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: const Color(0xFF168DFF),
                                    width: 1.5,
                                  ),
                                ),
                              ),
                            ),
                          ),

                        // Physical Morphing & Hopping Circle
                        Transform.scale(
                          scaleX: stretchX,
                          scaleY: stretchY,
                          child: GestureDetector(
                            onTap: () {
                              HapticFeedback.lightImpact();
                              widget.onTap(widget.currentIndex);
                            },
                            behavior: HitTestBehavior.opaque,
                            child: Container(
                              width: effectiveCircleSize,
                              height: effectiveCircleSize,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: const Color(0xFF0A63D8),
                                border: Border.all(
                                  color: Colors.white.withValues(
                                    alpha: isDark ? 0.35 : 0.60,
                                  ),
                                  width: 1.8,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFF0A63D8).withValues(
                                      alpha: isDark ? 0.50 : 0.38,
                                    ),
                                    blurRadius: 14,
                                    offset: const Offset(0, 4),
                                  ),
                                  BoxShadow(
                                    color: Colors.black.withValues(
                                      alpha: isDark ? 0.30 : 0.10,
                                    ),
                                    blurRadius: 6,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Center(
                                child: AnimatedSwitcher(
                                  duration: const Duration(milliseconds: 350),
                                  transitionBuilder: (child, anim) {
                                    final curved = CurvedAnimation(
                                      parent: anim,
                                      curve: Curves.easeOutBack,
                                    );
                                    return ScaleTransition(
                                      scale: Tween<double>(
                                        begin: 0.55,
                                        end: 1.0,
                                      ).animate(curved),
                                      child: FadeTransition(
                                        opacity: anim,
                                        child: RotationTransition(
                                          turns: Tween<double>(
                                            begin: -0.06,
                                            end: 0.0,
                                          ).animate(curved),
                                          child: child,
                                        ),
                                      ),
                                    );
                                  },
                                  child: KeyedSubtree(
                                    key: ValueKey<int>(widget.currentIndex),
                                    child: _buildNavIcon(
                                      widget.currentIndex,
                                      color: Colors.white,
                                      isSelected: true,
                                      isDark: isDark,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildNavIcon(
    int index, {
    required Color color,
    required bool isSelected,
    required bool isDark,
  }) {
    switch (index) {
      case 0:
        return HugeIcon(
          icon: HugeIcons.strokeRoundedHome01,
          color: color,
          size: isSelected ? 22 : 20,
        );
      case 1:
        return HugeIcon(
          icon: HugeIcons.strokeRoundedBook02,
          color: color,
          size: isSelected ? 22 : 20,
        );
      case 2:
        return CuteAiBotIcon(
          size: isSelected ? 23 : 20,
          color: color,
          strokeWidth: isSelected ? 2.1 : 1.8,
        );
      case 3:
        return HugeIcon(
          icon: HugeIcons.strokeRoundedMortarboard02,
          color: color,
          size: isSelected ? 22 : 20,
        );
      case 4:
      default:
        return HugeIcon(
          icon: HugeIcons.strokeRoundedUser,
          color: color,
          size: isSelected ? 22 : 20,
        );
    }
  }

  String _getNavLabel(int index, LanguageProvider langProvider) {
    switch (index) {
      case 0:
        return langProvider.translate('nav_home');
      case 1:
        return langProvider.translate('nav_courses');
      case 2:
        return langProvider.translate('nav_ai_teacher');
      case 3:
        return langProvider.translate('zankoline');
      case 4:
      default:
        return langProvider.translate('nav_profile');
    }
  }
}

// ─── Organic Curved Notch Painter with Continuous Tangent Béziers ───────────
class _CurvedNotchPainter extends CustomPainter {
  final double activeX;
  final Color backgroundColor;
  final Color borderColor;
  final double barTop;
  final double scoopWidth;
  final double scoopDepth;
  final double cornerRadius;

  const _CurvedNotchPainter({
    required this.activeX,
    required this.backgroundColor,
    required this.borderColor,
    this.barTop = 16.0,
    this.scoopWidth = 66.0,
    this.scoopDepth = 24.0,
    this.cornerRadius = 24.0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final r = cornerRadius;
    final halfScoop = scoopWidth / 2.0;

    final path = Path();
    path.moveTo(r, barTop);

    final x0 = activeX - halfScoop;
    final x1 = activeX + halfScoop;

    final startX = math.max(r, x0);
    final endX = math.min(w - r, x1);

    if (startX > r) {
      path.lineTo(startX, barTop);
    }

    // Mathematical smooth continuous S-curve with zero-slope entry and exit tangents
    final controlW = (endX - startX) * 0.22;
    path.cubicTo(
      startX + controlW,
      barTop,
      activeX - controlW * 1.3,
      barTop + scoopDepth,
      activeX,
      barTop + scoopDepth,
    );
    path.cubicTo(
      activeX + controlW * 1.3,
      barTop + scoopDepth,
      endX - controlW,
      barTop,
      endX,
      barTop,
    );

    if (endX < w - r) {
      path.lineTo(w - r, barTop);
    }

    // Rounded rectangle perimeter
    path.arcToPoint(Offset(w, barTop + r), radius: Radius.circular(r));
    path.lineTo(w, h - r);
    path.arcToPoint(Offset(w - r, h), radius: Radius.circular(r));
    path.lineTo(r, h);
    path.arcToPoint(Offset(0, h - r), radius: Radius.circular(r));
    path.lineTo(0, barTop + r);
    path.arcToPoint(Offset(r, barTop), radius: Radius.circular(r));
    path.close();

    // Ambient drop shadow
    canvas.drawShadow(
      path,
      Colors.black.withValues(alpha: 0.08),
      14,
      true,
    );

    // Background fill
    final fillPaint = Paint()
      ..color = backgroundColor
      ..style = PaintingStyle.fill;
    canvas.drawPath(path, fillPaint);

    // Border stroke
    final borderPaint = Paint()
      ..color = borderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    canvas.drawPath(path, borderPaint);
  }

  @override
  bool shouldRepaint(covariant _CurvedNotchPainter oldDelegate) {
    return oldDelegate.activeX != activeX ||
        oldDelegate.backgroundColor != backgroundColor ||
        oldDelegate.borderColor != borderColor;
  }
}

// ─── Glass Button Widget ───────────────────────────────────────────────────
class GlassButton extends StatelessWidget {
  final Widget child;
  final VoidCallback onTap;
  final double size;

  const GlassButton({
    super.key,
    required this.child,
    required this.onTap,
    this.size = 40,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: isDark ? ZankoColors.darkCard : Colors.white,
          shape: BoxShape.circle,
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.12)
                : const Color(0xFFF0F0F6),
          ),
          boxShadow: isDark ? [] : ZankoShadows.card,
        ),
        child: Center(child: child),
      ),
    );
  }
}
