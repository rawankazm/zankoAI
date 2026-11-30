import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:image_picker/image_picker.dart';
import 'package:record/record.dart';
import 'package:path_provider/path_provider.dart';
import '../../services/language_provider.dart';
import '../../services/ai_service.dart';
import '../../services/auth_service.dart';
import '../../services/database_service.dart';
import '../../services/document_parser_service.dart';
import '../../services/kurdish_tts_service.dart';
import '../../services/ai_teacher_voice_service.dart';
import '../../models/note_model.dart';
import '../../theme.dart';
import 'package:hugeicons/hugeicons.dart';
import '../../widgets/apple_ui_components.dart';
import '../../widgets/ad_banner_widget.dart';
import '../payment/vip_upgrade_sheet.dart';
import '../../utils/math_text_cleaner.dart';
import '../navigation_shell.dart';
import 'ai_teacher_drawer.dart';

class AiTeacherChatScreen extends StatefulWidget {
  final String? initialPrompt;

  const AiTeacherChatScreen({super.key, this.initialPrompt});

  @override
  State<AiTeacherChatScreen> createState() => _AiTeacherChatScreenState();
}

class _AiTeacherChatScreenState extends State<AiTeacherChatScreen> {
  final TextEditingController _controller = TextEditingController();
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final ScrollController _scrollController = ScrollController();
  final List<Map<String, String>> _messages = [];
  bool _isTyping = false;

  // Active Teaching Mode
  int _selectedModeIndex = 0;
  final List<Map<String, dynamic>> _modes = [
    {'title': 'گشتی', 'tag': 'General Academic'},
    {
      'title': 'هاوکێشە و یاساکان',
      'tag': 'Step-by-Step Math & Formula Solver',
    },
    {'title': 'کۆد و IT', 'tag': 'Coding & Computer Science'},
    {'title': 'پزیشکی و دەرمان', 'tag': 'Medicine & Health'},
    {'title': 'کورتکردنەوە', 'tag': 'Summarize & Simplify'},
    {'title': 'تاقیکردنەوە', 'tag': 'Exam Preparation & Prediction'},
  ];

  String _getModeTitle(int index, LanguageProvider lang) {
    switch (index) {
      case 1:
        return lang.translate('mode_math_title');
      case 2:
        return lang.translate('mode_code_title');
      case 3:
        return lang.translate('mode_medical_title');
      case 4:
        return lang.translate('mode_summarize_title');
      case 5:
        return lang.translate('mode_exam_title');
      case 0:
      default:
        return lang.translate('mode_general_title');
    }
  }

  // Quick Math & Formula Symbols
  static const List<String> _mathSymbols = [
    'x²',
    'xⁿ',
    '√',
    '∛',
    '∫',
    'dy/dx',
    'lim',
    'π',
    '±',
    '÷',
    '×',
    'Δ',
    'θ',
    '∞',
    'log',
    'ln',
    'sin',
    'cos',
    'tan',
    '∑',
    '≠',
    '≤',
    '≥',
    '≈',
    'f(x)',
    'λ',
  ];
  bool _showMathToolbar = false;

