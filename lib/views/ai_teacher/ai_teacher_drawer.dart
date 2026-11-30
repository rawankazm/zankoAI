import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:provider/provider.dart';
import '../../services/auth_service.dart';
import '../../services/ai_teacher_voice_service.dart';
import '../../services/language_provider.dart';
import '../../theme.dart';
import '../../widgets/apple_ui_components.dart';
import '../homework/homework_solver_screen.dart';
import '../quiz/ai_exam_generator_screen.dart';
import '../flashcards/flashcards_screen.dart';
import '../notes/notes_screen.dart';
import '../payment/vip_upgrade_sheet.dart';
import 'kurdish_voice_tutor_screen.dart';

/// Callback when the user selects a mode or tool from the drawer.
typedef DrawerResultCallback = void Function({
  required int modeIndex,
  String? action,
  String? langMode,
});

/// Modern, compact, flat-styled menu drawer for AI Teacher.
class AiTeacherDrawer extends StatefulWidget {
  final int currentModeIndex;
  final String currentLangMode;
  final DrawerResultCallback onResult;

  const AiTeacherDrawer({
    super.key,
    required this.currentModeIndex,
    required this.currentLangMode,
    required this.onResult,
  });

  @override
  State<AiTeacherDrawer> createState() => _AiTeacherDrawerState();
}

class _AiTeacherDrawerState extends State<AiTeacherDrawer> {
  final AiTeacherVoiceService _voiceService = AiTeacherVoiceService();

  void _selectAction(String action) {
    HapticFeedback.lightImpact();
    Navigator.of(context).pop();
    widget.onResult(
      modeIndex: widget.currentModeIndex,
      action: action,
      langMode: 'auto',
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final lang = Provider.of<LanguageProvider>(context);
    final authService = Provider.of<AuthService>(context);
    final isVip = authService.currentUser?.isVip ?? false;

    final bgColor = isDark ? const Color(0xFF0F141C) : Colors.white;
    final surfaceColor =
        isDark ? const Color(0xFF161E2B) : const Color(0xFFF8FAFC);
    final borderColor =
        isDark ? const Color(0xFF222D3E) : const Color(0xFFE2E8F0);

    return Drawer(
      width: MediaQuery.of(context).size.width,
      backgroundColor: bgColor,
      elevation: 0,
      shape: const RoundedRectangleBorder(),
      child: SafeArea(
        child: Column(
          children: [
            _buildDrawerHeader(isDark, lang, isVip, surfaceColor, borderColor),
            Divider(height: 1, color: borderColor),

            Expanded(
              child: ListView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                children: [
                  // Smart Tools (Grouped card)
                  _buildSectionHeader(lang.translate('filter_tools'), isDark),
                  const SizedBox(height: 8),
                  _buildToolsGroup(isDark, lang, surfaceColor, borderColor),

                  const SizedBox(height: 18),

                  // 4. Voice Controls
                  _buildSectionHeader(
                    lang.translate('section_voice_title'),
                    isDark,
                  ),
                  const SizedBox(height: 8),
                  _buildVoiceControls(isDark, lang, surfaceColor, borderColor),
                ],
              ),
            ),

            if (!isVip) _buildVipFooter(isDark, lang),
          ],
        ),
      ),
    );
  }