  void _insertMathSymbol(String symbol) {
    final text = _controller.text;
    final selection = _controller.selection;
    final start = selection.start >= 0 ? selection.start : text.length;
    final end = selection.end >= 0 ? selection.end : text.length;
    final newText = text.replaceRange(start, end, symbol);
    _controller.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: start + symbol.length),
    );
    setState(() {});
  }

  // Real Audio Recording & Speech-to-Text State
  final AudioRecorder _audioRecorder = AudioRecorder();
  String? _recordedVoiceFilePath;
  bool _isRecording = false;
  bool _isTranscribingVoice = false;
  int _recordSeconds = 0;
  Timer? _recordTimer;
  String? _currentlySpeakingMsg;

  // AI Teacher Multilingual & Voice Engine
  final AiTeacherVoiceService _voiceService = AiTeacherVoiceService();
  String _selectedLanguageMode = 'auto'; // 'auto', 'ku', 'ar', 'en'

  @override
  void initState() {
    super.initState();
    _loadChatHistory();
    _loadVoicePreferences();

    KurdishTtsService().isSpeakingNotifier.addListener(_onTtsStateChanged);

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;

      if (widget.initialPrompt != null && widget.initialPrompt!.isNotEmpty) {
        _sendMessage(widget.initialPrompt!);
      }
    });
  }

  Future<void> _loadVoicePreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (mounted) {
        setState(() {
          _selectedLanguageMode =
              prefs.getString('ai_teacher_lang_mode') ?? 'auto';
        });
      }
    } catch (_) {}
  }

  void _onTtsStateChanged() {
    if (!KurdishTtsService().isSpeaking &&
        mounted &&
        _currentlySpeakingMsg != null) {
      setState(() => _currentlySpeakingMsg = null);
    }
  }

  String _formatTime([DateTime? dt]) {
    final now = dt ?? DateTime.now();
    final hour = now.hour == 0
        ? 12
        : (now.hour > 12 ? now.hour - 12 : now.hour);
    final minute = now.minute.toString().padLeft(2, '0');
    final period = now.hour >= 12 ? 'pm' : 'am';
    return '$hour:$minute $period';
  }

  Future<void> _loadChatHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final rawTimestamp = prefs.getInt('ai_chat_saved_time');
    final rawJson = prefs.getString('ai_chat_history');

    if (rawTimestamp != null && rawJson != null) {
      final savedDate = DateTime.fromMillisecondsSinceEpoch(rawTimestamp);
      final daysDiff = DateTime.now().difference(savedDate).inDays;

      if (daysDiff < 7) {
        try {
          final List<dynamic> decoded = jsonDecode(rawJson);
          if (decoded.isNotEmpty && mounted) {
            setState(() {
              _messages.clear();
              for (var item in decoded) {
                final map = Map<String, String>.from(item);
                map['time'] ??= '4:09 pm';
                if (map['role'] == 'assistant' && map['content'] != null) {
                  map['content'] = cleanMathAndDollarSigns(map['content']!);
                }
                _messages.add(map);
              }
            });
            _scrollToBottom();
            return;
          }
        } catch (_) {}
      }
    }

    if (!mounted) return;
    // Default clean welcome message
    final lang = Provider.of<LanguageProvider>(context, listen: false);
    setState(() {
      _messages.clear();
      _messages.add({
        'role': 'assistant',
        'content': lang.translate('ai_welcome'),
        'time': _formatTime(),
      });
    });
  }

  Future<void> _saveChatHistory() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('ai_chat_history', jsonEncode(_messages));
    await prefs.setInt(
      'ai_chat_saved_time',
      DateTime.now().millisecondsSinceEpoch,
    );
  }

  void clearChatHistory() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('ai_chat_history');
    await prefs.remove('ai_chat_saved_time');
    if (!mounted) return;
    final lang = Provider.of<LanguageProvider>(context, listen: false);
    setState(() {
      _messages.clear();
      _messages.add({
        'role': 'assistant',
        'content': lang.translate('ai_welcome'),
        'time': _formatTime(),
      });
    });
  }

  @override
  void dispose() {
    NavigationShell.hideBottomNav.value = false;
    _voiceService.stop();
    KurdishTtsService().isSpeakingNotifier.removeListener(_onTtsStateChanged);
    KurdishTtsService().stop();
    _recordTimer?.cancel();
    _audioRecorder.dispose();
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _startVoiceRecording() async {
    try {
      if (await _audioRecorder.hasPermission()) {
        final tempDir = await getTemporaryDirectory();
        final path =
            '${tempDir.path}/chat_voice_${DateTime.now().millisecondsSinceEpoch}.m4a';

        await _audioRecorder.start(
          const RecordConfig(encoder: AudioEncoder.aacLc),
          path: path,
        );

        HapticFeedback.mediumImpact();
        setState(() {
          _recordedVoiceFilePath = path;
          _isRecording = true;
          _recordSeconds = 0;
        });

        _recordTimer?.cancel();
        _recordTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
          if (mounted) {
            setState(() {
              _recordSeconds++;
            });
          }
        });
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'ڕێگەپێدانی مایکرۆفۆن پێویستە بۆ تۆمارکردنی دەنگ 🎙️',
              ),
              backgroundColor: ZankoColors.error,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('هەڵە لە دەستپێکردنی تۆمار: $e')),
        );
      }
    }
  }

  Future<void> _stopAndTranscribeVoice() async {
    _recordTimer?.cancel();
    final filePath = _recordedVoiceFilePath;
    final aiService = Provider.of<AiService>(context, listen: false);

    setState(() {
      _isRecording = false;
      _isTranscribingVoice = true;
    });

    HapticFeedback.mediumImpact();

    try {
      if (_recordSeconds < 1) {
        await Future.delayed(const Duration(milliseconds: 600));
      }
      final path = await _audioRecorder.stop();
      final targetPath = path ?? filePath;

      if (targetPath != null) {
        final file = File(targetPath);
        if (await file.exists()) {
          final bytes = await file.readAsBytes();

          final transcript = await aiService.transcribeAudio(
            bytes,
            'voice_chat.m4a',
            mimeType: 'audio/mp4',
          );

          if (mounted) {
            setState(() {
              _isTranscribingVoice = false;
            });

            if (transcript.trim().isNotEmpty) {
              _sendMessage(transcript.trim());
            } else {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    'نەتوانرا دەنگەکە ببیسترێت، تکایە دووبارە بڵێوە.',
                  ),
                ),
              );
            }
          }

          // Clean up temp file
          try {
            await file.delete();
          } catch (_) {}
          return;
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('هەڵە لە نوسینەوەی دەنگ: $e')));
      }
    }

    if (mounted) {
      setState(() {
        _isTranscribingVoice = false;
      });
    }
  }

  Future<void> _cancelVoiceRecording() async {
    _recordTimer?.cancel();
    final filePath = _recordedVoiceFilePath;

    setState(() {
      _isRecording = false;
      _recordSeconds = 0;
    });

    HapticFeedback.lightImpact();

    try {
      await _audioRecorder.stop();
      if (filePath != null) {
        final file = File(filePath);
        if (await file.exists()) {
          try {
            await file.delete();
          } catch (_) {}
        }
      }
    } catch (_) {}
  }

  void _scrollToBottom() {
    if (NavigationShell.hideBottomNav.value) {
      NavigationShell.hideBottomNav.value = false;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _sendMessage(String text) async {
    if (text.trim().isEmpty) return;

    final aiService = Provider.of<AiService>(context, listen: false);
    final authService = Provider.of<AuthService>(context, listen: false);
    final isVip = authService.currentUser?.isVip ?? false;
    final isPendingVip = authService.currentUser?.isPendingVip ?? false;
    final timestamp = _formatTime();

    setState(() {
      _messages.add({'role': 'user', 'content': text, 'time': timestamp});
      _isTyping = true;
    });

    _controller.clear();
    _scrollToBottom();
    await _saveChatHistory();

    try {
      if (!mounted) return;
      final lang = Provider.of<LanguageProvider>(context, listen: false);
      final welcomeText = lang.translate('ai_welcome');
      final historyToSend = _messages
          .sublist(0, _messages.length - 1)
          .where(
            (m) =>
                m['content'] != welcomeText &&
                (m['role'] == 'user' || m['role'] == 'assistant'),
          )
          .toList();

      final effectiveLang = _selectedLanguageMode == 'auto'
          ? lang.languageCode
          : _selectedLanguageMode;

      final modePrefix = _selectedModeIndex != 0
          ? (lang.isEnglish
              ? "[Mode: ${_modes[_selectedModeIndex]['tag']}]\n[Language: ${effectiveLang.toUpperCase()}]\n"
              : (lang.isArabic
                  ? "[الوضع: ${_modes[_selectedModeIndex]['tag']}]\n[اللغة: ${effectiveLang.toUpperCase()}]\n"
                  : "[تایبەتمەندی: ${_modes[_selectedModeIndex]['tag']}]\n[زمان: ${effectiveLang.toUpperCase()}]\n"))
          : (lang.isEnglish
              ? "[Language: ${effectiveLang.toUpperCase()}]\n"
              : (lang.isArabic
                  ? "[اللغة: ${effectiveLang.toUpperCase()}]\n"
                  : "[زمان: ${effectiveLang.toUpperCase()}]\n"));

      final response = await aiService.askTeacher(
        modePrefix + text,
        historyToSend,
        isVip: isVip,
        isPendingVip: isPendingVip,
      );
      final cleanResponse = cleanMathAndDollarSigns(response);

      if (mounted) {
        final answerId = 'msg_${cleanResponse.hashCode}';
        setState(() {
          _isTyping = false;
          _messages.add({
            'role': 'assistant',
            'content': cleanResponse,
            'time': _formatTime(),
            'id': answerId,
          });
        });
        await _saveChatHistory();
        _scrollToBottom();

        // Autoplay if enabled (Prompt 37 Section 22)
        if (_voiceService.autoReadEnabled) {
          _voiceService.readAloud(
            answerId: answerId,
            text: cleanResponse,
            language: _selectedLanguageMode,
          );
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _messages.add({
            'role': 'assistant',
            'content':
                '⚠️ ببورە، کێشەیەک لە پەیوەندی بە سێرڤەر ڕوویدا. تکایە دووبارە پرسیارەکەت بنووسەوە.',
            'time': _formatTime(),
          });
          _isTyping = false;
        });
        await _saveChatHistory();
        _scrollToBottom();
      }
    }
  }

  Future<void> _pickAndSolveImage({
    ImageSource source = ImageSource.gallery,
  }) async {
    try {
      final picker = ImagePicker();
      final image = await picker.pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 82,
      );
      if (image == null) return;

      final bytes = await image.readAsBytes();
      if (!mounted) return;
      _showImagePreviewAndNoteSheet(bytes, image.name);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('نەتوانرا وێنەکە باربکرێت: $e')));
      }
    }
  }

  void _showImagePreviewAndNoteSheet(Uint8List bytes, String imageName) {
    final noteController = TextEditingController(text: _controller.text.trim());
    final isMathMode = _selectedModeIndex == 1;
    final lang = Provider.of<LanguageProvider>(context, listen: false);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF161922),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 16,
                bottom: MediaQuery.of(context).viewInsets.bottom + 20,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Grab handle
                    Center(
                      child: Container(
                        width: 44,
                        height: 4.5,
                        decoration: BoxDecoration(
                          color: Colors.white24,
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Sheet Header
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: ZankoColors.primary.withValues(alpha: 0.15),
                            shape: BoxShape.circle,
                          ),
                          child: HugeIcon(
                            icon: isMathMode
                                ? HugeIcons.strokeRoundedAnalytics01
                                : HugeIcons.strokeRoundedImage01,
                            color: ZankoColors.primary,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isMathMode
                                    ? (lang.isEnglish
                                        ? 'Formula Analysis in Image 📐'
                                        : (lang.isArabic
                                            ? 'تحليل المعادلة في الصورة 📐'
                                            : 'شیکاری هاوکێشەی ناو وێنە 📐'))
                                    : (lang.isEnglish
                                        ? 'Send Image with Note 📷'
                                        : (lang.isArabic
                                            ? 'إرسال صورة مع ملاحظة 📷'
                                            : 'ناردنی وێنە لەگەڵ تێبینی 📷')),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                imageName,
                                style: const TextStyle(
                                  color: Colors.white54,
                                  fontSize: 12,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const HugeIcon(
                            icon: HugeIcons.strokeRoundedCancelCircle,
                            color: Colors.white38,
                            size: 22,
                          ),
                          onPressed: () => Navigator.pop(sheetCtx),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Image Thumbnail Card
                    Container(
                      height: 170,
                      decoration: BoxDecoration(
                        color: const Color(0xFF0F1117),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: ZankoColors.primary.withValues(alpha: 0.25),
                          width: 1.2,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Image.memory(
                            bytes,
                            fit: BoxFit.contain,
                            width: double.infinity,
                            height: double.infinity,
                          ),
                          Positioned(
                            bottom: 8,
                            right: 8,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.7),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                '${(bytes.lengthInBytes / 1024).toStringAsFixed(1)} KB',
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Quick prompt suggestion chips
                    SizedBox(
                      height: 32,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: lang.isEnglish
                            ? [
                                _buildQuickPromptChip(
                                  '📐 Step-by-step solution',
                                  noteController,
                                  setSheetState,
                                ),
                                _buildQuickPromptChip(
                                  '🎯 Final answer only',
                                  noteController,
                                  setSheetState,
                                ),
                                _buildQuickPromptChip(
                                  '🌐 Translate to English',
                                  noteController,
                                  setSheetState,
                                ),
                                _buildQuickPromptChip(
                                  '💡 Simple explanation',
                                  noteController,
                                  setSheetState,
                                ),
                                _buildQuickPromptChip(
                                  '📝 Summarize content',
                                  noteController,
                                  setSheetState,
                                ),
                              ]
                            : (lang.isArabic
                                ? [
                                    _buildQuickPromptChip(
                                      '📐 حل خطوة بخطوة',
                                      noteController,
                                      setSheetState,
                                    ),
                                    _buildQuickPromptChip(
                                      '🎯 الإجابة النهائية فقط',
                                      noteController,
                                      setSheetState,
                                    ),
                                    _buildQuickPromptChip(
                                      '🌐 ترجمة إلى العربية',
                                      noteController,
                                      setSheetState,
                                    ),
                                    _buildQuickPromptChip(
                                      '💡 شرح مبسط',
                                      noteController,
                                      setSheetState,
                                    ),
                                    _buildQuickPromptChip(
                                      '📝 تلخيص المحتوى',
                                      noteController,
                                      setSheetState,
                                    ),
                                  ]
                                : [
                                    _buildQuickPromptChip(
                                      '📐 شیکاری هەنگاو بە هەنگاو',
                                      noteController,
                                      setSheetState,
                                    ),
                                    _buildQuickPromptChip(
                                      '🎯 تەنها وەڵامی کۆتایی',
                                      noteController,
                                      setSheetState,
                                    ),
                                    _buildQuickPromptChip(
                                      '🌐 وەرگێڕان بۆ کوردی',
                                      noteController,
                                      setSheetState,
                                    ),
                                    _buildQuickPromptChip(
                                      '💡 ڕوونکردنەوەی سادە',
                                      noteController,
                                      setSheetState,
                                    ),
                                    _buildQuickPromptChip(
                                      '📝 کورتکردنەوەی ناوەڕۆک',
                                      noteController,
                                      setSheetState,
                                    ),
                                  ]),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Note Input Box
                    Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFF1E222A),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.1),
                        ),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 4,
                      ),
                      child: TextField(
                        controller: noteController,
                        maxLines: 3,
                        minLines: 1,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                        ),
                        decoration: InputDecoration(
                          hintText: lang.isEnglish
                              ? 'Write your note or question about this image... (optional)'
                              : (lang.isArabic
                                  ? 'اكتب ملاحظتك أو سؤالك حول هذه الصورة... (اختياري)'
                                  : 'تێبینی یان پرسیارەکەت لەسەر ئەم وێنەیە بنووسە... (ئارەزوومەندانە)'),
                          hintStyle: const TextStyle(
                            color: Colors.white38,
                            fontSize: 13,
                          ),
                          border: InputBorder.none,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Action Buttons Row
                    Row(
                      children: [
                        Expanded(
                          flex: 1,
                          child: TextButton(
                            onPressed: () => Navigator.pop(sheetCtx),
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 13),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            child: Text(
                              lang.translate('cancel'),
                              style: const TextStyle(
                                color: Colors.white60,
                                fontSize: 14,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 2,
                          child: ElevatedButton.icon(
                            onPressed: () {
                              final note = noteController.text.trim();
                              Navigator.pop(sheetCtx);
                              _controller.clear();
                              _processAndSendImage(bytes, imageName, note);
                            },
                            icon: const HugeIcon(
                              icon: HugeIcons.strokeRoundedSent,
                              size: 17,
                              color: Colors.black,
                            ),
                            label: Text(
                              lang.isEnglish
                                  ? 'Send to Tutor 🚀'
                                  : (lang.isArabic
                                      ? 'إرسال إلى المعلم 🚀'
                                      : 'ناردن بۆ مامۆستا 🚀'),
                              style: const TextStyle(
                                color: Colors.black,
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: ZankoColors.primary,
                              padding: const EdgeInsets.symmetric(vertical: 13),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                              elevation: 4,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildQuickPromptChip(
    String text,
    TextEditingController controller,
    StateSetter setSheetState,
  ) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: InkWell(
        onTap: () {
          setSheetState(() {
            if (controller.text.isEmpty) {
              controller.text = text;
            } else {
              controller.text = '${controller.text} - $text';
            }
          });
        },
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: const Color(0xFF242933),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: ZankoColors.primary.withValues(alpha: 0.3),
            ),
          ),
          child: Center(
            child: Text(
              text,
              style: TextStyle(
                color: ZankoColors.primary,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _processAndSendImage(
    Uint8List bytes,
    String imageName,
    String promptText,
  ) async {
    final timestamp = _formatTime();
    final isMathMode = _selectedModeIndex == 1;
    final lang = Provider.of<LanguageProvider>(context, listen: false);
    final modeTag = isMathMode
        ? (lang.isEnglish
            ? "📐 [Math & Formula Solver]"
            : (lang.isArabic
                ? "📐 [حل المعادلات والقوانين]"
                : "📐 [شیکاری هاوکێشە و یاسا]"))
        : (lang.isEnglish
            ? "📷 [Question/Lecture Image]"
            : (lang.isArabic
                ? "📷 [صورة السؤال/الدرس]"
                : "📷 [وێنەی پرسیار/وانە]"));
    final base64Image = base64Encode(bytes);

    setState(() {
      _messages.add({
        'role': 'user',
        'content': promptText.isNotEmpty ? promptText : imageName,
        'time': timestamp,
        'imageName': imageName,
        'imageBase64': base64Image,
        'modeTag': modeTag,
      });
      _isTyping = true;
    });

    _scrollToBottom();
    await _saveChatHistory();

    if (!mounted) return;
    final aiService = Provider.of<AiService>(context, listen: false);
    final authService = Provider.of<AuthService>(context, listen: false);
    final isVip = authService.currentUser?.isVip ?? false;
    final isPendingVip = authService.currentUser?.isPendingVip ?? false;

    try {
      final response = await aiService.solveImageQuestion(
        bytes,
        promptText,
        isVip: isVip,
        isPendingVip: isPendingVip,
      );

      final cleanResponse = cleanMathAndDollarSigns(response);

      if (mounted) {
        setState(() {
          _isTyping = false;
          _messages.add({
            'role': 'assistant',
            'content': cleanResponse,
            'time': _formatTime(),
          });
        });
        await _saveChatHistory();
        _scrollToBottom();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isTyping = false;
          _messages.add({
            'role': 'assistant',
            'content': lang.isEnglish
                ? '⚠️ Connection issue while analyzing image. Please retry.'
                : (lang.isArabic
                    ? '⚠️ عذراً، حدث خطأ في الاتصال بالخادم أثناء تحليل الصورة.'
                    : '⚠️ ببورە، کێشەیەک لە پەیوەندی بە سێرڤەر ڕوویدا لە کاتی شیکارکردنی وێنەکە.'),
            'time': _formatTime(),
          });
        });
        await _saveChatHistory();
        _scrollToBottom();
      }
    }
  }

  Future<void> _pickAndSolvePdf() async {
    try {
      final parsed = await DocumentParserService.pickAndExtractDocument();

      if (parsed == null || !mounted) return;

      final lang = Provider.of<LanguageProvider>(context, listen: false);
      final extractedText = parsed.content;
      if (extractedText.trim().isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(lang.isEnglish
                  ? 'Could not extract text from this file.'
                  : (lang.isArabic
                      ? 'تعذر استخراج النص من هذا الملف.'
                      : 'نەتوانرا دەقی ئەم فایلە دەربهێنرێت.')),
            ),
          );
        }
        return;
      }

      final safeText = extractedText.length > 5000
          ? extractedText.substring(0, 5000)
          : extractedText;
      final promptToSend = lang.isEnglish
          ? "📄 [Lecture File: ${parsed.fileName} - ${parsed.typeDisplayName}]\nPlease analyze this document concisely and scientifically, highlighting key points:\n\n$safeText"
          : (lang.isArabic
              ? "📄 [ملف المحاضرة: ${parsed.fileName} - ${parsed.typeDisplayName}]\nيرجى تحليل هذا الملف علمياً وباختصار وتحديد أهم النقاط الرئيسية:\n\n$safeText"
              : "📄 [فایلی وانە: ${parsed.fileName} - ${parsed.typeDisplayName}]\nتکایە ئەم فایلەی خوارەوە بە کورتی و زانستی شی بکەرەوە و خاڵە سەرەکییەکانی دیاری بکە:\n\n$safeText");

      _sendMessage(promptToSend);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error reading file: $e')));
      }
    }
  }

  void _showAttachmentOptions() {
    final lang = Provider.of<LanguageProvider>(context, listen: false);
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1E222A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              lang.isEnglish
                  ? 'Attach Question or Lecture 📎'
                  : (lang.isArabic
                      ? 'إرفاق سؤال أو محاضرة 📎'
                      : 'هاوپێچکردنی پرسیار یان وانە 📎'),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _buildAttachmentOption(
                    icon: HugeIcons.strokeRoundedCamera01,
                    color: ZankoColors.primary,
                    label: lang.isEnglish
                        ? 'Formula Camera'
                        : (lang.isArabic ? 'كاميرا المعادلات' : 'کامێرای هاوکێشە'),
                    onTap: () {
                      Navigator.pop(ctx);
                      _pickAndSolveImage(source: ImageSource.camera);
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildAttachmentOption(
                    icon: HugeIcons.strokeRoundedImage01,
                    color: ZankoColors.primary,
                    label: lang.isEnglish
                        ? 'Gallery Photo'
                        : (lang.isArabic ? 'صورة من المعرض' : 'وێنەی گەلەری'),
                    onTap: () {
                      Navigator.pop(ctx);
                      _pickAndSolveImage();
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildAttachmentOption(
                    icon: HugeIcons.strokeRoundedFile02,
                    color: ZankoColors.primary,
                    label: lang.isEnglish
                        ? 'PDF / Lecture'
                        : (lang.isArabic ? 'ملف PDF / محاضرة' : 'فایلی PDF/وانە'),
                    onTap: () {
                      Navigator.pop(ctx);
                      _pickAndSolvePdf();
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }

  Widget _buildAttachmentOption({
    required dynamic icon,
    required Color color,
    required String label,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 14),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            appIcon(icon, color: color, size: 26),
            const SizedBox(height: 8),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _saveAsNote(String content) async {
    try {
      final db = Provider.of<DatabaseService>(context, listen: false);
      final lang = Provider.of<LanguageProvider>(context, listen: false);
      final defaultTitle = lang.isEnglish
          ? 'Teacher Note'
          : (lang.isArabic ? 'ملاحظة المعلم' : 'تێبینی مامۆستا');
      final firstLine = content
          .split('\n')
          .firstWhere(
            (l) => l.trim().isNotEmpty,
            orElse: () => defaultTitle,
          );
      final cleanTitle = firstLine
          .replaceAll('#', '')
          .replaceAll('*', '')
          .trim();
      final title = cleanTitle.length > 40
          ? '${cleanTitle.substring(0, 40)}...'
          : cleanTitle;

      await db.addNote(
        NoteModel(
          id: 'note_${DateTime.now().millisecondsSinceEpoch}',
          title: title.isNotEmpty
              ? title
              : (lang.isEnglish
                  ? 'ZankoAI Lecture Note'
                  : 'تێبینی وانەی ZankoAI'),
          content: content,
          createdAt: DateTime.now(),
          isAiFormatted: true,
          courseName: _getModeTitle(_selectedModeIndex, lang),
        ),
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              lang.isEnglish
                  ? '✅ Saved successfully to Notes! 📑'
                  : (lang.isArabic
                      ? '✅ تم الحفظ بنجاح في الملاحظات! 📑'
                      : '✅ بە سەرکەوتوویی لە بەشی تێبینییەکان پاشەکەوت کرا! 📑'),
            ),
            backgroundColor: Colors.green,
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error saving note: $e')),
        );
      }
    }
  }


  void _confirmClearChat() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final lang = Provider.of<LanguageProvider>(context, listen: false);
    final accentColor = ZankoColors.primary;

    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'ClearChat',
      barrierColor: Colors.black.withValues(alpha: isDark ? 0.62 : 0.45),
      transitionDuration: const Duration(milliseconds: 240),
      pageBuilder: (ctx, anim1, anim2) => const SizedBox.shrink(),
      transitionBuilder: (ctx, anim1, anim2, child) {
        final curved = CurvedAnimation(
          parent: anim1,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.92, end: 1.0).animate(curved),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: Directionality(
                  textDirection: lang.textDirection,
                  child: Material(
                    color: Colors.transparent,
                    child: Container(
                      width: double.infinity,
                      constraints: const BoxConstraints(maxWidth: 340),
                      padding: const EdgeInsets.fromLTRB(22, 26, 22, 20),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF141923) : Colors.white,
                        borderRadius: BorderRadius.circular(26),
                        border: Border.all(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.08)
                              : const Color(0xFFE2E8F0),
                          width: 1,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(
                              alpha: isDark ? 0.45 : 0.12,
                            ),
                            blurRadius: 28,
                            offset: const Offset(0, 12),
                          ),
                        ],
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 56,
                            height: 56,
                            decoration: BoxDecoration(
                              color: accentColor.withValues(alpha: 0.12),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: accentColor.withValues(alpha: 0.25),
                                width: 1.2,
                              ),
                            ),
                            child: Center(
                              child: HugeIcon(
                                icon: HugeIcons.strokeRoundedDelete02,
                                color: accentColor,
                                size: 26,
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            lang.translate('clear_chat_title'),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: isDark
                                  ? Colors.white
                                  : const Color(0xFF0F172A),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            lang.translate('clear_chat_desc'),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13,
                              height: 1.5,
                              color: isDark
                                  ? const Color(0xFF94A3B8)
                                  : const Color(0xFF64748B),
                            ),
                          ),
                          const SizedBox(height: 22),
                          Row(
                            children: [
                              Expanded(
                                child: SizedBox(
                                  height: 46,
                                  child: OutlinedButton(
                                    onPressed: () => Navigator.pop(ctx),
                                    style: OutlinedButton.styleFrom(
                                      backgroundColor: isDark
                                          ? Colors.white.withValues(alpha: 0.05)
                                          : const Color(0xFFF8FAFC),
                                      foregroundColor: isDark
                                          ? Colors.white70
                                          : const Color(0xFF334155),
                                      side: BorderSide(
                                        color: isDark
                                            ? Colors.white.withValues(
                                                alpha: 0.1,
                                              )
                                            : const Color(0xFFE2E8F0),
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                    ),
                                    child: Text(
                                      lang.translate('clear_chat_cancel'),
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: SizedBox(
                                  height: 46,
                                  child: ElevatedButton(
                                    onPressed: () {
                                      HapticFeedback.mediumImpact();
                                      Navigator.pop(ctx);
                                      clearChatHistory();
                                    },
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: accentColor,
                                      foregroundColor: Colors.white,
                                      elevation: 0,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                    ),
                                    child: Text(
                                      lang.translate('clear_chat_confirm'),
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildHeader(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final canPop = Navigator.canPop(context);
    final lang = Provider.of<LanguageProvider>(context);

    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          decoration: BoxDecoration(
            color: (isDark ? ZankoColors.darkBackground : ZankoColors.background)
                .withValues(alpha: isDark ? 0.92 : 0.94),
            border: Border(
              bottom: BorderSide(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.06)
                    : const Color(0xFFE2E8F0).withValues(alpha: 0.85),
                width: 0.8,
              ),
            ),
          ),
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14.0, vertical: 8.0),
              child: Row(
                children: [
                  if (canPop) ...[
                    _buildHeaderIconButton(
                      isDark: isDark,
                      icon: lang.isRtl
                          ? HugeIcons.strokeRoundedArrowRight01
                          : HugeIcons.strokeRoundedArrowLeft01,
                      tooltip: 'Back',
                      onTap: () => Navigator.pop(context),
                      iconColor: ZankoColors.primary,
                    ),
                    const SizedBox(width: 8),
                  ],

                  // 1. Left: Standalone Menu Pill Button
                  _buildHeaderIconButton(
                    isDark: isDark,
                    icon: HugeIcons.strokeRoundedMenu01,
                    tooltip: lang.translate('ai_drawer_menu_btn'),
                    onTap: () {
                      HapticFeedback.lightImpact();
                      _openAiMenu(lang);
                    },
                  ),

                  const SizedBox(width: 10),

                  // 2. Center: Standalone AI Tutor Dropdown Capsule
                  _buildCenterTutorCapsule(context, isDark, lang),

                  const SizedBox(width: 10),

                  // 3. Right: Standalone Trash / Clear Button
                  _buildHeaderIconButton(
                    isDark: isDark,
                    icon: HugeIcons.strokeRoundedDelete02,
                    tooltip: lang.translate('clear_chat_title'),
                    onTap: _confirmClearChat,
                    iconColor: isDark
                        ? const Color(0xFF94A3B8)
                        : const Color(0xFF64748B),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _openAiMenu(LanguageProvider lang) {
    final beginOffset = lang.isRtl ? const Offset(1.0, 0.0) : const Offset(-1.0, 0.0);
    Navigator.of(context, rootNavigator: true).push(
      PageRouteBuilder(
        opaque: false,
        barrierDismissible: true,
        barrierColor: Colors.black.withValues(alpha: 0.35),
        transitionDuration: const Duration(milliseconds: 340),
        reverseTransitionDuration: const Duration(milliseconds: 280),
        pageBuilder: (context, animation, secondaryAnimation) {
          return AiTeacherDrawer(
            currentModeIndex: _selectedModeIndex,
            currentLangMode: _selectedLanguageMode,
            onResult: ({required int modeIndex, String? action, String? langMode}) {
              if (mounted) {
                setState(() {
                  _selectedModeIndex = modeIndex;
                  if (langMode != null) _selectedLanguageMode = langMode;
                });
              }
              if (action == 'camera') {
                _pickAndSolveImage(source: ImageSource.camera);
              } else if (action == 'pdf') {
                _pickAndSolvePdf();
              }
            },
          );
        },
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          final curved = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
            reverseCurve: Curves.easeInCubic,
          );
          return SlideTransition(
            position: Tween<Offset>(
              begin: beginOffset,
              end: Offset.zero,
            ).animate(curved),
            child: FadeTransition(
              opacity: Tween<double>(begin: 0.65, end: 1.0).animate(curved),
              child: child,
            ),
          );
        },
      ),
    ).then((_) {
      NavigationShell.hideBottomNav.value = false;
    });
  }

  Widget _buildCenterTutorCapsule(
    BuildContext context,
    bool isDark,
    LanguageProvider lang,
  ) {
    return Expanded(
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          _openAiMenu(lang);
        },
        child: ClipRRect(
          borderRadius: BorderRadius.circular(21),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
            child: Container(
              height: 42,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF1E2430).withValues(alpha: 0.75)
                    : Colors.white.withValues(alpha: 0.85),
                borderRadius: BorderRadius.circular(21),
                border: Border.all(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.14)
                      : Colors.white.withValues(alpha: 0.90),
                  width: 1.1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: (isDark ? Colors.black : const Color(0xFF0F172A))
                        .withValues(alpha: isDark ? 0.30 : 0.06),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // Pulsing Live Indicator
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFF10B981),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF10B981)
                              .withValues(alpha: 0.55),
                          blurRadius: 6,
                          spreadRadius: 1,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),

                  // Title & Active Mode
                  Flexible(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          lang.translate('ai_tutor'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: isDark
                                ? Colors.white
                                : const Color(0xFF0F172A),
                            letterSpacing: -0.2,
                            height: 1.1,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          _getModeTitle(_selectedModeIndex, lang),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: ZankoColors.primary,
                            height: 1.1,
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(width: 6),
                  HugeIcon(
                    icon: HugeIcons.strokeRoundedArrowDown01,
                    color: isDark ? Colors.white54 : const Color(0xFF64748B),
                    size: 13,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeaderIconButton({
    required bool isDark,
    required dynamic icon,
    required String tooltip,
    required VoidCallback onTap,
    Color? iconColor,
  }) {
    return Material(
      color: Colors.transparent,
      child: Tooltip(
        message: tooltip,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(15),
          splashColor: ZankoColors.primary.withValues(alpha: 0.12),
          highlightColor: ZankoColors.primary.withValues(alpha: 0.06),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(15),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
              child: Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF1E2430).withValues(alpha: 0.75)
                      : Colors.white.withValues(alpha: 0.85),
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.14)
                        : Colors.white.withValues(alpha: 0.90),
                    width: 1.1,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: (isDark ? Colors.black : const Color(0xFF0F172A))
                          .withValues(alpha: isDark ? 0.30 : 0.06),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Center(
                  child: HugeIcon(
                    icon: icon,
                    color: iconColor ??
                        (isDark ? Colors.white : const Color(0xFF1F293B)),
                    size: 20,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildWelcomeHero(
    BuildContext context,
    bool isDark,
    LanguageProvider lang,
  ) {
    return Container(
      margin: const EdgeInsets.only(top: 10, bottom: 20),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF181C26) : Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: isDark
              ? ZankoColors.primary.withValues(alpha: 0.25)
              : const Color(0xFFE2EDFB),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: ZankoColors.primary.withValues(alpha: isDark ? 0.15 : 0.08),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: [
          Container(
            width: 68,
            height: 68,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: ZankoColors.primary,
              boxShadow: [
                BoxShadow(
                  color: ZankoColors.primary.withValues(alpha: 0.45),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: const Center(
              child: CuteAiBotIcon(
                size: 38,
                color: Colors.white,
                strokeWidth: 2.2,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            lang.translate('hero_welcome_title'),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: isDark ? Colors.white : const Color(0xFF141720),
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            lang.translate('hero_welcome_desc'),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              height: 1.5,
              color: isDark
                  ? ZankoColors.darkTextSecondary
                  : ZankoColors.textSecondary,
            ),
          ),
          const SizedBox(height: 20),

          // 4 Quick Feature Cards Grid
          Row(
            children: [
              Expanded(
                child: _buildHeroQuickCard(
                  icon: HugeIcons.strokeRoundedAnalytics01,
                  title: lang.translate('hero_card_math'),
                  subtitle: lang.translate('hero_card_math_sub'),
                  isDark: isDark,
                  onTap: () {
                    setState(() => _selectedModeIndex = 1);
                    _pickAndSolveImage(source: ImageSource.camera);
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildHeroQuickCard(
                  icon: HugeIcons.strokeRoundedBook02,
                  title: lang.translate('hero_card_summary'),
                  subtitle: lang.translate('hero_card_summary_sub'),
                  isDark: isDark,
                  onTap: () {
                    setState(() => _selectedModeIndex = 4);
                    _pickAndSolvePdf();
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _buildHeroQuickCard(
                  icon: HugeIcons.strokeRoundedSourceCode,
                  title: lang.translate('hero_card_code'),
                  subtitle: lang.translate('hero_card_code_sub'),
                  isDark: isDark,
                  onTap: () {
                    setState(() => _selectedModeIndex = 2);
                    _sendMessage(
                      lang.isEnglish
                          ? 'Please explain this coding concept with examples:'
                          : (lang.isArabic
                              ? 'يرجى شرح هذا المفهوم البرمجي مع أمثلة:'
                              : 'تکایە ئەم چەمکەی کۆدە بە نموونەوە شی بکەرەوە:'),
                    );
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildHeroQuickCard(
                  icon: HugeIcons.strokeRoundedFlash,
                  title: lang.translate('hero_card_exam'),
                  subtitle: lang.translate('hero_card_exam_sub'),
                  isDark: isDark,
                  onTap: () {
                    setState(() => _selectedModeIndex = 5);
                    _sendMessage(
                      lang.isEnglish
                          ? 'Predict 5 important and expected exam questions'
                          : (lang.isArabic
                              ? 'توقع ٥ أسئلة مهمة ومتوقعة للامتحان'
                              : '٥ پرسیاری گرنگ و چاوەڕوانکراوی تاقیکردنەوە پێشبینی بکە'),
                    );
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildHeroQuickCard({
    required dynamic icon,
    required String title,
    required String subtitle,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1D222E) : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isDark ? const Color(0xFF2B3342) : const Color(0xFFE5ECF6),
              width: 1.1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: ZankoColors.primary.withValues(
                    alpha: isDark ? 0.20 : 0.12,
                  ),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: appIcon(icon, color: ZankoColors.primary, size: 18),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : const Color(0xFF141720),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10,
                        color: isDark
                            ? ZankoColors.darkTextSecondary
                            : ZankoColors.textSecondary,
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

  Widget _buildDateHeader([LanguageProvider? langProvider]) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final lang = langProvider ?? Provider.of<LanguageProvider>(context, listen: false);
    return Container(
      margin: const EdgeInsets.only(top: 4, bottom: 12),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1B202B) : const Color(0xFFEFF3F9),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            lang.translate('chat_today'),
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: isDark ? Colors.white54 : const Color(0xFF6B7280),
            ),
          ),
        ),
      ),
    );
  }

  void _showEmojiPicker() {
    final lang = Provider.of<LanguageProvider>(context, listen: false);
    final emojis = [
      '📚',
      '🎓',
      '💡',
      '🤔',
      '📝',
      '✨',
      '❓',
      '📐',
      '🧪',
      '💻',
      '🧠',
      '🎯',
      '👍',
      '👋',
      '⭐',
      '🔥',
      '💬',
      '📊',
      '📖',
      '📌',
      '⚡',
      '🏆',
      '💯',
      '✅',
    ];

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1E222A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return Container(
          padding: const EdgeInsets.all(16),
          height: 220,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                lang.isEnglish
                    ? 'Emojis'
                    : (lang.isArabic ? 'الرموز التعبيرية' : 'ئیمۆجییەکان'),
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: GridView.builder(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 8,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                  ),
                  itemCount: emojis.length,
                  itemBuilder: (context, index) {
                    final emoji = emojis[index];
                    return GestureDetector(
                      onTap: () {
                        setState(() {
                          _controller.text += emoji;
                        });
                        Navigator.pop(context);
                      },
                      child: Center(
                        child: Text(
                          emoji,
                          style: const TextStyle(fontSize: 24),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildBubbleAction({
    required dynamic icon,
    required String label,
    required VoidCallback onTap,
    Color? color,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final effectiveColor =
        color ?? (isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B));

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: BoxDecoration(
            color: isDark
                ? Colors.white.withValues(alpha: 0.04)
                : const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              appIcon(icon, size: 13, color: effectiveColor),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 10.5,
                  color: effectiveColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMessageBubble(Map<String, String> msg, bool isUser) {
    final lang = Provider.of<LanguageProvider>(context, listen: false);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final rawContent = msg['content'] ?? '';
    final content = !isUser ? cleanMathAndDollarSigns(rawContent) : rawContent;
    final time = msg['time'] ?? _formatTime();
    final msgId = msg['id'] ?? 'msg_${content.hashCode}';
    final isLimitMsg =
        !isUser &&
        (content.contains('Free Daily Limit Reached') ||
            content.contains('سنووری ١٠'));
    final imageBase64 = msg['imageBase64'];
    final imageName = msg['imageName'];
    final modeTag = msg['modeTag'];

    return Padding(
      padding: EdgeInsets.only(bottom: isUser ? 14 : 18),
      child: Row(
        textDirection: TextDirection.ltr,
        mainAxisAlignment: isUser
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Flexible(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.of(context).size.width * (isUser ? 0.78 : 0.90),
              ),
              child: Column(
                crossAxisAlignment: isUser
                    ? CrossAxisAlignment.end
                    : CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!isUser) ...[
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 24,
                            height: 24,
                            decoration: BoxDecoration(
                              color: ZankoColors.primary.withValues(
                                alpha: isDark ? 0.20 : 0.12,
                              ),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Center(
                              child: CuteAiBotIcon(
                                size: 14,
                                color: ZankoColors.primary,
                                strokeWidth: 2,
                              ),
                            ),
                          ),
                          const SizedBox(width: 7),
                          Text(
                            lang.translate('ai_tutor'),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.85)
                                  : const Color(0xFF1E293B),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            time,
                            style: TextStyle(
                              fontSize: 9.5,
                              color: isDark
                                  ? Colors.white38
                                  : const Color(0xFF94A3B8),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: isUser ? 15 : 16,
                      vertical: isUser ? 10 : 14,
                    ),
                    decoration: isUser
                        ? BoxDecoration(
                            color: ZankoColors.primary,
                            borderRadius: const BorderRadius.only(
                              topLeft: Radius.circular(20),
                              topRight: Radius.circular(20),
                              bottomLeft: Radius.circular(20),
                              bottomRight: Radius.circular(5),
                            ),
                          )
                        : BoxDecoration(
                            color: isLimitMsg
                                ? (isDark
                                      ? const Color(0xFF1E293B)
                                      : const Color(0xFFF0F6FD))
                                : (isDark
                                      ? const Color(0xFF141923)
                                      : Colors.white),
                            borderRadius: const BorderRadius.only(
                              topLeft: Radius.circular(6),
                              topRight: Radius.circular(20),
                              bottomLeft: Radius.circular(20),
                              bottomRight: Radius.circular(20),
                            ),
                            border: Border.all(
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.07)
                                  : const Color(0xFFE2E8F0),
                              width: 1,
                            ),
                          ),
                    child: Column(
                      crossAxisAlignment: isUser
                          ? CrossAxisAlignment.end
                          : CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (imageBase64 != null && imageBase64.isNotEmpty) ...[
                          GestureDetector(
                            onTap: () => _showFullScreenImage(
                              imageBase64,
                              imageName ?? (lang.isEnglish ? 'Image' : 'وێنە'),
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(14),
                              child: Container(
                                constraints: const BoxConstraints(
                                  maxHeight: 220,
                                  minWidth: 180,
                                ),
                                color: Colors.black.withValues(alpha: 0.25),
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    Image.memory(
                                      base64Decode(imageBase64),
                                      fit: BoxFit.cover,
                                      width: double.infinity,
                                    ),
                                    Positioned(
                                      bottom: 6,
                                      right: 6,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 7,
                                          vertical: 3.5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.black.withValues(
                                            alpha: 0.7,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const HugeIcon(
                                              icon: HugeIcons
                                                  .strokeRoundedMaximize01,
                                              size: 12,
                                              color: Colors.white,
                                            ),
                                            const SizedBox(width: 4),
                                            Text(
                                              Provider.of<LanguageProvider>(context, listen: false).isEnglish
                                                  ? 'Expand'
                                                  : 'گەورەکردن',
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 10,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                        ],

                        if (modeTag != null && modeTag.isNotEmpty) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            margin: const EdgeInsets.only(bottom: 6),
                            decoration: BoxDecoration(
                              color: ZankoColors.primary.withValues(
                                alpha: isUser ? 0.25 : 0.12,
                              ),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              modeTag,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.bold,
                                color: isUser
                                    ? Colors.white
                                    : ZankoColors.primary,
                              ),
                            ),
                          ),
                        ],

                        if (content.isNotEmpty)
                          Text(
                            content,
                            textDirection: _isRtlText(content)
                                ? TextDirection.rtl
                                : TextDirection.ltr,
                            textAlign: _isRtlText(content)
                                ? TextAlign.right
                                : TextAlign.left,
                            style: TextStyle(
                              fontSize: 13.2,
                              height: 1.55,
                              fontWeight: isUser
                                  ? FontWeight.w500
                                  : FontWeight.w400,
                              color: isUser
                                  ? Colors.white
                                  : (isDark
                                        ? Colors.white.withValues(alpha: 0.93)
                                        : const Color(0xFF141720)),
                            ),
                          ),
                        if (isUser) ...[
                          const SizedBox(height: 3),
                          Text(
                            time,
                            style: TextStyle(
                              fontSize: 9.5,
                              color: Colors.white.withValues(alpha: 0.72),
                            ),
                          ),
                        ],

                        if (isLimitMsg) ...[
                          const SizedBox(height: 10),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton.icon(
                              onPressed: () => VipUpgradeSheet.show(context),
                              icon: const Text(
                                '👑',
                                style: TextStyle(fontSize: 15),
                              ),
                              label: Text(
                                lang.isEnglish
                                    ? 'Upgrade to VIP — Unlimited Messages'
                                    : (lang.isArabic
                                        ? 'ترقية إلى VIP — رسائل غير محدودة'
                                        : 'بەرزکردنەوە بۆ VIP — پەیامی بێسنوور'),
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: ZankoColors.primary,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 8,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),

                  // Action Toolbar & Voice Controls for Assistant Messages (Prompt 37)
                  if (!isUser && !isLimitMsg && content.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    _buildAssistantVoiceAndActionToolbar(
                      content,
                      msgId,
                      isDark,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Determines whether a given text is predominantly RTL (Kurdish/Arabic) or LTR (English)
  bool _isRtlText(String text) {
    if (text.isEmpty) return true;
    final arabicKurdishRegex = RegExp(
      r'[\u0600-\u06FF\u0750-\u077F\uFB50-\uFDFF\uFE70-\uFEFF]',
    );
    final matches = arabicKurdishRegex.allMatches(text).length;
    return matches > (text.length * 0.15);
  }



  /// Combined Action Toolbar & Interactive Voice Player for each Assistant Answer
  Widget _buildAssistantVoiceAndActionToolbar(
    String content,
    String msgId,
    bool isDark,
  ) {
    final lang = Provider.of<LanguageProvider>(context, listen: false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ValueListenableBuilder<AiTeacherVoicePlaybackInfo>(
          valueListenable: _voiceService.playbackNotifier,
          builder: (context, info, _) {
            final isThisMsgActive =
                info.activeAnswerId == msgId && info.isActive;
            if (isThisMsgActive) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: _buildActiveVoicePlayerBar(info, msgId, content, isDark),
              );
            }
            return const SizedBox.shrink();
          },
        ),
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            _buildBubbleAction(
              icon: HugeIcons.strokeRoundedCopy01,
              label: lang.translate('btn_copy'),
              onTap: () {
                Clipboard.setData(ClipboardData(text: content));
                HapticFeedback.lightImpact();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(lang.translate('copied_toast')),
                    backgroundColor: Colors.blueGrey,
                    duration: const Duration(seconds: 1),
                  ),
                );
              },
            ),
            _buildBubbleAction(
              icon: HugeIcons.strokeRoundedBookmark02,
              label: lang.translate('btn_note'),
              color: ZankoColors.primary,
              onTap: () => _saveAsNote(content),
            ),
            ValueListenableBuilder<AiTeacherVoicePlaybackInfo>(
              valueListenable: _voiceService.playbackNotifier,
              builder: (context, info, _) {
                final isThisMsgActive =
                    info.activeAnswerId == msgId && info.isActive;
                if (isThisMsgActive) return const SizedBox.shrink();

                return _buildBubbleAction(
                  icon: HugeIcons.strokeRoundedVolumeHigh,
                  label: lang.translate('btn_read_aloud'),
                  color: const Color(0xFF10B981),
                  onTap: () {
                    HapticFeedback.selectionClick();
                    _voiceService.readAloud(
                      answerId: msgId,
                      text: content,
                      language: _selectedLanguageMode,
                    );
                  },
                );
              },
            ),
            _buildBubbleAction(
              icon: HugeIcons.strokeRoundedAiMagic,
              label: lang.translate('btn_explain_more'),
              color: ZankoColors.primary,
              onTap: () {
                final prompt = lang.isEnglish
                    ? 'Please explain this topic in more detail with more examples.'
                    : (lang.isArabic
                        ? 'يرجى توضيح هذا الموضوع بمزيد من التفصيل وبمزيد من الأمثلة.'
                        : 'تکایە بە شێوازێکی قووڵتر و بە نموونەی زیاتر ئەم بابەتە شی بکەرەوە.');
                _sendMessage(prompt);
              },
            ),
          ],
        ),
      ],
    );
  }

  /// Live Interactive Audio Player Bar for Active Voice Stream (Prompt 37 Section 10 & 12)
  Widget _buildActiveVoicePlayerBar(
    AiTeacherVoicePlaybackInfo info,
    String msgId,
    String content,
    bool isDark,
  ) {
    final lang = Provider.of<LanguageProvider>(context, listen: false);
    String statusLabel = '';
    if (info.isLoading) {
      statusLabel = lang.isEnglish
          ? 'Preparing audio... ⏳'
          : (lang.isArabic ? 'جاري تحضير الصوت... ⏳' : 'ئامادەکردنی دەنگ... ⏳');
    } else if (info.isPlaying) {
      statusLabel = info.totalChunks > 1
          ? (lang.isEnglish
              ? 'Reading (${info.currentChunkIndex + 1}/${info.totalChunks}) 🔊'
              : (lang.isArabic
                  ? 'قراءة (${info.currentChunkIndex + 1}/${info.totalChunks}) 🔊'
                  : 'خوێندنەوە (${info.currentChunkIndex + 1}/${info.totalChunks}) 🔊'))
          : (lang.isEnglish
              ? 'Reading aloud... 🔊'
              : (lang.isArabic ? 'جاري القراءة... 🔊' : 'دەخوێنرێتەوە... 🔊'));
    } else if (info.isPaused) {
      statusLabel = info.totalChunks > 1
          ? (lang.isEnglish
              ? 'Paused (${info.currentChunkIndex + 1}/${info.totalChunks}) ⏸'
              : (lang.isArabic
                  ? 'متوقف (${info.currentChunkIndex + 1}/${info.totalChunks}) ⏸'
                  : 'وەستێنراوە (${info.currentChunkIndex + 1}/${info.totalChunks}) ⏸'))
          : (lang.isEnglish
              ? 'Paused ⏸'
              : (lang.isArabic ? 'متوقف ⏸' : 'وەستێنراوە ⏸'));
    } else if (info.isError) {
      statusLabel = lang.isEnglish
          ? 'Audio issue (retry) ⚠️'
          : (lang.isArabic ? 'خطأ في الصوت (إعادة) ⚠️' : 'کێشە لە دەنگ (دووبارە) ⚠️');
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1A2232) : const Color(0xFFEBF4FF),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: info.isError
              ? ZankoColors.error.withValues(alpha: 0.5)
              : ZankoColors.primary.withValues(alpha: 0.4),
          width: 1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Play / Pause / Loading button
          GestureDetector(
            onTap: () {
              HapticFeedback.selectionClick();
              if (info.isError) {
                _voiceService.retryCurrentChunk();
              } else if (info.isPlaying) {
                _voiceService.pause();
              } else if (info.isPaused) {
                _voiceService.resume();
              } else {
                _voiceService.readAloud(
                  answerId: msgId,
                  text: content,
                  language: _selectedLanguageMode,
                );
              }
            },
            child: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: info.isError ? ZankoColors.error : ZankoColors.primary,
                shape: BoxShape.circle,
              ),
              child: info.isLoading
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                      ),
                    )
                  : Icon(
                      info.isPlaying
                          ? Icons.pause_rounded
                          : (info.isError
                                ? Icons.refresh_rounded
                                : Icons.play_arrow_rounded),
                      size: 16,
                      color: Colors.white,
                    ),
            ),
          ),
          const SizedBox(width: 8),

          // Status & Progress Label
          Text(
            statusLabel,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.bold,
              color: info.isError
                  ? ZankoColors.error
                  : (isDark ? Colors.white : const Color(0xFF1E3A8A)),
            ),
          ),
          const SizedBox(width: 8),

          // Speed Control Chip
          GestureDetector(
            onTap: () {
              HapticFeedback.selectionClick();
              final current = info.speed;
              double nextSpeed = 1.0;
              if (current < 1.1) {
                nextSpeed = 1.25;
              } else if (current < 1.3) {
                nextSpeed = 1.5;
              } else if (current < 1.6) {
                nextSpeed = 2.0;
              } else {
                nextSpeed = 1.0;
              }
              _voiceService.setSpeed(nextSpeed);
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF263045) : Colors.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: isDark
                      ? const Color(0xFF374561)
                      : const Color(0xFFCBD5E1),
                  width: 0.8,
                ),
              ),
              child: Text(
                '${info.speed.toStringAsFixed(info.speed % 1 == 0 ? 0 : 2)}x',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white70 : const Color(0xFF334155),
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),

          // Stop Button
          GestureDetector(
            onTap: () {
              HapticFeedback.selectionClick();
              _voiceService.stop();
            },
            child: Container(
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF263045) : Colors.white,
                shape: BoxShape.circle,
                border: Border.all(
                  color: isDark
                      ? const Color(0xFF374561)
                      : const Color(0xFFCBD5E1),
                  width: 0.8,
                ),
              ),
              child: Icon(
                Icons.stop_rounded,
                size: 14,
                color: isDark ? Colors.white70 : const Color(0xFF64748B),
              ),
            ),
          ),
        ],
      ),
    );
  }


  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final lang = Provider.of<LanguageProvider>(context);
    final hasText = _controller.text.trim().isNotEmpty;

    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: isDark
          ? ZankoColors.darkBackground
          : ZankoColors.background,
      body: SafeArea(
        top: false,
        child: Stack(
          children: [
            // Messages List with Hero State (full height so messages scroll behind floating chat bar)
            Positioned.fill(
              child: ListView(
                controller: _scrollController,
                padding: EdgeInsets.only(
                  top: MediaQuery.of(context).padding.top + 68,
                  bottom: 78,
                  left: 16,
                  right: 16,
                ),
                children: [
                      // Ad Banner for AI Teacher
                      const AdBannerWidget(screenName: 'ai_teacher'),
                      if (_messages.length <= 1)
                        _buildWelcomeHero(context, isDark, lang),
                  _buildDateHeader(lang),
                  ..._messages.map((msg) {
                    final isUser = msg['role'] == 'user';
                    return _buildMessageBubble(msg, isUser);
                  }),
                  if (_isTyping)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: isDark
                                ? const Color(0xFF161A24)
                                : Colors.white,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: isDark
                                  ? const Color(0xFF262C38)
                                  : const Color(0xFFE2E8F2),
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(
                                  alpha: isDark ? 0.2 : 0.04,
                                ),
                                blurRadius: 10,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 22,
                                height: 22,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: ZankoColors.primary,
                                ),
                                child: const Center(
                                  child: CuteAiBotIcon(
                                    size: 13,
                                    color: Colors.white,
                                    strokeWidth: 2,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              const SizedBox(
                                width: 13,
                                height: 13,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    Color(0xFF035EC2),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                lang.translate('tutor_answering_status'),
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: ZankoColors.primary,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),

            // Floating Bottom Input Dock (no background strip behind full bar)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
            // Voice transcribing indicator
            if (_isTranscribingVoice)
              Container(
                margin: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 4,
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF7C3AED),
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF7C3AED).withValues(alpha: 0.3),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CupertinoActivityIndicator(color: Colors.white),
                    const SizedBox(width: 10),
                    Text(
                      lang.isEnglish
                          ? 'Converting voice to text... ⚡'
                          : (lang.isArabic
                              ? 'جاري تحويل الصوت إلى نص... ⚡'
                              : 'دەنگەکەت دەکرێتە دەق... ⚡'),
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),

            // Math Quick Camera Solve Banner
            if (_selectedModeIndex == 1)
              Container(
                margin: const EdgeInsets.only(
                  left: 14,
                  right: 14,
                  top: 4,
                  bottom: 2,
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: ZankoColors.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: ZankoColors.primary.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  children: [
                    HugeIcon(
                      icon: HugeIcons.strokeRoundedAnalytics01,
                      color: ZankoColors.primary,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        lang.isEnglish
                            ? 'Step-by-step solver: Snap a photo of the formula or law 📐'
                            : (lang.isArabic
                                ? 'حل خطوة بخطوة: التقط صورة للمعادلة أو القانون 📐'
                                : 'شیکاری هەنگاو بە هەنگاو: وێنەی هاوکێشە یان یاساکە بگرە 📐'),
                        style: TextStyle(
                          color: isDark
                              ? Colors.white
                              : const Color(0xFF17191F),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    InkWell(
                      onTap: () =>
                          _pickAndSolveImage(source: ImageSource.camera),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: ZankoColors.primary,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const HugeIcon(
                              icon: HugeIcons.strokeRoundedCamera01,
                              color: Colors.white,
                              size: 14,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              lang.isEnglish
                                  ? 'Camera'
                                  : (lang.isArabic ? 'كاميرا' : 'کامێرا'),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),

            // Quick Math Symbols Toolbar
            if (_selectedModeIndex == 1 || _showMathToolbar)
              _buildMathSymbolBar(),

            const SizedBox(height: 4),

            // Bottom Input Bar & Dock
            Padding(
              padding: const EdgeInsets.only(
                left: 12,
                right: 12,
                bottom: 6,
                top: 4,
              ),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                constraints: const BoxConstraints(
                  minHeight: 50,
                  maxHeight: 136,
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF151A25) : Colors.white,
                  borderRadius: BorderRadius.circular(26),
                  border: Border.all(
                    color: _isRecording
                        ? const Color(0xFFEF4444).withValues(alpha: 0.7)
                        : (hasText
                              ? ZankoColors.primary.withValues(alpha: 0.65)
                              : (isDark
                                    ? Colors.white.withValues(alpha: 0.09)
                                    : const Color(0xFFE2E8F0))),
                    width: (_isRecording || hasText) ? 1.3 : 1.0,
                  ),
                ),
                child: Row(
                  textDirection: TextDirection.ltr,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (_isRecording) ...[
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Row(
                            textDirection: TextDirection.ltr,
                            children: [
                              Material(
                                color: const Color(0xFFEF4444).withValues(
                                  alpha: isDark ? 0.16 : 0.10,
                                ),
                                shape: const CircleBorder(),
                                child: InkWell(
                                  onTap: _cancelVoiceRecording,
                                  customBorder: const CircleBorder(),
                                  child: const SizedBox(
                                    width: 36,
                                    height: 36,
                                    child: Center(
                                      child: HugeIcon(
                                        icon: HugeIcons.strokeRoundedDelete02,
                                        color: Color(0xFFEF4444),
                                        size: 18,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFEF4444).withValues(
                                    alpha: isDark ? 0.16 : 0.10,
                                  ),
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 8,
                                      height: 8,
                                      decoration: const BoxDecoration(
                                        color: Color(0xFFEF4444),
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      '${(_recordSeconds ~/ 60).toString().padLeft(2, '0')}:${(_recordSeconds % 60).toString().padLeft(2, '0')}',
                                      style: const TextStyle(
                                        color: Color(0xFFEF4444),
                                        fontWeight: FontWeight.w800,
                                        fontSize: 13,
                                        fontFeatures: [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  lang.isEnglish
                                      ? 'Recording...'
                                      : (lang.isArabic
                                          ? 'جاري التسجيل...'
                                          : 'تۆمارکردنی دەنگ...'),
                                  textAlign: lang.isRtl
                                      ? TextAlign.right
                                      : TextAlign.left,
                                  style: TextStyle(
                                    color: isDark
                                        ? Colors.white70
                                        : const Color(0xFF475569),
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 8),
                            ],
                          ),
                        ),
                      ),
                    ] else ...[
                      Padding(
                        padding: const EdgeInsets.only(bottom: 2),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Material(
                              color: ZankoColors.primary.withValues(
                                alpha: isDark ? 0.18 : 0.10,
                              ),
                              shape: const CircleBorder(),
                              child: InkWell(
                                onTap: _showAttachmentOptions,
                                customBorder: const CircleBorder(),
                                child: SizedBox(
                                  width: 36,
                                  height: 36,
                                  child: Center(
                                    child: HugeIcon(
                                      icon: HugeIcons.strokeRoundedAdd01,
                                      color: ZankoColors.primary,
                                      size: 18,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Material(
                              color: (_selectedModeIndex == 1 || _showMathToolbar)
                                  ? ZankoColors.primary.withValues(alpha: 0.18)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(10),
                              child: InkWell(
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  setState(() {
                                    _showMathToolbar = !_showMathToolbar;
                                  });
                                },
                                borderRadius: BorderRadius.circular(10),
                                child: Container(
                                  height: 32,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                  ),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color:
                                          (_selectedModeIndex == 1 ||
                                              _showMathToolbar)
                                          ? ZankoColors.primary
                                          : (isDark
                                                ? Colors.white12
                                                : const Color(0xFFE2E8F0)),
                                    ),
                                  ),
                                  child: Center(
                                    child: Text(
                                      'f(x)',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color:
                                            (_selectedModeIndex == 1 ||
                                                _showMathToolbar)
                                            ? ZankoColors.primary
                                            : (isDark
                                                  ? const Color(0xFF94A3B8)
                                                  : const Color(0xFF64748B)),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 2),
                            Material(
                              color: Colors.transparent,
                              shape: const CircleBorder(),
                              child: InkWell(
                                onTap: _showEmojiPicker,
                                customBorder: const CircleBorder(),
                                child: SizedBox(
                                  width: 34,
                                  height: 34,
                                  child: Center(
                                    child: HugeIcon(
                                      icon: HugeIcons.strokeRoundedSmile,
                                      color: isDark
                                          ? const Color(0xFF94A3B8)
                                          : const Color(0xFF64748B),
                                      size: 19,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: Directionality(
                          textDirection: lang.textDirection,
                          child: TextField(
                            controller: _controller,
                            maxLines: 4,
                            minLines: 1,
                            onChanged: (_) => setState(() {}),
                            onSubmitted: _sendMessage,
                            style: TextStyle(
                              fontSize: 13.5,
                              height: 1.35,
                              color: isDark
                                  ? Colors.white
                                  : const Color(0xFF0F172A),
                            ),
                            decoration: InputDecoration(
                              filled: false,
                              fillColor: Colors.transparent,
                              hintText: lang.translate('type_message'),
                              hintStyle: TextStyle(
                                fontSize: 13,
                                color: isDark
                                    ? const Color(0xFF64748B)
                                    : const Color(0xFF94A3B8),
                              ),
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 10,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                    Padding(
                      padding: const EdgeInsets.only(bottom: 1),
                      child: GestureDetector(
                        onTap: () {
                          HapticFeedback.lightImpact();
                          if (hasText) {
                            _sendMessage(_controller.text);
                          } else if (_isRecording) {
                            _stopAndTranscribeVoice();
                          } else if (!_isTranscribingVoice) {
                            _startVoiceRecording();
                          }
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: _isRecording
                                ? const Color(0xFF10B981)
                                : (_isTranscribingVoice
                                      ? const Color(0xFF8B5CF6)
                                      : ZankoColors.primary),
                            shape: BoxShape.circle,
                          ),
                          child: _isTranscribingVoice
                              ? const Center(
                                  child: CupertinoActivityIndicator(
                                    radius: 9,
                                    color: Colors.white,
                                  ),
                                )
                              : Center(
                                  child: AnimatedSwitcher(
                                    duration: const Duration(milliseconds: 180),
                                    transitionBuilder: (child, anim) =>
                                        ScaleTransition(
                                          scale: anim,
                                          child: child,
                                        ),
                                    child: HugeIcon(
                                      key: ValueKey(
                                        hasText
                                            ? 'send'
                                            : (_isRecording ? 'stop' : 'mic'),
                                      ),
                                      icon: hasText
                                          ? HugeIcons.strokeRoundedArrowUp01
                                          : (_isRecording
                                                ? HugeIcons
                                                      .strokeRoundedTick02
                                                : HugeIcons
                                                      .strokeRoundedMic01),
                                      color: Colors.white,
                                      size: 19,
                                    ),
                                  ),
                                ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
                ],
              ),
            ),

        // Floating Frosted Liquid Glassmorphic Top Bar
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: _buildHeader(context),
        ),
      ],
    ),
  ),
);
  }

  Widget _buildMathSymbolBar() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      height: 38,
      margin: const EdgeInsets.only(top: 4, bottom: 2),
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: _mathSymbols.length,
        itemBuilder: (context, index) {
          final sym = _mathSymbols[index];
          return Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () => _insertMathSymbol(sym),
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF1B202B)
                        : const Color(0xFFF3F6FB),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: ZankoColors.primary.withValues(
                        alpha: isDark ? 0.35 : 0.25,
                      ),
                      width: 1,
                    ),
                  ),
                  child: Center(
                    child: Text(
                      sym,
                      style: TextStyle(
                        color: ZankoColors.primary,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  void _showFullScreenImage(String base64Str, String title) {
    try {
      final bytes = base64Decode(base64Str);
      showDialog(
        context: context,
        builder: (ctx) => Dialog(
          backgroundColor: Colors.black.withValues(alpha: 0.85),
          insetPadding: const EdgeInsets.all(12),
          child: Stack(
            alignment: Alignment.center,
            children: [
              InteractiveViewer(
                minScale: 0.8,
                maxScale: 4.0,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Image.memory(bytes, fit: BoxFit.contain),
                ),
              ),
              Positioned(
                top: 8,
                right: 8,
                child: IconButton(
                  icon: const HugeIcon(
                    icon: HugeIcons.strokeRoundedCancelCircle,
                    color: Colors.white70,
                    size: 32,
                  ),
                  onPressed: () => Navigator.pop(ctx),
                ),
              ),
            ],
          ),
        ),
      );
    } catch (_) {}
  }
}