  Widget _buildDrawerHeader(
    bool isDark,
    LanguageProvider lang,
    bool isVip,
    Color surfaceColor,
    Color borderColor,
  ) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: ZankoColors.primary,
              borderRadius: BorderRadius.circular(13),
            ),
            child: const Center(
              child: CuteAiBotIcon(size: 22, color: Colors.white, strokeWidth: 2),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        lang.translate('ai_tutor'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.w800,
                          color: isDark
                              ? Colors.white
                              : const Color(0xFF0F172A),
                          letterSpacing: -0.3,
                        ),
                      ),
                    ),
                    if (isVip) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF59E0B).withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text(
                          'VIP',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFFD97706),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: const BoxDecoration(
                        color: Color(0xFF10B981),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      lang.translate('mode_active_badge'),
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: isDark
                            ? const Color(0xFF94A3B8)
                            : const Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          InkWell(
            onTap: () => Navigator.of(context).pop(),
            borderRadius: BorderRadius.circular(12),
            child: Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: surfaceColor,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: borderColor),
              ),
              child: Center(
                child: HugeIcon(
                  icon: HugeIcons.strokeRoundedCancel01,
                  color: isDark ? Colors.white70 : const Color(0xFF64748B),
                  size: 17,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title, bool isDark) {
    return Text(
      title,
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.2,
        color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
      ),
    );
  }

  String _stripEmojis(String text) {
    return text
        .replaceAll(
          RegExp(
            r'[\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}\u{FE0F}\u{200D}]',
            unicode: true,
          ),
          '',
        )
        .replaceAll(RegExp(r'\s{2,}'), ' ')
        .trim();
  }

  Widget _buildToolsGroup(
    bool isDark,
    LanguageProvider lang,
    Color surfaceColor,
    Color borderColor,
  ) {
    final tools = <
        ({
          String title,
          String desc,
          dynamic icon,
          Color color,
          VoidCallback onTap,
        })>[
      (
        title: lang.translate('tool_homework_title'),
        desc: lang.translate('tool_homework_sub'),
        icon: HugeIcons.strokeRoundedBookOpen01,
        color: ZankoColors.primary,
        onTap: () {
          Navigator.of(context).pop();
          Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const HomeworkSolverScreen()),
          );
        },
      ),
      (
        title: lang.translate('tool_exam_title'),
        desc: lang.translate('tool_exam_sub'),
        icon: HugeIcons.strokeRoundedTask01,
        color: const Color(0xFF10B981),
        onTap: () {
          Navigator.of(context).pop();
          Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const AiExamGeneratorScreen()),
          );
        },
      ),
      (
        title: lang.translate('tool_voice_title'),
        desc: lang.translate('tool_voice_sub'),
        icon: HugeIcons.strokeRoundedMic01,
        color: const Color(0xFF8B5CF6),
        onTap: () {
          Navigator.of(context).pop();
          Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const KurdishVoiceTutorScreen()),
          );
        },
      ),
      (
        title: lang.translate('tool_camera_title'),
        desc: lang.translate('tool_camera_sub'),
        icon: HugeIcons.strokeRoundedCamera01,
        color: const Color(0xFF0284C7),
        onTap: () => _selectAction('camera'),
      ),
      (
        title: lang.translate('tool_pdf_title'),
        desc: lang.translate('tool_pdf_sub'),
        icon: HugeIcons.strokeRoundedDocumentCode,
        color: const Color(0xFFFF3B30),
        onTap: () => _selectAction('pdf'),
      ),
      (
        title: lang.translate('tool_flashcard_title'),
        desc: lang.translate('tool_flashcard_sub'),
        icon: HugeIcons.strokeRoundedLayers01,
        color: const Color(0xFFF59E0B),
        onTap: () {
          Navigator.of(context).pop();
          Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const FlashcardsScreen()),
          );
        },
      ),
      (
        title: lang.translate('tool_notes_title'),
        desc: lang.translate('tool_notes_sub'),
        icon: HugeIcons.strokeRoundedNote01,
        color: const Color(0xFF0EA5E9),
        onTap: () {
          Navigator.of(context).pop();
          Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const NotesScreen()),
          );
        },
      ),
    ];

    final chevron = lang.isRtl
        ? HugeIcons.strokeRoundedArrowLeft01
        : HugeIcons.strokeRoundedArrowRight01;

    final gridTools = tools.take(6).toList();
    final bottomTool = tools.last;

    return Column(
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            const spacing = 8.0;
            final cardWidth = (constraints.maxWidth - spacing) / 2;

            return Wrap(
              spacing: spacing,
              runSpacing: spacing,
              children: gridTools.map((t) {
                return SizedBox(
                  width: cardWidth,
                  child: Material(
                    color: surfaceColor,
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      onTap: () {
                        HapticFeedback.lightImpact();
                        t.onTap();
                      },
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        padding: const EdgeInsets.all(11),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: borderColor),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Container(
                                  width: 32,
                                  height: 32,
                                  decoration: BoxDecoration(
                                    color: t.color.withValues(alpha: 0.13),
                                    borderRadius: BorderRadius.circular(9),
                                  ),
                                  child: Center(
                                    child: HugeIcon(
                                      icon: t.icon,
                                      color: t.color,
                                      size: 16,
                                    ),
                                  ),
                                ),
                                HugeIcon(
                                  icon: chevron,
                                  color: isDark
                                      ? Colors.white24
                                      : const Color(0xFFCBD5E1),
                                  size: 14,
                                ),
                              ],
                            ),
                            const SizedBox(height: 9),
                            Text(
                              _stripEmojis(t.title),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                height: 1.25,
                                fontWeight: FontWeight.w700,
                                color: isDark
                                    ? Colors.white
                                    : const Color(0xFF1E293B),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            );
          },
        ),
        const SizedBox(height: 8),
        Material(
          color: surfaceColor,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            onTap: () {
              HapticFeedback.lightImpact();
              bottomTool.onTap();
            },
            borderRadius: BorderRadius.circular(14),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: borderColor),
              ),
              child: Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: bottomTool.color.withValues(alpha: 0.13),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Center(
                      child: HugeIcon(
                        icon: bottomTool.icon,
                        color: bottomTool.color,
                        size: 16,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _stripEmojis(bottomTool.title),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: isDark ? Colors.white : const Color(0xFF1E293B),
                      ),
                    ),
                  ),
                  HugeIcon(
                    icon: chevron,
                    color: isDark ? Colors.white30 : const Color(0xFF94A3B8),
                    size: 15,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildVoiceControls(
    bool isDark,
    LanguageProvider lang,
    Color surfaceColor,
    Color borderColor,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      lang.translate('voice_auto_read'),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: isDark ? Colors.white : const Color(0xFF1E293B),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      lang.translate('voice_auto_read_sub'),
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark
                            ? Colors.white54
                            : const Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
              Transform.scale(
                scale: 0.85,
                child: Switch.adaptive(
                  value: _voiceService.autoReadEnabled,
                  activeThumbColor: ZankoColors.primary,
                  activeTrackColor: ZankoColors.primary.withValues(alpha: 0.5),
                  onChanged: (val) {
                    setState(() => _voiceService.setAutoRead(val));
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Divider(height: 1, color: borderColor),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  lang.translate('voice_speed'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white70 : const Color(0xFF334155),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [0.75, 1.0, 1.25].map((speed) {
                  final isCurrent =
                      (_voiceService.playbackSpeed - speed).abs() < 0.05;
                  return Padding(
                    padding: const EdgeInsetsDirectional.only(start: 6),
                    child: InkWell(
                      onTap: () {
                        setState(() => _voiceService.setSpeed(speed));
                      },
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: isCurrent
                              ? ZankoColors.primary
                              : (isDark
                                  ? const Color(0xFF222D3E)
                                  : const Color(0xFFEEF3FA)),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '${speed}x',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: isCurrent
                                ? FontWeight.bold
                                : FontWeight.w600,
                            color: isCurrent
                                ? Colors.white
                                : (isDark
                                    ? Colors.white60
                                    : const Color(0xFF475569)),
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildVipFooter(bool isDark, LanguageProvider lang) {
    final chevron = lang.isRtl
        ? HugeIcons.strokeRoundedArrowLeft01
        : HugeIcons.strokeRoundedArrowRight01;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
      child: Material(
        color: ZankoColors.primary,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: () {
            Navigator.of(context).pop();
            VipUpgradeSheet.show(context);
          },
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Center(
                    child: Icon(
                      Icons.workspace_premium_rounded,
                      color: Colors.white,
                      size: 19,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _stripEmojis(lang.translate('vip_promo_title')),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        lang.translate('vip_promo_sub'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10.5,
                          color: Colors.white.withValues(alpha: 0.85),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                HugeIcon(
                  icon: chevron,
                  size: 16,
                  color: Colors.white,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
