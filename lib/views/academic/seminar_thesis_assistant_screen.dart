import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../services/ai_service.dart';
import '../../services/auth_service.dart';
import '../../services/docx_generator_service.dart';
import '../../services/language_provider.dart';
import '../../services/pptx_generator_service.dart';
import '../../services/report_pdf_generator_service.dart';
import '../../data/kurdistan_universities_data.dart';
import '../../widgets/university_department_picker.dart';
import '../../theme.dart';
import '../payment/vip_upgrade_sheet.dart';

enum AssistantMode {
  seminar, // سیمینار (PowerPoint 8 Slides)
  report, // ڕاپۆرت (Academic Report 10 Sections / Word & PDF)
}

enum SeminarLanguage {
  kurdishSorani('کوردی (سۆرانی)', 'ku', '☀️'),
  kurdishBadini('کوردی (بادینی)', 'badini', '🏔️'),
  english('English', 'en', '🇬🇧'),
  arabic('العربية', 'ar', '🇸🇦');

  final String label;
  final String code;
  final String flag;
  const SeminarLanguage(this.label, this.code, this.flag);
}

class SeminarTopicProposal {
  final int index;
  final String titleKurdish;
  final String titleEnglish;
  final String summary;
  final String researchQuestion;

  SeminarTopicProposal({
    required this.index,
    required this.titleKurdish,
    required this.titleEnglish,
    required this.summary,
    required this.researchQuestion,
  });
}

enum ReportWritingStyle {
  academicComprehensive, // پەڕەگرافی ئەکادیمیی درێژ و تێروتەسەل بەبێ خاڵبەندی
  balancedStandard, // تێکەڵاو (پەڕەگرافی زانستی + خاڵە گرنگەکان)
  bulletStructured, // پوخت و خاڵبەندیی ڕێکخراو
}

enum ReportLengthLevel {
  words4000, // ئێجگار درێژ و زۆرترین وردەکاری (٤٠٠٠+ وشە)
  words3000, // زۆر درێژ و تێروتەسەل (٣٠٠٠+ وشە)
  words2000, // فراوان و دەوڵەمەند (٢٠٠٠+ وشە)
  standard, // مامناوەند و پوخت (١٠٠٠+ وشە)
}

class SeminarThesisAssistantScreen extends StatefulWidget {
  const SeminarThesisAssistantScreen({super.key});

  @override
  State<SeminarThesisAssistantScreen> createState() =>
      _SeminarThesisAssistantScreenState();
}

class _SeminarThesisAssistantScreenState
    extends State<SeminarThesisAssistantScreen> {
  AssistantMode _selectedMode = AssistantMode.seminar;
  SeminarLanguage _selectedLanguage = SeminarLanguage.kurdishSorani;
  ReportWritingStyle _selectedReportStyle =
      ReportWritingStyle.academicComprehensive;
  ReportLengthLevel _selectedReportLength = ReportLengthLevel.words4000;

  // Controllers
  final TextEditingController _topicSearchController = TextEditingController();
  final TextEditingController _seminarNotesController = TextEditingController();

  // Report Specific Controllers
  final TextEditingController _studentNameController = TextEditingController();
  final TextEditingController _supervisorNameController =
      TextEditingController();
  final TextEditingController _universityController = TextEditingController(
    text: 'زانکۆی سەڵاحەدین - هەولێر',
  );
  final TextEditingController _reportDeptController = TextEditingController(
    text: 'کۆلێژی زانست - بەشی تەکنەلۆجیای زانیاری',
  );
  final TextEditingController _academicYearController = TextEditingController(
    text: '2025 - 2026',
  );
  final TextEditingController _reportNotesController = TextEditingController();

  // University Logo Bytes
  Uint8List? _universityLogoBytes;
  String? _universityLogoName;

  bool _isLoading = false;
  int _researchPhase =
      0; // 0 = idle, 1 = deep literature search, 2 = applying student directives, 3 = slides synthesis
  String _researchStatusText = '';
  bool _isExportingPptx = false;
  bool _isExportingDocx = false;
  bool _isExportingPdf = false;
  bool _showReportAdvancedOptions = false;

  String? _generatedResult;
  String? _activeGeneratedTitle;
  List<SeminarTopicProposal> _suggestedTopics = [];

  // Slides State
  List<SlideModel> _parsedSlides = [];
  int _selectedSlideIndex = 0;

  // Report State
  AcademicReportModel? _parsedReport;
  int _selectedReportPageIndex = 0;

  final ScrollController _scrollController = ScrollController();

  LanguageProvider get _lang =>
      Provider.of<LanguageProvider>(context, listen: false);

  String _l(
    LanguageProvider lang, {
    required String en,
    required String ar,
    required String ku,
    String? badini,
  }) => lang.isEnglish
      ? en
      : (lang.isArabic
            ? ar
            : (lang.currentLanguage == AppLanguage.kurdishBadini &&
                      badini != null
                  ? badini
                  : ku));

  @override
  void initState() {
    super.initState();
    final appLang = Provider.of<LanguageProvider>(context, listen: false);
    if (appLang.isEnglish) {
      _selectedLanguage = SeminarLanguage.english;
      _universityController.text =
          KurdistanUniversitiesData.getLocalizedUniversityName(
            _universityController.text,
            'en',
          );
      _reportDeptController.text =
          KurdistanUniversitiesData.getLocalizedDepartmentName(
            _reportDeptController.text,
            'en',
          );
    } else if (appLang.isArabic) {
      _selectedLanguage = SeminarLanguage.arabic;
      _universityController.text =
          KurdistanUniversitiesData.getLocalizedUniversityName(
            _universityController.text,
            'ar',
          );
      _reportDeptController.text =
          KurdistanUniversitiesData.getLocalizedDepartmentName(
            _reportDeptController.text,
            'ar',
          );
    } else if (appLang.currentLanguage == AppLanguage.kurdishBadini) {
      _selectedLanguage = SeminarLanguage.kurdishBadini;
    }
    _loadSavedPreferencesAndProfile();
  }

  Future<void> _loadSavedPreferencesAndProfile() async {
    try {
      // 1. Auto-fill from user account profile if available
      final authService = Provider.of<AuthService>(context, listen: false);
      final user = authService.currentUser;

      if (user != null) {
        if (user.name.isNotEmpty && !user.isGuest) {
          _studentNameController.text = user.name;
        }
        if (user.universityName != null && user.universityName!.isNotEmpty) {
          _universityController.text = user.universityName!;
        }
        if (user.departmentName != null && user.departmentName!.isNotEmpty) {
          _reportDeptController.text = user.departmentName!;
        }
      }

      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;

      // 2. Supplement with saved local academic preferences
      final savedSupervisor = prefs.getString('academic_supervisor_name');
      if (savedSupervisor != null && savedSupervisor.isNotEmpty) {
        _supervisorNameController.text = savedSupervisor;
      }

      final savedUniv = prefs.getString('academic_university_name');
      if (savedUniv != null && savedUniv.isNotEmpty) {
        _universityController.text = savedUniv;
      }

      final savedDept = prefs.getString('academic_department_name');
      if (savedDept != null && savedDept.isNotEmpty) {
        _reportDeptController.text = savedDept;
      }

      final savedYear = prefs.getString('academic_year_session');
      if (savedYear != null && savedYear.isNotEmpty) {
        _academicYearController.text = savedYear;
      }

      // 3. Load default official academic emblem / logo if user hasn't set one
      if (_universityLogoBytes == null) {
        _loadDefaultUniversityLogo();
      }

      if (mounted) setState(() {});
    } catch (e) {
      debugPrint('Error loading academic preferences: $e');
    }
  }

  Future<void> _loadDefaultUniversityLogo() async {
    try {
      final byteData = await rootBundle.load('assets/images/logo.png');
      if (mounted) {
        setState(() {
          _universityLogoBytes = byteData.buffer.asUint8List();
          _universityLogoName = 'Official Academic Logo';
        });
      }
    } catch (_) {}
  }

  Future<void> _saveCoverPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_supervisorNameController.text.trim().isNotEmpty) {
        await prefs.setString(
          'academic_supervisor_name',
          _supervisorNameController.text.trim(),
        );
      }
      if (_universityController.text.trim().isNotEmpty) {
        await prefs.setString(
          'academic_university_name',
          _universityController.text.trim(),
        );
      }
      if (_reportDeptController.text.trim().isNotEmpty) {
        await prefs.setString(
          'academic_department_name',
          _reportDeptController.text.trim(),
        );
      }
      if (_academicYearController.text.trim().isNotEmpty) {
        await prefs.setString(
          'academic_year_session',
          _academicYearController.text.trim(),
        );
      }
    } catch (e) {
      debugPrint('Error saving preferences: $e');
    }
  }

  Future<void> _openUniversityPicker() async {
    final chosen = await UniversityDepartmentPicker.showUniversityPicker(
      context,
      selectedUniversityName: _universityController.text.trim(),
    );
    if (chosen != null && mounted) {
      setState(() {
        _universityController.text = _isEnglish
            ? chosen.nameEn
            : (_isArabic ? chosen.nameAr : chosen.nameKu);
        // Automatically suggest first department of this college/university
        if (chosen.departments.isNotEmpty) {
          _reportDeptController.text = chosen.departments.first;
        }
      });
      _saveCoverPreferences();
    }
  }

  Future<void> _openDepartmentPicker() async {
    final chosen = await UniversityDepartmentPicker.showDepartmentPicker(
      context,
      universityName: _universityController.text.trim(),
      selectedDepartmentName: _reportDeptController.text.trim(),
    );
    if (chosen != null && mounted) {
      setState(() {
        _reportDeptController.text = chosen;
      });
      _saveCoverPreferences();
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _topicSearchController.dispose();
    _seminarNotesController.dispose();
    _studentNameController.dispose();
    _supervisorNameController.dispose();
    _universityController.dispose();
    _reportDeptController.dispose();
    _academicYearController.dispose();
    _reportNotesController.dispose();
    super.dispose();
  }

  /// Modern Noto Naskh Arabic font for in-app Kurdish & academic display
  String? get _currentFontFamily => 'NotoNaskhArabic';

  bool get _isEnglish => _selectedLanguage == SeminarLanguage.english;
  bool get _isArabic => _selectedLanguage == SeminarLanguage.arabic;
  bool get _isBadini => _selectedLanguage == SeminarLanguage.kurdishBadini;

  // ─── University Logo Picker ────────────────────────────────────────────────
  Future<void> _pickUniversityLogo() async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
      );
      if (picked != null) {
        final bytes = await picked.readAsBytes();
        setState(() {
          _universityLogoBytes = bytes;
          _universityLogoName = picked.name;
        });
        _showSnackBar(
          _l(
            _lang,
            en: '✅ University logo loaded successfully',
            ar: '✅ تم تحميل شعار الجامعة بنجاح',
            ku: '✅ لۆگۆی زانکۆ بە سەرکەوتوویی دیاریکرا',
            badini: '✅ لۆگۆیێ زانکۆیێ ب سەرکەفتیانە هاتە دیاریکرن',
          ),
        );
      }
    } catch (e) {
      _showSnackBar(
        _l(
          _lang,
          en: '⚠️ Error picking logo: $e',
          ar: '⚠️ خطأ في اختيار الشعار: $e',
          ku: '⚠️ هەڵە لە هەڵبژاردنی لۆگۆ: $e',
        ),
      );
    }
  }

  void _removeUniversityLogo() {
    setState(() {
      _universityLogoBytes = null;
      _universityLogoName = null;
    });
  }

  // ─── Step 1: Suggest Related Topics ────────────────────────────────────────
  Future<void> _suggestRelatedTopics() async {
    final query = _topicSearchController.text.trim();
    if (query.isEmpty) {
      _showSnackBar(
        _l(
          _lang,
          en: 'Please enter your topic or academic field',
          ar: 'يرجى كتابة الموضوع أو التخصص العلمي',
          ku: 'تکایە ناوی بابەت یان بەشی زانستی بنووسە',
          badini: 'تکایە ناڤێ بابەتی یان پشکا زانستی بنڤێسە',
        ),
      );
      return;
    }

    final canProceed = await _checkVipLimit();
    if (!canProceed || !mounted) return;

    setState(() {
      _isLoading = true;
      _generatedResult = null;
      _suggestedTopics = [];
      _parsedSlides = [];
      _parsedReport = null;
    });

    final String langInstruction;
    if (_isEnglish) {
      langInstruction =
          'CRITICAL: Write all topic titles, summaries, and research questions 100% strictly in formal English.';
    } else if (_isArabic) {
      langInstruction =
          'مهم جداً: اكتب جميع العناوين والمحاور والملخصات والأسئلة البحثية بنسبة ١٠٠٪ باللغة العربية الفصحى الأكاديمية الرصينة.';
    } else if (_isBadini) {
      langInstruction =
          'زۆر گرنگە: هەموو ناونیشان، کورتەیا بیرۆکەیێ و پرسیارێن زانستی ١٠٠٪ ب زمانی کوردی بادینی (شێوەزارێ بەهدینی/بادینی یێ پاراو و ئەکادیمی وەک: ئەڤە، دێ، شێن، دڤێت، چێکرن، زانستی، و پەیڤێن بادینی) بنڤێسە.';
    } else {
      langInstruction =
          'زۆر گرنگە: هەموو ناونیشان، کورتە، و پرسیارە زانستییەکان ١٠٠٪ بە زمانی کوردی سۆرانی پاراو و ئەکادیمی بنووسە.';
    }

    final randomSeed = DateTime.now().millisecondsSinceEpoch % 10000;
    final modeLabel = _selectedMode == AssistantMode.seminar
        ? 'presentation seminar'
        : 'academic research report';

    final prompt =
        '''
You are a senior university professor, academic research director, and thesis committee chair.
Suggest 6 to 8 highly creative, diverse, innovative, and attractive $modeLabel topic proposals strictly related to: "$query".
$langInstruction

CRITICAL MANDATE FOR VARIETY & FRESHNESS (Seed: $randomSeed):
- Provide diverse, distinct angles (e.g. Theoretical Foundations, Cutting-edge Applied Innovations, Emerging Breakthroughs, Practical Case Studies, Policy & Ethical Dimensions, and System Optimization).
- DO NOT provide generic, repetitive, or cliché topics. Make every single topic compelling, academic, and specific to "$query".

Format each topic strictly as:
### 📌 Topic [Number]: [Specific Professional Topic Title]
- **Secondary**: [English Title if main is Kurdish/Arabic, or subtitle]
- **💡 Summary & Significance**: [Clear, comprehensive summary explaining the scientific value, real-world relevance, and depth of this topic]
- **❓ Research Question**: [The core scientific or practical question investigated by this topic]
''';

    try {
      final aiService = Provider.of<AiService>(context, listen: false);
      final response = await aiService.askTeacher(prompt, [], isVip: true);

      final bool isInvalid =
          response.trim().isEmpty ||
          response.contains('دەستپێبکەرەوە') ||
          response.contains('⚠️') ||
          response.contains('Error') ||
          response.contains('blocked') ||
          response.contains('بەڕێوەبردنی یادگە');

      final content = !isInvalid
          ? response
          : _generateFallbackTopicsText(query);
      _processTopicResponse(content, query);
    } catch (e) {
      final fallback = _generateFallbackTopicsText(query);
      _processTopicResponse(fallback, query);
    }
  }

  void _processTopicResponse(String rawText, String query) {
    var topics = _parseTopicProposals(rawText);
    if (topics.length < 2) {
      topics = _getFallbackTopicProposals(query);
    }
    setState(() {
      _generatedResult = rawText;
      _suggestedTopics = topics;
      _isLoading = false;
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          380,
          duration: const Duration(milliseconds: 600),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  List<SeminarTopicProposal> _parseTopicProposals(String rawText) {
    final List<SeminarTopicProposal> list = [];

    // Split on ### (with any optional emoji/symbols), ##, or **Topic ...**
    final blocks = rawText.split(
      RegExp(
        r'###\s*[^a-zA-Z0-9\u0600-\u06FF\n\r]*\s*(?:Topic|بابەت|بابەتی|بابەتێ|الموضوع|موضوع|المحور|محور|المقترح|مقترح|الفكرة|فكرة|العنوان|عنوان|\d+|[٠-٩]+)\s*[\d+٠-٩\-الأولالثانيرابعخامسسابعثامنتاسعاشر]*\s*[:\.\-]|(?:\*\*Topic\s*\d+:?\*\*)',
        caseSensitive: false,
      ),
    );

    int count = 1;
    for (var b in blocks) {
      final text = b.trim();
      if (text.isEmpty) continue;

      final lines = text.split('\n');
      String titleMain = lines.first
          .replaceAll(RegExp(r'^[:\-–\d️⃣\d\.\s]+'), '')
          .replaceAll('**', '')
          .replaceAll('###', '')
          .trim();
      String titleSecondary = '';
      String summary = '';
      String researchQ = '';

      for (var l in lines) {
        final line = l.trim();
        if (line.contains('ئینگلیزی') ||
            line.toLowerCase().contains('english') ||
            line.contains('Secondary') ||
            line.contains('العنوان الإنجليزي') ||
            line.contains('العنوان الثانوي') ||
            line.contains('الترجمة الإنجليزية')) {
          titleSecondary = line
              .split(':')
              .sublist(1)
              .join(':')
              .replaceAll('*', '')
              .trim();
        } else if (line.contains('کورتە') ||
            line.contains('پوختە') ||
            line.contains('بیرۆکە') ||
            line.contains('گرنگی') ||
            line.contains('Summary') ||
            line.contains('الملخص') ||
            line.contains('الأهمية') ||
            line.contains('ملخص')) {
          summary = line
              .split(':')
              .sublist(1)
              .join(':')
              .replaceAll('*', '')
              .trim();
        } else if (line.contains('پرسیار') ||
            line.contains('Research Question') ||
            line.contains('السؤال') ||
            line.contains('سؤال البحث') ||
            line.contains('الإشكالية')) {
          researchQ = line
              .split(':')
              .sublist(1)
              .join(':')
              .replaceAll('*', '')
              .trim();
        }
      }

      if (titleMain.isNotEmpty && titleMain.length > 3) {
        list.add(
          SeminarTopicProposal(
            index: count++,
            titleKurdish: titleMain,
            titleEnglish: titleSecondary.isNotEmpty
                ? titleSecondary
                : 'Academic Presentation & Research Report',
            summary: summary.isNotEmpty
                ? summary
                : (_isEnglish
                      ? 'Comprehensive academic investigation.'
                      : (_isArabic
                            ? 'دراسة علمية وأكاديمية متعمقة لتحليل المفاهيم والمناهج الحديثة.'
                            : (_isBadini
                                  ? 'ڤەکۆلین و دووڤچوونەکا زانستی یا سەردەم.'
                                  : 'توێژینەوە و لێکۆڵینەوەیەکی زانستیی سەردەمیانە.'))),
            researchQuestion: researchQ.isNotEmpty
                ? researchQ
                : (_isEnglish
                      ? 'How does this solve core research challenges?'
                      : (_isArabic
                            ? 'كيف تسهم هذه الدراسة في حل الإشكاليات وتطوير المنظومة العلمية؟'
                            : (_isBadini
                                  ? 'چەوا ئەڤ بابەتە دکاریت ئاریشەیێن زانستی چارەسەر بکەت؟'
                                  : 'چۆن ئەم بابەتە دەتوانێت کێشە زانستییەکان چارەسەر بکات؟'))),
          ),
        );
      }
    }

    // Return parsed topics directly without polluting with static fallbacks if we got 2+ topics
    if (list.length >= 2) {
      return list;
    }

    // Otherwise fill with fallback topics based on search query
    final fallbacks = _getFallbackTopicProposals(
      _topicSearchController.text.trim(),
    );
    for (var fb in fallbacks) {
      if (!list.any((t) => t.titleKurdish == fb.titleKurdish)) {
        list.add(
          SeminarTopicProposal(
            index: list.length + 1,
            titleKurdish: fb.titleKurdish,
            titleEnglish: fb.titleEnglish,
            summary: fb.summary,
            researchQuestion: fb.researchQuestion,
          ),
        );
      }
      if (list.length >= 6) break;
    }

    return list;
  }

  // ─── Step 2: Generate Full Seminar Presentation (8 Slides) ────────────────
  Future<void> _generateFullSeminar(String topicTitle) async {
    final canProceed = await _checkVipLimit();
    if (!canProceed || !mounted) return;

    _saveCoverPreferences();

    setState(() {
      _activeGeneratedTitle = topicTitle;
      _isLoading = true;
      _researchPhase = 1;
      _researchStatusText = _l(
        _lang,
        en: 'Phase 1: Conducting deep literature search & 2024-2026 empirical data retrieval...',
        ar: 'المرحلة ١: البحث الأكاديمي الشامل واستخراج دراسات وإحصائيات ٢٠٢٤-٢٠٢٦...',
        ku: 'قۆناغی ١: گەڕانی قووڵی زانستی بەدوای سەرچاوە و ئامارە نوێیەکان (٢٠٢٤ - ٢٠٢٦)...',
        badini:
            'قۆناغا ١: لێگەڕیانا هویر و ئەکادیمی یا ژێدەران و داتایێن نوو (٢٠٢٤ - ٢٠٢٦)...',
      );
      _generatedResult = null;
      _parsedSlides = [];
      _parsedReport = null;
      _selectedSlideIndex = 0;
    });

    final String langPrompt;
    if (_isEnglish) {
      langPrompt =
          '''
CRITICAL LANGUAGE MANDATE (100% STRICTLY IN ENGLISH):
- The ENTIRE presentation MUST be 100% in English. Absolutely NO Kurdish or Arabic words, characters, or phrases are allowed anywhere in the entire output!
- Translate the presentation topic "$topicTitle" into a prestigious academic English title and use it on Slide 1:
### 🔹 Slide 1: [Translated Academic English Title]
- All 8 slides, slide titles, paragraphs, metrics, and speaker notes MUST be strictly in English.
''';
    } else if (_isArabic) {
      langPrompt =
          '''
مهم جداً (١٠٠٪ باللغة العربية الفصحى الأكاديمية):
- اكتب كامل الشرائح والعناوين والملاحظات باللغة العربية الفصحى فقط بدون أي كلمات كردية أو أجنبية.
- ترجم عنوان الموضوع "$topicTitle" إلى عنوان أكاديمي فصيح واكتبه في الشريحة الأولى:
### 🔹 Slide 1: [العنوان الأكاديمي المترجم بالعربية]
''';
    } else if (_isBadini) {
      langPrompt =
          'زۆر گرنگە: هەموو ٨ سلایدان، ناڤ و ناونیشان، پاراگراف، ئامار و پەیڤێن پێشکێشکەری ١٠٠٪ ب زمانی کوردی بادینی (بەهدینی پاراو) بنڤێسە.';
    } else {
      langPrompt =
          'زۆر گرنگە: هەموو ٨ سلایدەکە، ناونیشانەکان، پاراگرافەکان، ئامار و وتاری پێشکەشکار ١٠٠٪ بە زمانی کوردی سۆرانی پاراو بنووسە.';
    }

    final effectiveDept = _reportDeptController.text.trim();
    final effectiveUniv = _universityController.text.trim();
    final effectiveYear = _academicYearController.text.trim();
    final studentName = _studentNameController.text.trim();
    final supervisorName = _supervisorNameController.text.trim();
    final customNotes = _seminarNotesController.text.trim();

    final academicContext =
        '''
ACADEMIC CONTEXT & DISCIPLINARY FOCUS:
- Academic Department / Field of Study: ${effectiveDept.isNotEmpty ? effectiveDept : 'General Academic Department'}
- University / College: ${effectiveUniv.isNotEmpty ? effectiveUniv : 'Kurdistan & International Higher Education'}
- Presentation Topic: "$topicTitle"
${effectiveYear.isNotEmpty ? '- Academic Year: $effectiveYear' : ''}
${studentName.isNotEmpty ? '- Presenter / Student: $studentName' : ''}
${supervisorName.isNotEmpty ? '- Academic Supervisor: $supervisorName' : ''}
MANDATORY: You MUST tailor the entire presentation to the specialized academic terminology, methodologies, and context of the department "$effectiveDept" and strictly address the topic "$topicTitle".
''';

    final studentRequirementsPrompt = customNotes.isNotEmpty
        ? '''
CRITICAL STUDENT CUSTOM REQUIREMENTS & INSTRUCTOR GUIDELINES (HIGHEST PRIORITY):
The student specified the following mandatory focus areas, key instructor requirements, or custom notes:
"$customNotes"
You MUST strictly prioritize, integrate, and feature these exact requirements prominently across all 8 slides. Every single angle or condition requested by the student MUST be thoroughly explored and presented.
'''
        : '';

    final modernAcademicRigorPrompt =
        '''
CONTEMPORARY 2024-2026 ACADEMIC RIGOR & SCHOLARLY EXCELLENCE MANDATE:
1. STATE-OF-THE-ART & CONTEMPORARY CONTENT (ناوەرۆکی زانستیی سەردەمیانە):
   - The content MUST reflect the most recent 2024-2026 scientific breakthroughs, modern methodologies, empirical benchmarks, and current real-world case studies in this field.
   - Strictly avoid obsolete, shallow, or generic filler. Provide high-level university-standard scholarly prose with exact percentages (٪), concrete metrics, and quantitative evidence.
2. UNIVERSAL TOPIC EXCELLENCE (بۆ هەموو بابەتێک بە بەرزیترین ئاست):
   - Whether the subject is in Medicine, Dentistry, Pharmacy, Nursing, Civil/Architecture/Electrical/Mechanical Engineering, IT/Software, Law, Politics, Business, Economics, Media, Fine Arts, Sports, or Humanities, treat it with authoritative academic depth.
3. RIGOROUS 8-SLIDE STRUCTURE & PROPORTIONAL VERTICAL BALANCE:
   - The presentation MUST contain exactly 8 sequentially structured slides.
   - For EACH SLIDE, write 4 to 5 detailed, articulate academic bullet points with bold leading terms (e.g. - **پێناسە و چەمکی سەرەکی**: ڕوونکردنەوەی تێروتەسەل...).
   - Each bullet point MUST be 25 to 35 words long, packed with valuable insights so that the slide content is rich, well-balanced, and elegantly fills the vertical height of the slide without leaving awkward blank spaces.
4. VISUAL FOCUS & PRESENTER GUIDANCE:
   - For EACH SLIDE, provide a distinct visual theme tag: 🖼️ **Visual Focus: [Precise theme matching $effectiveDept]**
   - For EACH SLIDE, provide insightful presenter delivery guidance: 🎙️ **تێبینی و ڕێنمایی پێشکەشکار: [Professional presentation advice]**
''';

    try {
      final aiService = Provider.of<AiService>(context, listen: false);

      // ─── STAGE 1: Deep Academic Research & Literature Investigation ───────────
      // First, conduct an exhaustive scientific investigation of the topic and student requirements
      final researchPrompt =
          '''
You are a senior university research professor and domain specialist in $effectiveDept.
Conduct an EXHAUSTIVE academic literature search and empirical investigation for the seminar topic: "$topicTitle".
$langPrompt

$academicContext

$studentRequirementsPrompt

INVESTIGATION MANDATE (تەواو تەواو بۆی بگەڕێ بە پێی داواکارییەکان):
1. Identify contemporary 2024-2026 scientific breakthroughs, quantitative metrics, percentages (٪), and empirical consensus in "$effectiveDept".
2. Granular theoretical foundations, core scientific mechanisms, and technical terminology.
3. Fully explore, analyze, and address every single point specified in the student's requirements: "$customNotes".
4. Compile verifiable APA academic citations (peer-reviewed journals, high-impact conferences 2023-2026).
5. Synthesize a comprehensive Academic Research Dossier outlining evidence and takeaways for all 8 slides.
''';

      String researchDossier = '';
      try {
        researchDossier = await aiService.askTeacher(
          researchPrompt,
          [],
          isVip: true,
        );
      } catch (_) {}

      if (mounted) {
        setState(() {
          _researchPhase = 2;
          _researchStatusText = _l(
            _lang,
            en: 'Phase 2: Analyzing findings & strictly applying student directives...',
            ar: 'المرحلة ٢: تحليل البيانات وتطبيق توجيهات وطلبات الطالب بدقة كاملة...',
            ku: 'قۆناغی ٢: شیکردنەوەی داتا و جێبەجێکردنی تەواوی داواکارییەکانی قوتابی...',
            badini:
                'قۆناغا ٢: شیکارکرنا ژێدەران و جێبەجێکرنا هەمی داخوازیێن قوتابی...',
          );
        });
      }

      // ─── STAGE 2: Slide Presentation Synthesis Based on Research Dossier ──────
      final synthesisPrompt =
          '''
You are a master presentation designer and academic lecturer.
Based on the following comprehensive Academic Research Dossier:
---
${researchDossier.trim().isNotEmpty ? researchDossier : 'Topic: $topicTitle in $effectiveDept'}
---

Now synthesize the complete, university-grade 8-slide academic PowerPoint presentation strictly on: "$topicTitle".
$langPrompt

$academicContext

$studentRequirementsPrompt

$modernAcademicRigorPrompt

SLIDE STRUCTURE & FORMAT:
### 🔹 Slide 1: $topicTitle
- **Overview & Scope**: Detailed academic point 1 (25-35 words with bold lead)
- **Core Thesis**: Detailed academic point 2 (25-35 words with bold lead)
- **Academic Relevance**: Detailed academic point 3 (25-35 words with bold lead)
- **Primary Objectives**: Detailed academic point 4 (25-35 words with bold lead)
- 🖼️ **Visual Focus**: [Precise visual theme for $effectiveDept]
- 🎙️ **تێبینی و ڕێنمایی پێشکەشکار**: [Professional presentation advice]

### 🔹 Slide 2: Theoretical Foundations & Literature Context
### 🔹 Slide 3: Core Problem Statement & Research Challenges
### 🔹 Slide 4: Strategic Research Objectives & Hypotheses
### 🔹 Slide 5: Methodology & Implementation Framework
### 🔹 Slide 6: Empirical Findings & Comparative Benchmarks
### 🔹 Slide 7: Critical Discussion & Practical Recommendations
### 🔹 Slide 8: Scientific Conclusion & APA References
- **Conclusion & Summary**: Key takeaway
- **Academic References**: Benchmark citations
- **Closing Gratitude**: ${_isEnglish ? 'Thank You for Your Attendance' : (_isArabic ? 'شكراً لحضوركم' : (_isBadini ? 'سوپاس بۆ ئامادەبوونا هەوە' : 'سوپاس بۆ ئامادەبوونتان'))}
''';

      if (mounted) {
        setState(() {
          _researchPhase = 3;
          _researchStatusText = _l(
            _lang,
            en: 'Phase 3: Synthesizing 8 slides with 100% unique HD visual themes...',
            ar: 'المرحلة ٣: صياغة الشرائح الثمانية وضبط التصاميم والصور الأكاديمية الفريدة...',
            ku: 'قۆناغی ٣: تەواوکردنی ٨ سلایدی ستاندارد بە وێنەی ناوازەی HD (بێ دووبارە)...',
            badini:
                'قۆناغا ٣: تەمامکرنا ٨ سلایدێن ستاندارد ب وێنەیێن تایبەت بێ دووبارەبوون...',
          );
        });
      }

      final response = await aiService.askTeacher(
        synthesisPrompt,
        [],
        isVip: true,
      );
      await _incrementUsage();

      final bool isInvalid =
          response.trim().isEmpty ||
          response.contains('دەستپێبکەرەوە') ||
          response.contains('⚠️') ||
          response.contains('Error') ||
          response.contains('blocked') ||
          response.contains('بەڕێوەبردنی یادگە');

      List<SlideModel> parsed = [];
      if (!isInvalid) {
        parsed = PptxGeneratorService.parseSlidesFromText(
          response,
          defaultTitle: topicTitle,
          department: effectiveDept,
        );
      }

      final content = (!isInvalid && parsed.length >= 6)
          ? response
          : _generateFallback8SlideSeminar(
              topicTitle,
              department: effectiveDept,
              customNotes: customNotes,
            );
      _processSeminarResponse(content, topicTitle);
    } catch (e) {
      final fallback = _generateFallback8SlideSeminar(
        topicTitle,
        department: effectiveDept,
        customNotes: customNotes,
      );
      _processSeminarResponse(fallback, topicTitle);
    }
  }

  void _processSeminarResponse(String rawText, String title) {
    final effectiveDept = _reportDeptController.text.trim();
    final customNotes = _seminarNotesController.text.trim();
    var slides = PptxGeneratorService.parseSlidesFromText(
      rawText,
      defaultTitle: title,
      department: effectiveDept,
    );

    // Enforce 8 academic slides minimum
    if (slides.length < 8) {
      final fallbackRaw = _generateFallback8SlideSeminar(
        title,
        department: effectiveDept,
        customNotes: customNotes,
      );
      final fallbackSlides = PptxGeneratorService.parseSlidesFromText(
        fallbackRaw,
        defaultTitle: title,
        department: effectiveDept,
      );
      if (slides.length < 4) {
        slides = fallbackSlides;
        rawText = fallbackRaw;
      } else {
        for (int i = slides.length; i < 8 && i < fallbackSlides.length; i++) {
          slides.add(fallbackSlides[i]);
        }
      }
    }
    // Guarantee 100% unique image for each slide with zero duplicates
    final seenPresentationUrls = <String>{};
    for (int i = 0; i < slides.length; i++) {
      final s = slides[i];
      if (s.imageUrl == null || seenPresentationUrls.contains(s.imageUrl)) {
        final freshUrl = PptxGeneratorService.getSlideSpecificImageUrl(
          title,
          i + 1,
          department: effectiveDept,
          slideTitle: s.title,
          visualPrompt: s.visualPrompt,
          usedUrls: seenPresentationUrls,
        );
        slides[i] = SlideModel(
          title: s.title,
          bulletPoints: s.bulletPoints,
          visualPrompt: s.visualPrompt,
          speakerNotes: s.speakerNotes,
          imageUrl: freshUrl,
          categoryTag: s.categoryTag,
        );
        seenPresentationUrls.add(freshUrl);
      } else {
        seenPresentationUrls.add(s.imageUrl!);
      }
    }

    String effectiveTitle = title;
    if (slides.isNotEmpty && slides.first.title.isNotEmpty) {
      if (_isEnglish &&
          !RegExp(r'[\u0600-\u06FF]').hasMatch(slides.first.title)) {
        effectiveTitle = slides.first.title;
      } else if (_isArabic) {
        effectiveTitle = slides.first.title;
      }
    }

    // Clean duplicate thank-you bullets from previous slides so Slide 8 remains pure academic content
    for (int i = 0; i < slides.length; i++) {
      final s = slides[i];
      final isLast = i == slides.length - 1;
      if (!isLast) {
        final cleanedBullets = s.bulletPoints
            .where(
              (b) =>
                  !b.contains('سوپاس بۆ ئامادەبوونتان') &&
                  !b.contains('شكراً لحضوركم') &&
                  !b.toLowerCase().contains('thank you for your attendance'),
            )
            .toList();
        if (cleanedBullets.length != s.bulletPoints.length) {
          slides[i] = SlideModel(
            title: s.title,
            bulletPoints: cleanedBullets,
            visualPrompt: s.visualPrompt,
            speakerNotes: s.speakerNotes,
            imageUrl: s.imageUrl,
            categoryTag: s.categoryTag,
          );
        }
      }
    }

    // Ensure a dedicated final slide titled "Thank you for your attendance" (سوپاس بۆ ئامادەبوونتان)
    final hasClosingSlide =
        slides.isNotEmpty &&
        (slides.last.title.contains('سوپاس') ||
            slides.last.title.contains('شكراً') ||
            slides.last.title.contains('شكرا') ||
            slides.last.title.toLowerCase().contains('thank you') ||
            slides.last.title.contains('ئامادەبوون') ||
            slides.last.title.contains('ئامادەبوونا'));

    if (!hasClosingSlide && slides.isNotEmpty) {
      final thankYouTitle = PptxGeneratorService.getThankYouMessage(
        _selectedLanguage.code,
      );
      final closingImg = PptxGeneratorService.getSlideSpecificImageUrl(
        title,
        slides.length + 1,
        department: effectiveDept,
        slideTitle: thankYouTitle,
        usedUrls: seenPresentationUrls,
      );
      seenPresentationUrls.add(closingImg);
      slides.add(
        SlideModel(
          title: thankYouTitle,
          bulletPoints: [
            _isEnglish
                ? 'Thank you sincerely for your attendance and valuable attention'
                : (_isArabic
                      ? 'شكراً جزيلاً لحضوركم الكريم واهتمامكم القيم'
                      : (_isBadini
                            ? 'سوپاس بۆ ئامادەبوونا هەوە و دەمێ هەوە یێ زێڕین'
                            : 'سوپاس بۆ ئامادەبوونتان و کاتی بەنرختان لەم پرێزێنتەیشنەدا')),
            _isEnglish
                ? 'Open Floor for Academic Inquiries & Critical Discussion'
                : (_isArabic
                      ? 'فتح باب الحوار والأسئلة الأكاديمية والمداخلات العلمية'
                      : (_isBadini
                            ? 'دەلیڤە یا ڤەکرییە بۆ پرسیار و دانوستاندنا زانستی'
                            : 'دەرگای پرسیار، ڕاگۆڕینەوە و گفتوگۆی زانستی واڵایە')),
            _isEnglish
                ? 'Appreciation to Academic Committee, Supervisors & Faculty'
                : (_isArabic
                      ? 'خالص التقدير للأساتذة المشرفين ولجنة المناقشة الموقرة'
                      : (_isBadini
                            ? 'پێزانین بۆ مامۆستایێن سەرپەرشتیار و لێژنا بەڕێز'
                            : 'سوپاس و پێزانین بۆ مامۆستای سەرپەرشتیار و لێژنەی بەڕێز')),
          ],
          visualPrompt:
              'Academic presentation conclusion with audience applause and Q&A session',
          imageUrl: closingImg,
          categoryTag: _isEnglish ? 'Conclusion & Q&A' : 'کۆتایی و گفتوگۆ',
          speakerNotes: _isEnglish
              ? 'Express warm gratitude to the committee and audience, then open the floor for questions.'
              : 'سوپاسی ئامادەبووان و لێژنەی بەڕێز دەکرێت و دەرفەت بۆ پرسیارەکان دەکرێتەوە.',
        ),
      );
    }

    setState(() {
      _activeGeneratedTitle = effectiveTitle;
      _generatedResult = rawText;
      _parsedSlides = slides;
      _selectedSlideIndex = 0;
      _isLoading = false;
      _researchPhase = 0;
      _researchStatusText = '';
    });
  }

  // ─── Step 3: Generate Academic Report ──────────────────────────────────────
  Future<void> _generateAcademicReport(String reportTitle) async {
    final canProceed = await _checkVipLimit();
    if (!canProceed || !mounted) return;

    _saveCoverPreferences();

    if (reportTitle.isEmpty) {
      _showSnackBar(
        _l(
          _lang,
          en: 'Please enter the report title',
          ar: 'يرجى إدخال عنوان التقرير الأكاديمي',
          ku: 'تکایە ناونیشانی سەرەکی ڕاپۆرت بنووسە',
          badini: 'تکایە ناڤێ ڕاپۆرتێ بنڤێسە',
        ),
      );
      return;
    }

    setState(() {
      _activeGeneratedTitle = reportTitle;
      _isLoading = true;
      _generatedResult = null;
      _parsedReport = null;
      _parsedSlides = [];
      _selectedReportPageIndex = 0;
    });

    final String langPrompt;
    if (_isEnglish) {
      langPrompt =
          '''
CRITICAL LANGUAGE MANDATE (100% STRICTLY IN ENGLISH):
- The ENTIRE 8-page academic report MUST be written 100% strictly in academic English. Absolutely NO Kurdish or Arabic words, characters, or phrases are allowed anywhere in the output!
- Translate the topic "$reportTitle" into a prestigious academic English title and output it on the very first line:
### Title: [Full Translated Academic Title in English]
- Write all 10 numbered sections, Table of Contents, and 6 references 100% strictly in English.
''';
    } else if (_isArabic) {
      langPrompt =
          '''
مهم جداً (١٠٠٪ باللغة العربية الفصحى الأكاديمية):
- اكتب كامل التقرير والمحاور العشرة وفهرس المحتويات والمراجع الستة بنسبة ١٠٠٪ باللغة العربية الفصحى الرصينة بدون أي كلمات كردية أو أجنبية.
- ترجم عنوان التقرير "$reportTitle" إلى عنوان أكاديمي فصيح واكتبه في السطر الأول:
### Title: [العنوان الأكاديمي المترجم بالعربية]
''';
    } else if (_isBadini) {
      langPrompt =
          'زۆر گرنگە: هەموو ١٠ تەوەرێن سەرەکی، پێڕستا ناڤەڕۆکێ و ٦ ژێدەرێن زانستی ب زمانی کوردیێ بادینی یێ ئەکادیمی و پاراو بنڤێسە. پیتێن (ڕ، ڵ، ۆ، ێ، ە، ڤ) ب دروستی بنڤێسە و ڕستەیان ب شێوازەکێ دەولەمەندێ زانستی دابڕێژە.';
    } else {
      langPrompt =
          'زۆر گرنگە: هەموو ١٠ تەوەرە سەرەکییەکان، پێڕستی ناوەڕۆک و ٦ سەرچاوە زانستییەکان بە زمانی کوردیی سۆرانیی ئەکادیمیی پاراو و بە ڕێنووسێکی یەکگرتووی بێ خەوش و بێ هەڵەی ڕێزمانی بنووسە. پیتەکانی (ڕ، ڵ، ۆ، ێ، ە) بە دروستی بنووسە و ڕستەکان بە شێوازی دەوڵەمەندی زانستی دابڕێژە.';
    }

    String stylePrompt = '';
    switch (_selectedReportStyle) {
      case ReportWritingStyle.academicComprehensive:
        stylePrompt = '''
CRITICAL STYLE & FORMATTING MANDATE (DEEP ACADEMIC PROSE):
- Write in continuous, highly detailed, scholarly academic paragraphs.
- DO NOT use short bullet points or brief summaries. Use rich, extensive academic prose (3-4 detailed paragraphs per section, at least 300-450 words for each section, reaching 2000+ total words).
- Elaborate deeply on the scientific theories, underlying molecular/computational/biochemical mechanisms, empirical findings, and rigorous academic analyses.
''';
        break;
      case ReportWritingStyle.balancedStandard:
        stylePrompt = '''
CRITICAL STYLE & FORMATTING MANDATE (BALANCED NARRATIVE & HIGHLIGHTS):
- For each section, write 2-3 rich, extensive academic paragraphs providing in-depth theoretical and empirical explanations.
- Follow the paragraphs with 3-4 structured, highly detailed analytical bullet points explaining key components or mechanisms.
''';
        break;
      case ReportWritingStyle.bulletStructured:
        stylePrompt = '''
CRITICAL STYLE & FORMATTING MANDATE (STRUCTURED BULLET POINTS):
- For each section, write a clear, rich introductory paragraph followed by comprehensive, detailed, well-explained analytical points.
''';
        break;
    }

    String depthPrompt = '';
    switch (_selectedReportLength) {
      case ReportLengthLevel.words4000:
        depthPrompt = '''
CRITICAL LENGTH MANDATE: EXPAND ALL 10 SECTIONS TO ULTRA-DETAILED MAXIMUM ACADEMIC LENGTH (4000+ TOTAL WORDS).
- Each section MUST contain at least 400-500 words across 4-6 rich, dense scholarly paragraphs.
- Provide comprehensive historical context, in-depth theoretical foundations, granular chemical/computational/biochemical/mathematical mechanisms, real-world case studies, empirical benchmarks, and exhaustive analytical discussions.
''';
        break;
      case ReportLengthLevel.words3000:
        depthPrompt = '''
CRITICAL LENGTH MANDATE: EXPAND ALL 10 SECTIONS TO SUPER LONG IN-DEPTH ACADEMIC LENGTH (3000+ TOTAL WORDS).
- Each section MUST contain at least 300-400 words across 3-5 rich, scholarly paragraphs.
- Elaborate deeply on literature background, practical applications, sub-system integrations, comparative paradigms, and thorough academic conclusions.
''';
        break;
      case ReportLengthLevel.words2000:
        depthPrompt = '''
CRITICAL LENGTH MANDATE: EXPAND ALL 10 SECTIONS TO COMPREHENSIVE ACADEMIC DEPTH (2000+ TOTAL WORDS).
- Each section MUST contain at least 200-250 words across 3-4 detailed academic paragraphs.
''';
        break;
      case ReportLengthLevel.standard:
        depthPrompt =
            'Provide standard university-grade academic coverage for each of the 10 sections (1000-1500 total words).';
        break;
    }

    final formalToneMandate = '''
STRICT ACADEMIC REGISTER & UNIVERSITY-GRADE FORMALITY MANDATE (100% STRICTLY ENFORCED):
- Write at the highest level of scholarly academic rigor, equivalent to an article published in a world-class academic journal (e.g. Nature, Lancet, IEEE Transactions, Oxford Academic Press) or a prestigious university textbook.
- Tone: Formal, authoritative, objective, precise, scholarly, and analytically exhaustive.
- References: Must be formatted in standard APA 7th Edition or IEEE format including credible authors/institutions, publication year, comprehensive publication title, journal/publisher, and DOI/URL.
''';

    final customNotes = _reportNotesController.text.trim();
    final customRequirements = customNotes.isNotEmpty
        ? '''
CRITICAL STUDENT CUSTOM REQUIREMENTS & FOCUS INSTRUCTIONS (HIGHEST PRIORITY):
The student specified the following specific focus areas, sub-topics, guidelines, or instructor notes:
"$customNotes"
You MUST strictly integrate, address, and thoroughly analyze these exact requirements within the 10 report sections.
'''
        : '';

    final prompt =
        '''
You are a distinguished university professor, research scientist, and academic author.
Write a comprehensive, publication-grade, exceptionally thorough 8-page academic research report specifically and exclusively about the topic: "$reportTitle".
$langPrompt

$customRequirements

$formalToneMandate

$stylePrompt

$depthPrompt

CRITICAL REPORT STRUCTURE:
You MUST structure the report into exactly 10 comprehensive, logically progressive academic sections strictly customized to "$reportTitle":

### Table of Contents
1. [Section 1 Title - Introduction & Scientific Scope]
2. [Section 2 Title - Foundational Theories, Concepts & Background]
3. [Section 3 Title - Core Architecture, Key Components & Structures]
4. [Section 4 Title - Operational Mechanisms, Methodologies & Workflows]
5. [Section 5 Title - In-Depth Scientific Analysis & Functional Dynamics]
6. [Section 6 Title - Practical Implementations, Contemporary Innovations & Case Studies]
7. [Section 7 Title - Comparative Matrix, Performance Metrics & System Integration]
8. [Section 8 Title - Challenges, Technical/Ethical Limitations & Risk Management]
9. [Section 9 Title - Future Horizons, Emerging Trends & Next-Generation Paradigms]
10. [Section 10 Title - Academic Findings, Strategic Recommendations & Comprehensive Conclusion]

### 1. [Section 1 Title]
[Write extensive academic text introducing $reportTitle, defining core terminologies, historical background, and fundamental academic and industrial relevance across multiple rich paragraphs...]

### 2. [Section 2 Title]
[Write extensive academic text detailing the underlying scientific/theoretical framework, foundational models, and scholarly literature governing $reportTitle across multiple rich paragraphs...]

### 3. [Section 3 Title]
[Detailed academic content breaking down the primary structural components, essential modules, and underlying architectural layers of $reportTitle across multiple rich paragraphs...]

### 4. [Section 4 Title]
[Detailed academic content analyzing the operational workflows, experimental/computational methodologies, and process flows of $reportTitle across multiple rich paragraphs...]

### 5. [Section 5 Title]
[Detailed academic content providing in-depth analysis, scientific mechanisms, data processing, and catalytic/functional dynamics of $reportTitle across multiple rich paragraphs...]

### 6. [Section 6 Title]
[Detailed academic content evaluating real-world implementations, clinical/industrial/technological applications, and modern innovations related to $reportTitle across multiple rich paragraphs...]

### 7. [Section 7 Title]
[Detailed academic content presenting rigorous comparative evaluations, benchmarks, efficiency metrics, and integration with adjacent systems across multiple rich paragraphs...]

### 8. [Section 8 Title]
[Detailed academic content examining prevalent vulnerabilities, logistical/theoretical challenges, ethical and security considerations, and mitigation strategies across multiple rich paragraphs...]

### 9. [Section 9 Title]
[Detailed academic content exploring emerging breakthroughs, transformative innovations, and next-generation research horizons in $reportTitle across multiple rich paragraphs...]

### 10. [Section 10 Title]
[Detailed academic content synthesizing key findings, critical research implications, strategic recommendations for universities and practitioners, and a powerful final conclusion across multiple rich paragraphs...]

### References
1. [Author/Organization (2024). Full Title. Academic Journal/Publisher. DOI/URL]
2. [Author/Organization (2025). Full Title. Academic Journal/Publisher. DOI/URL]
3. [Author/Organization (2023). Full Title. Academic Journal/Publisher. DOI/URL]
4. [Author/Organization (2024). Full Title. Academic Journal/Publisher. DOI/URL]
5. [Author/Organization (2025). Full Title. Academic Journal/Publisher. DOI/URL]
6. [Author/Organization (2024). Full Title. Academic Journal/Publisher. DOI/URL]
''';

    try {
      final aiService = Provider.of<AiService>(context, listen: false);
      final response = await aiService.askTeacher(prompt, [], isVip: true);
      await _incrementUsage();

      final bool isInvalid =
          response.trim().isEmpty ||
          response.contains('دەستپێبکەرەوە') ||
          response.contains('⚠️') ||
          response.contains('Error') ||
          response.contains('blocked') ||
          response.contains('بەڕێوەبردنی یادگە');

      final content = !isInvalid
          ? response
          : _generateFallback12PageReportText(reportTitle);
      _processReportResponse(content, reportTitle);
    } catch (e) {
      final fallback = _generateFallback12PageReportText(reportTitle);
      _processReportResponse(fallback, reportTitle);
    }
  }

  void _processReportResponse(String rawText, String title) {
    String resolvedTitle = title;
    final titleMatch = RegExp(
      r'^(?:#+\s*)?(?:Title|ناونیشان|العنوان|بابەت)\s*:\s*(.+)$',
      multiLine: true,
      caseSensitive: false,
    ).firstMatch(rawText);
    if (titleMatch != null && titleMatch.group(1)!.trim().isNotEmpty) {
      resolvedTitle = titleMatch
          .group(1)!
          .trim()
          .replaceAll('**', '')
          .replaceAll('"', '');
    } else if (_isEnglish && RegExp(r'[\u0600-\u06FF]').hasMatch(title)) {
      final sec1Match = RegExp(
        r'###\s*1\.\s*(.+)',
        caseSensitive: false,
      ).firstMatch(rawText);
      if (sec1Match != null &&
          !RegExp(r'[\u0600-\u06FF]').hasMatch(sec1Match.group(1)!)) {
        resolvedTitle = sec1Match
            .group(1)!
            .trim()
            .replaceAll('**', '')
            .replaceAll('"', '');
      }
    }

    final effectiveUniv = KurdistanUniversitiesData.getLocalizedUniversityName(
      _universityController.text.trim(),
      _selectedLanguage.code,
    );
    final effectiveDept = KurdistanUniversitiesData.getLocalizedDepartmentName(
      _reportDeptController.text.trim(),
      _selectedLanguage.code,
    );

    final report = DocxGeneratorService.parseReportFromText(
      rawText: rawText,
      title: resolvedTitle,
      studentName: _studentNameController.text.trim(),
      supervisorName: _supervisorNameController.text.trim(),
      universityName: effectiveUniv,
      departmentName: effectiveDept,
      academicYear: _academicYearController.text.trim(),
      logoBytes: _universityLogoBytes,
      languageCode: _selectedLanguage.code,
    );

    setState(() {
      _activeGeneratedTitle = resolvedTitle;
      _generatedResult = rawText;
      _parsedReport = report;
      _selectedReportPageIndex = 0;
      _isLoading = false;
    });
  }

  // ─── VIP Export Limit Check ───────────────────────────────────────────────
  Future<bool> _checkVipExportLimit(String fileType) async {
    final authService = Provider.of<AuthService>(context, listen: false);
    final isVip = authService.currentUser?.isVip ?? false;
    if (isVip || kDebugMode) return true;

    final prefs = await SharedPreferences.getInstance();
    final exportCount = prefs.getInt('academic_export_count') ?? 0;

    if (exportCount >= 5) {
      if (!mounted) return false;
      final lang = _lang;
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          title: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Text('👑', style: TextStyle(fontSize: 24)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _l(
                    lang,
                    en: 'Unlimited Academic Exports',
                    ar: 'تحميل غير محدود للملفات الأكاديمية',
                    ku: 'داگرتنی بێسنووری فایلی ئەکادیمی',
                  ),
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _l(
                  lang,
                  en: 'Free users can download only 1 $fileType file for free.\nPrint shops charge 15,000+ IQD per file, while with Zanko AI VIP you get unlimited Word & PowerPoint exports for only 5,000 IQD/month!',
                  ar: 'يمكن للمستخدمين العاديين تحميل ملف $fileType واحد فقط مجاناً.\nتتقاضى المكاتب أكثر من ١٥,٠٠٠ د.ع لكل ملف، بينما مع Zanko AI VIP يمكنك تحميل جميع السيمينارات والتقارير بصيغة Word و PowerPoint بـ ٥,٠٠٠ د.ع شهرياً فقط!',
                  ku: 'بەکارهێنەرانی ئاسایی تەنها دەتوانن ١ فایلی $fileType بەخۆڕایی دابگرن.\nلە مەکتەبەکان بۆ هەر فایلێک ١٥,٠٠٠+ د.ع وەردەگرن، بەڵام لە Zanko AI بە تەنها ٥,٠٠٠ د.ع مانگێک هەموو سێمینار و ڕاپۆرتەکانت بە فایلی وۆرد و پاوەرپۆینت دابگرە!',
                ),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13, height: 1.5),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: ZankoColors.primary.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: ZankoColors.primary.withValues(alpha: 0.4),
                  ),
                ),
                child: Row(
                  children: [
                    const Text('💡', style: TextStyle(fontSize: 16)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _l(
                          lang,
                          en: 'Instant presentation-ready Word & PowerPoint downloads!',
                          ar: 'تحميل مباشر بصيغة Word و PowerPoint جاهز للتقديم!',
                          ku: 'داگرتنی ڕاستەوخۆ بە فۆرماتی Word و PowerPoint ئامادەکراو بۆ پێشکەشکردن!',
                        ),
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                          color: ZankoColors.primary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: Text(
                      _l(lang, en: 'Later', ar: 'لاحقاً', ku: 'دواتر'),
                      style: const TextStyle(color: Colors.grey),
                    ),
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.pop(ctx);
                      showModalBottomSheet(
                        context: context,
                        isScrollControlled: true,
                        backgroundColor: Colors.transparent,
                        builder: (_) => const VipUpgradeSheet(),
                      );
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFB8860B),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Text(
                      _l(
                        lang,
                        en: 'Upgrade to VIP 👑',
                        ar: 'الترقية إلى VIP 👑',
                        ku: 'بەرزکردنەوە بۆ VIP 👑',
                      ),
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
      return false;
    }

    await prefs.setInt('academic_export_count', exportCount + 1);
    return true;
  }

  // ─── Export Word (.docx) ───────────────────────────────────────────────────
  Future<void> _exportDocx() async {
    if (_parsedReport == null) {
      _showSnackBar(
        _l(
          _lang,
          en: 'Please generate the report first',
          ar: 'يرجى إنشاء التقرير أولاً',
          ku: 'تکایە سەرەتا ڕاپۆرتەکە دروست بکە',
        ),
      );
      return;
    }

    final allowed = await _checkVipExportLimit('Word (.docx)');
    if (!allowed || !mounted) return;

    setState(() => _isExportingDocx = true);
    try {
      await DocxGeneratorService.exportAndShareDocx(_parsedReport!);
      _showSnackBar(
        _l(
          _lang,
          en: '✅ Word (.docx) document created successfully',
          ar: '✅ تم إنشاء ملف Word (.docx) بنجاح',
          ku: '✅ فایلی وۆرد (.docx) بە سەرکەوتوویی دروستکرا',
        ),
      );
    } catch (e) {
      _showSnackBar(
        _l(
          _lang,
          en: '⚠️ Error creating Word file: $e',
          ar: '⚠️ خطأ في إنشاء ملف Word: $e',
          ku: '⚠️ هەڵە لە دروستکردنی فایلی وۆرد: $e',
        ),
      );
    } finally {
      if (mounted) setState(() => _isExportingDocx = false);
    }
  }

  // ─── Export PDF (.pdf) ─────────────────────────────────────────────────────
  Future<void> _exportPdf() async {
    if (_parsedReport == null) {
      _showSnackBar(
        _l(
          _lang,
          en: 'Please generate the report first',
          ar: 'يرجى إنشاء التقرير أولاً',
          ku: 'تکایە سەرەتا ڕاپۆرتەکە دروست بکە',
        ),
      );
      return;
    }

    final allowed = await _checkVipExportLimit('PDF (.pdf)');
    if (!allowed || !mounted) return;

    setState(() => _isExportingPdf = true);
    try {
      await ReportPdfGeneratorService.exportAndSharePdf(_parsedReport!);
      _showSnackBar(
        _l(
          _lang,
          en: '✅ PDF document created and opened successfully',
          ar: '✅ تم إنشاء وفتح ملف PDF بنجاح',
          ku: '✅ فایلی پڕۆفیشناڵی PDF بە سەرکەوتوویی دروستکرا',
        ),
      );
    } catch (e) {
      _showSnackBar(
        _l(
          _lang,
          en: '⚠️ Error creating PDF file: $e',
          ar: '⚠️ خطأ في إنشاء ملف PDF: $e',
          ku: '⚠️ هەڵە لە دروستکردنی فایلی PDF: $e',
        ),
      );
    } finally {
      if (mounted) setState(() => _isExportingPdf = false);
    }
  }

  // ─── Export PPTX (.pptx) ───────────────────────────────────────────────────
  Future<void> _exportPptx() async {
    if (_parsedSlides.isEmpty &&
        (_generatedResult == null || _generatedResult!.isEmpty)) {
      _showSnackBar(
        _l(
          _lang,
          en: 'Please generate the seminar with AI first',
          ar: 'يرجى إنشاء السيمينار بالذكاء الاصطناعي أولاً',
          ku: 'تکایە سەرەتا سیمینارەکە بە AI دروست بکە',
        ),
      );
      return;
    }

    final allowed = await _checkVipExportLimit('PowerPoint (.pptx)');
    if (!allowed || !mounted) return;

    setState(() => _isExportingPptx = true);

    try {
      String title =
          _activeGeneratedTitle ??
          (_topicSearchController.text.trim().isNotEmpty
              ? _topicSearchController.text.trim()
              : (_parsedSlides.isNotEmpty
                    ? _parsedSlides.first.title
                    : 'Seminar Presentation'));

      final effectiveUniv =
          KurdistanUniversitiesData.getLocalizedUniversityName(
            _universityController.text.trim(),
            _selectedLanguage.code,
          );
      final effectiveDept =
          KurdistanUniversitiesData.getLocalizedDepartmentName(
            _reportDeptController.text.trim(),
            _selectedLanguage.code,
          );

      await PptxGeneratorService.exportAndSharePptx(
        slides: _parsedSlides,
        rawContent: _generatedResult,
        title: title,
        languageCode: _selectedLanguage.code,
        studentName: _studentNameController.text.trim(),
        supervisorName: _supervisorNameController.text.trim(),
        university: effectiveUniv,
        department: effectiveDept,
        logoBytes: _universityLogoBytes,
      );

      _showSnackBar(
        _l(
          _lang,
          en: '✅ PowerPoint (.pptx) file created successfully',
          ar: '✅ تم إنشاء ملف PowerPoint (.pptx) بنجاح',
          ku: '✅ فایلی PowerPoint (.pptx) بە سەرکەوتوویی دروستکرا',
        ),
      );
    } catch (e, stack) {
      debugPrint('Error exporting PPTX: $e\n$stack');
      final lang = _lang;
      _showSnackBar(
        _l(
          lang,
          en: '⚠️ Error creating PowerPoint file: $e',
          ar: '⚠️ خطأ في إنشاء ملف PowerPoint: $e',
          ku: '⚠️ هەڵە لە دروستکردنی فایلی پاوەرپۆینت: $e',
        ),
      );
    } finally {
      if (mounted) setState(() => _isExportingPptx = false);
    }
  }

  void _copyToClipboard() {
    if (_generatedResult != null) {
      Clipboard.setData(ClipboardData(text: _generatedResult!));
      final lang = _lang;
      _showSnackBar(
        _l(
          lang,
          en: '✅ Text copied to clipboard',
          ar: '✅ تم نسخ النص إلى الحافظة',
          ku: '✅ دەقەکە کۆپی کرا',
        ),
      );
    }
  }

  void _showSnackBar(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg, style: TextStyle(fontFamily: _currentFontFamily)),
        backgroundColor: ZankoColors.primary,
      ),
    );
  }

  Future<bool> _checkVipLimit() async {
    final authService = Provider.of<AuthService>(context, listen: false);
    final isVip = authService.currentUser?.isVip ?? false;
    if (isVip || kDebugMode) return true;

    final prefs = await SharedPreferences.getInstance();
    final usage = prefs.getInt('seminar_usage_count') ?? 0;

    if (usage >= 2) {
      if (!mounted) return false;
      final lang = _lang;
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          title: Text(
            _l(
              lang,
              en: '🔒 Free Plan Limit',
              ar: '🔒 حد المستخدم المجاني',
              ku: '🔒 سنوورداری بەکارهێنەری ئاسایی',
            ),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: _currentFontFamily,
              fontWeight: FontWeight.bold,
              fontSize: 16,
            ),
          ),
          content: Text(
            _l(
              lang,
              en: 'Free users can create up to 2 AI seminars or reports.\nUpgrade your account to VIP for unlimited generation 👑',
              ar: 'يمكن للمستخدمين العاديين إنشاء سيمينارين أو تقريرين فقط بالذكاء الاصطناعي.\nقم بترقية حسابك إلى VIP للإنشاء غير المحدود 👑',
              ku: 'بەکارهێنەرانی ئاسایی تەنها دەتوانن ٢ سیمینار یان ڕاپۆرت بە AI دروست بکەن.\nبۆ دروستکردنی بێسنوور هەژمارەکەت بەرز بکەرەوە بۆ VIP 👑',
            ),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: _currentFontFamily,
              fontSize: 14,
              height: 1.5,
            ),
          ),
          actions: [
            Center(
              child: ElevatedButton.icon(
                onPressed: () {
                  Navigator.pop(ctx);
                  showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    backgroundColor: Colors.transparent,
                    builder: (_) => const VipUpgradeSheet(),
                  );
                },
                icon: const Icon(
                  CupertinoIcons.star_fill,
                  color: Colors.white,
                  size: 18,
                ),
                label: Text(
                  _l(
                    lang,
                    en: 'Upgrade to VIP 👑',
                    ar: 'الترقية إلى VIP 👑',
                    ku: 'بەرزکردنەوە بۆ VIP 👑',
                  ),
                  style: TextStyle(
                    fontFamily: _currentFontFamily,
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: ZankoColors.accent,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 12,
                  ),
                ),
              ),
            ),
          ],
        ),
      );
      return false;
    }
    return true;
  }

  Future<void> _incrementUsage() async {
    final authService = Provider.of<AuthService>(context, listen: false);
    final isVip = authService.currentUser?.isVip ?? false;
    if (!isVip) {
      final prefs = await SharedPreferences.getInstance();
      final usage = prefs.getInt('seminar_usage_count') ?? 0;
      await prefs.setInt('seminar_usage_count', usage + 1);
    }
  }

  // ─── Trigger generation directly from topic proposal or input ─────────────
  void _handleTopicSelection(String topicTitle) {
    if (_selectedMode == AssistantMode.seminar) {
      _generateFullSeminar(topicTitle);
    } else {
      _generateAcademicReport(topicTitle);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final lang = Provider.of<LanguageProvider>(context);
    final isLtr = lang.isEnglish;
    final themeColor = _selectedMode == AssistantMode.seminar
        ? const Color(0xFF7D2AE8)
        : const Color(0xFFF97316);

    return Directionality(
      textDirection: isLtr ? TextDirection.ltr : TextDirection.rtl,
      child: Scaffold(
        backgroundColor: isDark
            ? ZankoColors.darkBackground
            : ZankoColors.background,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(CupertinoIcons.back),
            onPressed: () => Navigator.pop(context),
          ),
          title: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                _selectedMode == AssistantMode.seminar
                    ? CupertinoIcons.paintbrush_fill
                    : CupertinoIcons.doc_text_fill,
                color: _selectedMode == AssistantMode.seminar
                    ? const Color(0xFF7D2AE8)
                    : const Color(0xFFF97316),
                size: 20,
              ),
              const SizedBox(width: 8),
              Text(
                _selectedMode == AssistantMode.seminar
                    ? _l(
                        lang,
                        en: 'Academic Seminar (8 Slides)',
                        ar: 'السيمينار الأكاديمي (٨ شرائح)',
                        ku: 'سیمیناری ئەکادیمی (٨ سلاید)',
                        badini: 'سیمینارا ئەکادیمی (٨ سلاید)',
                      )
                    : _l(
                        lang,
                        en: 'Academic Report (Word & PDF)',
                        ar: 'التقرير الأكاديمي (Word و PDF)',
                        ku: 'ڕاپۆرتی ئەکادیمی (Word و PDF)',
                        badini: 'ڕاپۆرتا ئەکادیمی (Word و PDF)',
                      ),
                style: TextStyle(
                  fontFamily: _currentFontFamily,
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          centerTitle: true,
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 860),
            child: SingleChildScrollView(
              controller: _scrollController,
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── 1. Top Two-Mode Switch (سیمینار ، ڕاپۆرت) ─────────────────
                  _buildTwoModeHeader(isDark),

                  const SizedBox(height: 16),

                  // ── 2. Language Selector List (سۆرانی، بادینی، ئینگلیزی، عەرەبی)
                  _buildLanguageListSelector(isDark),

                  const SizedBox(height: 16),

                  // ── VIP Promotion Banner (If not VIP) ────────────────────────
                  if (!(Provider.of<AuthService>(
                        context,
                        listen: false,
                      ).currentUser?.isVip ??
                      false))
                    _buildVipBanner(isDark),

                  // ── 3. Step 1: Topic Input & Related Topics Discovery Card ───
                  _buildTopicDiscoveryCard(isDark),

                  const SizedBox(height: 24),

                  // ── Live Academic Research & Synthesis Progress Card ──
                  if (_isLoading) ...[
                    _buildAcademicResearchProgressCard(isDark, themeColor),
                    const SizedBox(height: 24),
                  ],

                  // ── Step 2: Suggested Related Topics (چەند بابەتێکی پەیوەندیدار) ──
                  if (_suggestedTopics.isNotEmpty &&
                      _parsedSlides.isEmpty &&
                      _parsedReport == null) ...[
                    _buildSuggestedTopicsSection(isDark),
                    const SizedBox(height: 20),
                  ],

                  // ── Step 3: Full Seminar Output (8 Slides + PowerPoint PPTX) ────
                  if (_selectedMode == AssistantMode.seminar &&
                      _parsedSlides.isNotEmpty) ...[
                    _buildSlidesViewerCard(isDark),
                    const SizedBox(height: 24),
                  ],

                  // ── Step 3: Full Report Output (12-Page Live View + DOCX + PDF)
                  if (_selectedMode == AssistantMode.report &&
                      _parsedReport != null) ...[
                    _buildReportViewerCard(isDark),
                    const SizedBox(height: 24),
                  ],

                  // Raw Fallback if text exists without parsed models
                  if (_generatedResult != null &&
                      _suggestedTopics.isEmpty &&
                      _parsedSlides.isEmpty &&
                      _parsedReport == null) ...[
                    _buildRawResultCard(isDark),
                    const SizedBox(height: 24),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ─── 1. Two-Mode Switcher (سیمینار ، ڕاپۆرت) ─────────────────────────────
  Widget _buildTwoModeHeader(bool isDark) {
    final lang = Provider.of<LanguageProvider>(context);
    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: isDark ? ZankoColors.darkCard : Colors.grey[200],
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: isDark ? Colors.white10 : Colors.grey[300]!),
      ),
      child: Row(
        children: [
          // Mode 1: Seminar
          _buildModeButton(
            mode: AssistantMode.seminar,
            icon: CupertinoIcons.tv_fill,
            label: _l(
              lang,
              en: '📊 Seminar (PowerPoint 8 Slides)',
              ar: '📊 سيمينار (بوربوينت ٨ شرائح)',
              ku: '📊 سیمینار (٨ سلایدی پاوەرپۆینت)',
              badini: '📊 سیمینار (٨ سلایدێن پاوەرپۆینت)',
            ),
            activeColor: const Color(0xFF2563EB), // PowerPoint / Academic Blue
            isDark: isDark,
          ),
          const SizedBox(width: 6),
          // Mode 2: Report
          _buildModeButton(
            mode: AssistantMode.report,
            icon: CupertinoIcons.doc_text_fill,
            label: _l(
              lang,
              en: '📑 Report (Word & PDF)',
              ar: '📑 تقرير (Word و PDF)',
              ku: '📑 ڕاپۆرت (Word و PDF)',
              badini: '📑 ڕاپۆرت (Word و PDF)',
            ),
            activeColor: const Color(0xFFF97316), // Academic Orange
            isDark: isDark,
          ),
        ],
      ),
    );
  }

  Widget _buildModeButton({
    required AssistantMode mode,
    required IconData icon,
    required String label,
    required Color activeColor,
    required bool isDark,
  }) {
    final isSel = _selectedMode == mode;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          if (_selectedMode != mode) {
            setState(() {
              _selectedMode = mode;
              _generatedResult = null;
              _suggestedTopics = [];
              _parsedSlides = [];
              _parsedReport = null;
            });
          }
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
          decoration: BoxDecoration(
            color: isSel ? activeColor : Colors.transparent,
            borderRadius: BorderRadius.circular(16),
            boxShadow: isSel
                ? [
                    BoxShadow(
                      color: activeColor.withValues(alpha: 0.35),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ]
                : [],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: isSel
                    ? Colors.white
                    : (isDark ? Colors.grey[400] : ZankoColors.textSecondary),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: _currentFontFamily,
                    fontSize: 12.5,
                    fontWeight: FontWeight.bold,
                    color: isSel
                        ? Colors.white
                        : (isDark ? Colors.grey[300] : ZankoColors.textPrimary),
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ─── 2. Language Selector List (وەکو لیستێک) ───────────────────────────────
  Widget _buildLanguageListSelector(bool isDark) {
    final appLang = Provider.of<LanguageProvider>(context);
    String seminarLangLabel(SeminarLanguage lang) {
      switch (lang) {
        case SeminarLanguage.kurdishSorani:
          return _l(
            appLang,
            en: 'Kurdish (Sorani)',
            ar: 'كوردية (سوراني)',
            ku: 'کوردی (سۆرانی)',
          );
        case SeminarLanguage.kurdishBadini:
          return _l(
            appLang,
            en: 'Kurdish (Badini)',
            ar: 'كوردية (باديني)',
            ku: 'کوردی (بادینی)',
          );
        case SeminarLanguage.english:
          return _l(appLang, en: 'English', ar: 'الإنجليزية', ku: 'English');
        case SeminarLanguage.arabic:
          return _l(appLang, en: 'Arabic', ar: 'العربية', ku: 'العربية');
      }
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: isDark ? ZankoColors.darkCard : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: isDark ? Colors.white10 : Colors.grey[200]!),
        boxShadow: isDark ? [] : ZankoShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(CupertinoIcons.globe, color: ZankoColors.accent, size: 18),
              const SizedBox(width: 8),
              Text(
                _l(
                  appLang,
                  en: 'Select Language:',
                  ar: 'لغة المحتوى:',
                  ku: 'زمانی بابەت و داڕشتن:',
                  badini: 'زمانێ بابەت و داڕشتنێ:',
                ),
                style: TextStyle(
                  fontFamily: _currentFontFamily,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.grey[200] : ZankoColors.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // 4-item horizontal or grid list
          Row(
            children: SeminarLanguage.values.map((lang) {
              final isSel = _selectedLanguage == lang;
              return Expanded(
                child: GestureDetector(
                  onTap: () {
                    setState(() {
                      _selectedLanguage = lang;
                      _universityController.text =
                          KurdistanUniversitiesData.getLocalizedUniversityName(
                            _universityController.text,
                            lang.code,
                          );
                      _reportDeptController.text =
                          KurdistanUniversitiesData.getLocalizedDepartmentName(
                            _reportDeptController.text,
                            lang.code,
                          );
                    });
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    padding: const EdgeInsets.symmetric(
                      vertical: 8,
                      horizontal: 4,
                    ),
                    decoration: BoxDecoration(
                      color: isSel
                          ? ZankoColors.accent
                          : (isDark ? Colors.white10 : Colors.grey[100]),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isSel
                            ? ZankoColors.accent
                            : (isDark ? Colors.white12 : Colors.grey[300]!),
                        width: isSel ? 1.5 : 1,
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(lang.flag, style: const TextStyle(fontSize: 14)),
                        const SizedBox(height: 3),
                        Text(
                          seminarLangLabel(lang),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: appLang.isEnglish
                                ? null
                                : (lang == SeminarLanguage.english
                                      ? null
                                      : 'DroidKufi'),
                            fontSize: 10.5,
                            fontWeight: isSel
                                ? FontWeight.bold
                                : FontWeight.w600,
                            color: isSel
                                ? Colors.white
                                : (isDark
                                      ? Colors.grey[300]
                                      : ZankoColors.textSecondary),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  // ─── VIP Banner ────────────────────────────────────────────────────────────
  Widget _buildVipBanner(bool isDark) {
    final lang = Provider.of<LanguageProvider>(context);
    return GestureDetector(
      onTap: () => showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (_) => const VipUpgradeSheet(),
      ),
      child: Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFF0F172A),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: ZankoColors.primary.withValues(alpha: 0.45),
          ),
          boxShadow: [
            BoxShadow(
              color: ZankoColors.primary.withValues(alpha: 0.15),
              blurRadius: 14,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: ZankoColors.primary.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: Text(
                '👑',
                style: TextStyle(fontSize: 20, color: ZankoColors.primary),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _l(
                      lang,
                      en: 'Unlimited Word & PowerPoint Exports (VIP)',
                      ar: 'تحميل غير محدود لملفات Word و PowerPoint (VIP)',
                      ku: 'داگرتنی بێسنووری Word و PowerPoint (VIP)',
                    ),
                    style: TextStyle(
                      color: ZankoColors.primary,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _l(
                      lang,
                      en: 'For 5,000 IQD, download all your seminars and reports directly here!',
                      ar: 'بـ ٥,٠٠٠ د.ع حمّل جميع السيمينارات والتقارير مباشرة من هنا!',
                      ku: 'بە ٥,٠٠٠ د.ع هەموو سێمینار و ڕاپۆرتەکانت لەبری مەکتەبە لێرە دابگرە!',
                    ),
                    style: const TextStyle(color: Colors.white70, fontSize: 10.5),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: ZankoColors.primary,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Text(
                'VIP ⚡',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 11,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─── 3. Topic Discovery Card (Input & Suggest Topics) ──────────────────────
  Widget _buildTopicDiscoveryCard(bool isDark) {
    final lang = Provider.of<LanguageProvider>(context);
    final isSeminar = _selectedMode == AssistantMode.seminar;
    final themeColor = isSeminar
        ? const Color(0xFF7D2AE8)
        : const Color(0xFFF97316);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark ? ZankoColors.darkCard : Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: themeColor.withValues(alpha: 0.35),
          width: 1.5,
        ),
        boxShadow: isDark ? [] : ZankoShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: themeColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  isSeminar
                      ? CupertinoIcons.lightbulb_fill
                      : CupertinoIcons.doc_text_search,
                  color: themeColor,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isSeminar
                          ? _l(
                              lang,
                              en: 'Step 1: Enter Topic / Academic Field',
                              ar: 'الخطوة الأولى: موضوع أو تخصص السيمينار',
                              ku: 'هەنگاوی یەکەم: ناونیشانی بابەت یان بەشی زانستی',
                              badini: 'هەنگاڤا ئێکێ: ناڤێ بابەت یان پشکا زانستی',
                            )
                          : _l(
                              lang,
                              en: 'Step 1: Enter Report Topic / Field',
                              ar: 'الخطوة الأولى: موضوع أو تخصص التقرير',
                              ku: 'هەنگاوی یەکەم: ناونیشانی بابەت یان بواری ڕاپۆرت',
                              badini: 'هەنگاڤا ئێکێ: ناڤێ بابەتێ ڕاپۆرتێ',
                            ),
                      style: TextStyle(
                        fontFamily: _currentFontFamily,
                        fontSize: 14.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      _l(
                        lang,
                        en: 'AI will suggest related topics tailored to your input',
                        ar: 'سيقترح الذكاء الاصطناعي موضوعات مرتبطة ومتميزة',
                        ku: 'AI چەند بابەتێکی پەیوەندیدار بەو بوارەت پێ دەدات تا هەڵیبژێریت',
                        badini:
                            'ژیرییا دەستکرد چەندین بابەتێن گرێدای پێشنیار دکەت',
                      ),
                      style: const TextStyle(fontSize: 11, color: Colors.grey),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Main Topic Input
          TextField(
            controller: _topicSearchController,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _suggestRelatedTopics(),
            style: TextStyle(fontFamily: _currentFontFamily),
            decoration: InputDecoration(
              hintText: _l(
                lang,
                en: 'e.g. Artificial Intelligence, Medicine, Cyber Law, Accounting...',
                ar: 'مثال: الذكاء الاصطناعي، الطب البشري، القانون السيبراني، المحاسبة...',
                ku: 'نموونە: ژیریی دەستکرد، پزیشکی، یاسا، ژمێریاری، ئەندازیاری...',
                badini:
                    'نموونە: ژیرییا دەستکرد، پزیشکی، یاسا، ژمێریاری، ئەندازیاری...',
              ),
              hintStyle: TextStyle(
                fontFamily: _currentFontFamily,
                fontSize: 13,
              ),
              prefixIcon: Icon(CupertinoIcons.search, color: themeColor),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              filled: true,
              fillColor: isDark ? ZankoColors.darkBackground : Colors.grey[50],
            ),
          ),

          const SizedBox(height: 12),

          // Custom notes input (for both Seminar and Report)
          TextField(
            controller: isSeminar
                ? _seminarNotesController
                : _reportNotesController,
            minLines: 1,
            maxLines: 2,
            style: TextStyle(fontFamily: _currentFontFamily, fontSize: 13),
            decoration: InputDecoration(
              hintText: isSeminar
                  ? _l(
                      lang,
                      en: 'Optional: Student focus or instructor requirements...',
                      ar: 'اختياري: ملاحظات أو متطلبات خاصة من الأستاذ للسيمينار...',
                      ku: 'ئارەزوومەندانە: داواکاری یان تێبینی تایبەت بۆ سێمینارەکە...',
                      badini:
                          'ئارەزوومەندانە: داواکاری یان تێبینییا تایبەت بۆ سێمینارێ...',
                    )
                  : _l(
                      lang,
                      en: 'Optional: Specific sub-topics or instructor requirements for report...',
                      ar: 'اختياري: محاور أو متطلبات خاصة للتقرير الأكاديمي...',
                      ku: 'ئارەزوومەندانە: داواکاری یان تێبینی تایبەت بۆ ڕاپۆرتەکە...',
                      badini:
                          'ئارەزوومەندانە: داواکاری یان تێبینییا تایبەت بۆ ڕاپۆرتێ...',
                    ),
              hintStyle: TextStyle(
                fontFamily: _currentFontFamily,
                fontSize: 12,
              ),
              prefixIcon: Icon(
                CupertinoIcons.text_quote,
                color: themeColor,
                size: 18,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              filled: true,
              fillColor: isDark ? ZankoColors.darkBackground : Colors.grey[50],
            ),
          ),
          const SizedBox(height: 10),

          // Author & Cover Details (Student, Supervisor, University) for both Seminar and Report
          InkWell(
            onTap: () => setState(
              () => _showReportAdvancedOptions = !_showReportAdvancedOptions,
            ),
            borderRadius: BorderRadius.circular(12),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.04)
                    : (isSeminar
                          ? const Color(0xFFEFF6FF)
                          : const Color(0xFFFFF7ED)),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: themeColor.withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  Icon(
                    CupertinoIcons.person_crop_circle_badge_checkmark,
                    color: themeColor,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      isSeminar
                          ? _l(
                              lang,
                              en: 'Slide 1 Cover & Author Details (Student, Supervisor, University)',
                              ar: 'بيانات غلاف الشريحة الأولى (الطالب، المشرف، الجامعة)',
                              ku: 'زانیارییەکانی بەرگی سلایدی ١ (ناوی قوتابی، مامۆستا، زانکۆ)',
                              badini:
                                  'زانیاریێن بەرگێ سلایدا ١ (ناڤێ قوتابی، سەرپەرشتیار، زانکۆ)',
                            )
                          : _l(
                              lang,
                              en: 'Report Cover & Author Details (Student, Supervisor, University)',
                              ar: 'بيانات غلاف التقرير (الطالب، المشرف، الجامعة والشعار)',
                              ku: 'ڕێکخستنی زانیارییەکانی بەرگ (ناوی قوتابی، مامۆستا، زانکۆ و لۆگۆ)',
                              badini:
                                  'زانیاریێن بەرگی (ناڤێ قوتابی، سەرپەرشتیار، زانکۆ و لۆگۆ)',
                            ),
                      style: TextStyle(
                        fontFamily: _currentFontFamily,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: isDark
                            ? Colors.grey[300]
                            : (isSeminar
                                  ? const Color(0xFF1E40AF)
                                  : const Color(0xFF9A3412)),
                      ),
                    ),
                  ),
                  Icon(
                    _showReportAdvancedOptions
                        ? CupertinoIcons.chevron_up
                        : CupertinoIcons.chevron_down,
                    color: themeColor,
                    size: 16,
                  ),
                ],
              ),
            ),
          ),
          if (_showReportAdvancedOptions) ...[
            const SizedBox(height: 12),
            _buildReportDetailsSection(isDark, themeColor),
          ],

          const SizedBox(height: 16),

          // Primary Button: Suggest Related Topics
          SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton.icon(
              onPressed: _isLoading ? null : _suggestRelatedTopics,
              icon: _isLoading
                  ? const CupertinoActivityIndicator(color: Colors.white)
                  : const Icon(
                      CupertinoIcons.sparkles,
                      color: Colors.white,
                      size: 18,
                    ),
              label: Text(
                _isLoading
                    ? _l(
                        lang,
                        en: 'Analyzing and discovering topics...',
                        ar: 'جاري تحليل واقتراح الموضوعات...',
                        ku: 'دۆزینەوەی بابەتە پەیوەندیدارەکان...',
                        badini: 'لێگەڕیانا بابەتێن گرێدای...',
                      )
                    : _l(
                        lang,
                        en: 'Suggest Related Topics 💡',
                        ar: 'اقتراح الموضوعات المرتبطة 💡',
                        ku: 'پێشنیارکردنی بابەتە پەیوەندیدارەکان 💡',
                        badini: 'پێشنیارکرنا بابەتێن پەیوەندیدار 💡',
                      ),
                style: TextStyle(
                  fontFamily: _currentFontFamily,
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                  color: Colors.white,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: themeColor,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                elevation: 0,
              ),
            ),
          ),

          // Secondary Quick Option: Direct Generate using exact typed text
          const SizedBox(height: 8),
          Center(
            child: TextButton.icon(
              onPressed: _isLoading
                  ? null
                  : () {
                      final q = _topicSearchController.text.trim();
                      if (q.isEmpty) {
                        _showSnackBar(
                          _l(
                            _lang,
                            en: 'Please enter a topic title first',
                            ar: 'يرجى إدخال عنوان الموضوع أولاً',
                            ku: 'تکایە سەرەتا ناونیشانی بابەت بنووسە',
                          ),
                        );
                        return;
                      }
                      _handleTopicSelection(q);
                    },
              icon: Icon(
                CupertinoIcons.play_circle_fill,
                size: 15,
                color: themeColor,
              ),
              label: Text(
                _l(
                  lang,
                  en: 'Or generate directly with this exact title ⚡',
                  ar: 'أو أنشئ مباشرة بهذا العنوان ⚡',
                  ku: 'یان ڕاستەوخۆ بەم ناونیشانە دروستی بکە ⚡',
                  badini: 'یان ڕاستەوخۆ ب ڤێ ناڤونیشانێ چێکە ⚡',
                ),
                style: TextStyle(
                  fontFamily: _currentFontFamily,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: themeColor,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ─── Report Details Sub-form ───────────────────────────────────────────────
  Widget _buildReportDetailsSection(bool isDark, Color themeColor) {
    final lang = Provider.of<LanguageProvider>(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Student Name
        Text(
          _l(
            lang,
            en: 'Student Name(s) / Team:',
            ar: 'اسم الطالب / فريق العمل:',
            ku: 'ناوی قوتابی یان گرووپ:',
            badini: 'ناڤێ قوتابی یان تیمێ:',
          ),
          style: TextStyle(
            fontFamily: _currentFontFamily,
            fontSize: 12,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 4),
        TextField(
          controller: _studentNameController,
          style: TextStyle(fontFamily: _currentFontFamily, fontSize: 12.5),
          decoration: InputDecoration(
            hintText: _l(
              lang,
              en: 'e.g. John Doe, Sarah Smith...',
              ar: 'مثال: أحمد علي، سارة محمد...',
              ku: 'نموونە: ئاراس علی، سارا محمد...',
            ),
            hintStyle: TextStyle(fontFamily: _currentFontFamily, fontSize: 12),
            prefixIcon: Icon(
              CupertinoIcons.person_2_fill,
              color: themeColor,
              size: 18,
            ),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            filled: true,
            fillColor: isDark ? ZankoColors.darkBackground : Colors.grey[50],
          ),
        ),
        const SizedBox(height: 10),

        // Supervisor
        Text(
          _l(
            lang,
            en: 'Academic Supervisor:',
            ar: 'الأستاذ المشرف:',
            ku: 'ناوی مامۆستای سەرپەرشتیار:',
            badini: 'ناڤێ مامۆستایێ سەرپەرشتیار:',
          ),
          style: TextStyle(
            fontFamily: _currentFontFamily,
            fontSize: 12,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 4),
        TextField(
          controller: _supervisorNameController,
          style: TextStyle(fontFamily: _currentFontFamily, fontSize: 12.5),
          decoration: InputDecoration(
            hintText: _l(
              lang,
              en: 'e.g. Dr. Alan Smith',
              ar: 'مثال: أ.د. عمر السامرائي / د. خالد العلي...',
              ku: 'نموونە: د. نەبەز عومەر / پ.ی.د. ئاراس...',
            ),
            hintStyle: TextStyle(fontFamily: _currentFontFamily, fontSize: 12),
            prefixIcon: Icon(
              CupertinoIcons.person_badge_plus_fill,
              color: themeColor,
              size: 18,
            ),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            filled: true,
            fillColor: isDark ? ZankoColors.darkBackground : Colors.grey[50],
          ),
        ),
        const SizedBox(height: 10),

        // University & Dept
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        _l(
                          lang,
                          en: 'University:',
                          ar: 'اسم الجامعة:',
                          ku: 'ناوی زانکۆ:',
                        ),
                        style: TextStyle(
                          fontFamily: _currentFontFamily,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      InkWell(
                        onTap: _openUniversityPicker,
                        borderRadius: BorderRadius.circular(6),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 2,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                CupertinoIcons.list_bullet,
                                size: 12,
                                color: themeColor,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                _l(
                                  lang,
                                  en: 'Pick',
                                  ar: 'اختر',
                                  ku: 'دیاریکردن',
                                ),
                                style: TextStyle(
                                  fontFamily: _currentFontFamily,
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: themeColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  TextField(
                    controller: _universityController,
                    onTap: _openUniversityPicker,
                    style: TextStyle(
                      fontFamily: _currentFontFamily,
                      fontSize: 12,
                    ),
                    decoration: InputDecoration(
                      hintText: _l(
                        lang,
                        en: 'Erbil Polytechnic...',
                        ar: 'جامعة أربيل التقنية...',
                        ku: 'زانکۆی سەڵاحەدین...',
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      filled: true,
                      fillColor: isDark
                          ? ZankoColors.darkBackground
                          : Colors.grey[50],
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 10,
                      ),
                      suffixIcon: IconButton(
                        icon: Icon(
                          CupertinoIcons.chevron_down_circle_fill,
                          color: themeColor,
                          size: 18,
                        ),
                        onPressed: _openUniversityPicker,
                        tooltip: _l(
                          lang,
                          en: 'Select University',
                          ar: 'اختر الجامعة',
                          ku: 'دیاریکردنی زانکۆ',
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        _l(
                          lang,
                          en: 'Department:',
                          ar: 'الكلية والقسم:',
                          ku: 'کۆلێژ و بەش:',
                        ),
                        style: TextStyle(
                          fontFamily: _currentFontFamily,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      InkWell(
                        onTap: _openDepartmentPicker,
                        borderRadius: BorderRadius.circular(6),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 2,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                CupertinoIcons.list_bullet,
                                size: 12,
                                color: themeColor,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                _l(
                                  lang,
                                  en: 'Pick',
                                  ar: 'اختر',
                                  ku: 'دیاریکردن',
                                ),
                                style: TextStyle(
                                  fontFamily: _currentFontFamily,
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: themeColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  TextField(
                    controller: _reportDeptController,
                    onTap: _openDepartmentPicker,
                    style: TextStyle(
                      fontFamily: _currentFontFamily,
                      fontSize: 12,
                    ),
                    decoration: InputDecoration(
                      hintText: _l(
                        lang,
                        en: 'College & Department...',
                        ar: 'الكلية والقسم...',
                        ku: 'کۆلێژی زانست...',
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      filled: true,
                      fillColor: isDark
                          ? ZankoColors.darkBackground
                          : Colors.grey[50],
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 10,
                      ),
                      suffixIcon: IconButton(
                        icon: Icon(
                          CupertinoIcons.chevron_down_circle_fill,
                          color: themeColor,
                          size: 18,
                        ),
                        onPressed: _openDepartmentPicker,
                        tooltip: _l(
                          lang,
                          en: 'Select Department',
                          ar: 'اختر القسم',
                          ku: 'دیاریکردنی بەش',
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),

        // Academic Year
        Text(
          _l(
            lang,
            en: 'Academic Year / Session:',
            ar: 'العام الدراسي الأكاديمي:',
            ku: 'ساڵی خوێندنی ئەکادیمی:',
            badini: 'ساڵا خوێندنێ یا ئەکادیمی:',
          ),
          style: TextStyle(
            fontFamily: _currentFontFamily,
            fontSize: 12,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 4),
        TextField(
          controller: _academicYearController,
          style: TextStyle(fontFamily: _currentFontFamily, fontSize: 12.5),
          decoration: InputDecoration(
            hintText: '2025 - 2026',
            hintStyle: TextStyle(fontFamily: _currentFontFamily, fontSize: 12),
            prefixIcon: Icon(
              CupertinoIcons.calendar,
              color: themeColor,
              size: 18,
            ),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            filled: true,
            fillColor: isDark ? ZankoColors.darkBackground : Colors.grey[50],
          ),
        ),
        const SizedBox(height: 10),

        // University Logo Picker
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: isDark
                ? Colors.white.withValues(alpha: 0.03)
                : const Color(0xFFF0F9FF),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: themeColor.withValues(alpha: 0.25)),
          ),
          child: Row(
            children: [
              if (_universityLogoBytes != null) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.memory(
                    _universityLogoBytes!,
                    width: 36,
                    height: 36,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _universityLogoName == 'Official Academic Logo'
                        ? _l(
                            lang,
                            en: 'Official Academic Logo',
                            ar: 'الشعار الأكاديمي الرسمي',
                            ku: 'لۆگۆی فەرمی زانکۆ',
                          )
                        : (_universityLogoName ??
                              _l(lang, en: 'Logo', ar: 'الشعار', ku: 'لۆگۆ')),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: _currentFontFamily,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: _removeUniversityLogo,
                  icon: const Icon(
                    CupertinoIcons.trash_fill,
                    color: Colors.red,
                    size: 16,
                  ),
                ),
              ] else ...[
                Icon(
                  CupertinoIcons.photo_fill_on_rectangle_fill,
                  color: themeColor,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _l(
                      lang,
                      en: 'University Logo (Optional)',
                      ar: 'شعار الجامعة لغلاف التقرير (اختياري)',
                      ku: 'لۆگۆی زانکۆ بۆ سەر بەرگی ڕاپۆرت',
                    ),
                    style: TextStyle(
                      fontFamily: _currentFontFamily,
                      fontSize: 12,
                    ),
                  ),
                ),
                OutlinedButton(
                  onPressed: _pickUniversityLogo,
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    minimumSize: Size.zero,
                    side: BorderSide(color: themeColor),
                  ),
                  child: Text(
                    _l(
                      lang,
                      en: 'Upload',
                      ar: 'رفع الشعار',
                      ku: 'دیاریکردن',
                    ),
                    style: TextStyle(fontSize: 11, color: themeColor),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Report Writing Style & Volume
        Text(
          _l(
            lang,
            en: 'Writing Style & Depth:',
            ar: 'أسلوب الصياغة ومستوى التفصيل:',
            ku: 'شێوازی نووسین و ئاستی درێژی:',
          ),
          style: TextStyle(
            fontFamily: _currentFontFamily,
            fontSize: 12,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: () => setState(
                  () => _selectedReportStyle =
                      ReportWritingStyle.academicComprehensive,
                ),
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    vertical: 8,
                    horizontal: 4,
                  ),
                  decoration: BoxDecoration(
                    color:
                        _selectedReportStyle ==
                            ReportWritingStyle.academicComprehensive
                        ? themeColor.withValues(alpha: 0.15)
                        : (isDark ? Colors.white10 : Colors.grey[100]),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color:
                          _selectedReportStyle ==
                              ReportWritingStyle.academicComprehensive
                          ? themeColor
                          : (isDark ? Colors.white12 : Colors.grey[300]!),
                    ),
                  ),
                  child: Text(
                    _l(
                      lang,
                      en: '📚 Prose',
                      ar: '📚 نثري متعمق',
                      ku: '📚 پەڕەگرافی ئەکادیمی',
                    ),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: _currentFontFamily,
                      fontSize: 11,
                      fontWeight:
                          _selectedReportStyle ==
                              ReportWritingStyle.academicComprehensive
                          ? FontWeight.bold
                          : FontWeight.normal,
                      color:
                          _selectedReportStyle ==
                              ReportWritingStyle.academicComprehensive
                          ? themeColor
                          : null,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: InkWell(
                onTap: () => setState(
                  () => _selectedReportStyle =
                      ReportWritingStyle.balancedStandard,
                ),
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    vertical: 8,
                    horizontal: 4,
                  ),
                  decoration: BoxDecoration(
                    color:
                        _selectedReportStyle ==
                            ReportWritingStyle.balancedStandard
                        ? themeColor.withValues(alpha: 0.15)
                        : (isDark ? Colors.white10 : Colors.grey[100]),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color:
                          _selectedReportStyle ==
                              ReportWritingStyle.balancedStandard
                          ? themeColor
                          : (isDark ? Colors.white12 : Colors.grey[300]!),
                    ),
                  ),
                  child: Text(
                    _l(
                      lang,
                      en: '⚖️ Balanced',
                      ar: '⚖️ متوازن',
                      ku: '⚖️ هاوسەنگ',
                    ),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: _currentFontFamily,
                      fontSize: 11,
                      fontWeight:
                          _selectedReportStyle ==
                              ReportWritingStyle.balancedStandard
                          ? FontWeight.bold
                          : FontWeight.normal,
                      color:
                          _selectedReportStyle ==
                              ReportWritingStyle.balancedStandard
                          ? themeColor
                          : null,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: InkWell(
                onTap: () => setState(
                  () => _selectedReportStyle =
                      ReportWritingStyle.bulletStructured,
                ),
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    vertical: 8,
                    horizontal: 4,
                  ),
                  decoration: BoxDecoration(
                    color:
                        _selectedReportStyle ==
                            ReportWritingStyle.bulletStructured
                        ? themeColor.withValues(alpha: 0.15)
                        : (isDark ? Colors.white10 : Colors.grey[100]),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color:
                          _selectedReportStyle ==
                              ReportWritingStyle.bulletStructured
                          ? themeColor
                          : (isDark ? Colors.white12 : Colors.grey[300]!),
                    ),
                  ),
                  child: Text(
                    _l(
                      lang,
                      en: '📑 Structured',
                      ar: '📑 محاور ونقاط',
                      ku: '📑 خاڵبەندی',
                    ),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: _currentFontFamily,
                      fontSize: 11,
                      fontWeight:
                          _selectedReportStyle ==
                              ReportWritingStyle.bulletStructured
                          ? FontWeight.bold
                          : FontWeight.normal,
                      color:
                          _selectedReportStyle ==
                              ReportWritingStyle.bulletStructured
                          ? themeColor
                          : null,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            _buildLengthChoiceCard(
              '🔥 4000+',
              ReportLengthLevel.words4000,
              themeColor,
              isDark,
            ),
            const SizedBox(width: 6),
            _buildLengthChoiceCard(
              '⭐ 3000+',
              ReportLengthLevel.words3000,
              themeColor,
              isDark,
            ),
            const SizedBox(width: 6),
            _buildLengthChoiceCard(
              '🌟 2000+',
              ReportLengthLevel.words2000,
              themeColor,
              isDark,
            ),
            const SizedBox(width: 6),
            _buildLengthChoiceCard(
              _l(lang, en: '📖 Standard', ar: '📖 قياسي', ku: '📖 ستاندارد'),
              ReportLengthLevel.standard,
              themeColor,
              isDark,
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildLengthChoiceCard(
    String label,
    ReportLengthLevel level,
    Color themeColor,
    bool isDark,
  ) {
    final isSel = _selectedReportLength == level;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _selectedReportLength = level),
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 6),
          decoration: BoxDecoration(
            color: isSel
                ? themeColor.withValues(alpha: 0.15)
                : (isDark ? Colors.white10 : Colors.grey[100]),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: isSel
                  ? themeColor
                  : (isDark ? Colors.white12 : Colors.grey[300]!),
            ),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: _currentFontFamily,
              fontSize: 10.5,
              fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
              color: isSel ? themeColor : null,
            ),
          ),
        ),
      ),
    );
  }

  // ─── 4. Suggested Related Topics Section ───────────────────────────────────
  Widget _buildSuggestedTopicsSection(bool isDark) {
    final lang = Provider.of<LanguageProvider>(context);
    final isSeminar = _selectedMode == AssistantMode.seminar;
    final themeColor = isSeminar
        ? const Color(0xFF7D2AE8)
        : const Color(0xFFF97316);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Icon(
                  CupertinoIcons.square_grid_2x2_fill,
                  color: themeColor,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Text(
                  _l(
                    lang,
                    en: 'Suggested Related Topics (Choose one to create):',
                    ar: 'الموضوعات المقترحة (اختر موضوعاً للبدء):',
                    ku: 'بابەتە پێشنیارکراوەکان (یەکێکیان هەڵبژێرە بۆ دروستکردن):',
                    badini: 'بابەتێن پێشنیارکری (ئێکێ هەلبژێرە بۆ چێکرنێ):',
                  ),
                  style: TextStyle(
                    fontFamily: _currentFontFamily,
                    fontSize: 14.5,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : ZankoColors.textPrimary,
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 10),
        // Optional custom focus / instructor instructions field
        Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isDark ? ZankoColors.darkCard : const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: themeColor.withValues(alpha: 0.25)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(CupertinoIcons.text_quote, color: themeColor, size: 16),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      isSeminar
                          ? _l(
                              lang,
                              en: 'Seminar Custom Focus / Instructor Notes (Optional):',
                              ar: 'محاور أو ملاحظات خاصة للسيمينار (اختياري):',
                              ku: 'داواکاری یان تێبینی تایبەت بۆ سیمینارەکە (ئارەزوومەندانە):',
                              badini:
                                  'داواکاری یان تێبینییا تایبەت بۆ سیمینارێ (ئارەزوومەندانە):',
                            )
                          : _l(
                              lang,
                              en: 'Report Custom Focus / Instructor Notes (Optional):',
                              ar: 'محاور أو ملاحظات خاصة للتقرير (اختياري):',
                              ku: 'داواکاری یان تێبینی تایبەت بۆ ڕاپۆرتەکە (ئارەزوومەندانە):',
                              badini:
                                  'داواکاری یان تێبینییا تایبەت بۆ ڕاپۆرتێ (ئارەزوومەندانە):',
                            ),
                      style: TextStyle(
                        fontFamily: _currentFontFamily,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: isDark
                            ? Colors.grey[300]
                            : const Color(0xFF1E293B),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              TextField(
                controller: isSeminar
                    ? _seminarNotesController
                    : _reportNotesController,
                minLines: 1,
                maxLines: 2,
                style: TextStyle(
                  fontFamily: _currentFontFamily,
                  fontSize: 12.5,
                ),
                decoration: InputDecoration(
                  hintText: isSeminar
                      ? _l(
                          lang,
                          en: 'e.g. Include specific metrics, focus on modern applications...',
                          ar: 'مثال: إضافة إحصائيات محددة، التركيز على التطبيقات الحديثة...',
                          ku: 'نموونە: ئاماری زیاتر دابنێ، زیاتر تیشک بخەرە سەر تەکنەلۆجیا و کارپێکردن...',
                          badini:
                              'نموونە: ئامارێن زێدەتر دابنێ، زێدەتر بەحسێ ئەپڵیکەیشنان بکە...',
                        )
                      : _l(
                          lang,
                          en: 'e.g. Focus on practical case studies, expand technical sections...',
                          ar: 'مثال: التركيز على دراسات الحالة العملية وتوسيع المحاور التقنية...',
                          ku: 'نموونە: زیاتر تیشک بخەرە سەر لایەنی کرداری، سەرچاوەی نوێ، و شیکاری...',
                          badini:
                              'نموونە: زێدەتر بەحسێ لایەنێ کرداری و ئاماران بکە...',
                        ),
                  hintStyle: TextStyle(
                    fontFamily: _currentFontFamily,
                    fontSize: 12,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  filled: true,
                  fillColor: isDark ? ZankoColors.darkBackground : Colors.white,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                ),
              ),
            ],
          ),
        ),
        ..._suggestedTopics.map(
          (topic) => _buildTopicProposalCard(topic, isDark, themeColor),
        ),
      ],
    );
  }

  Widget _buildTopicProposalCard(
    SeminarTopicProposal topic,
    bool isDark,
    Color themeColor,
  ) {
    final lang = Provider.of<LanguageProvider>(context);
    final isSeminar = _selectedMode == AssistantMode.seminar;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: isDark ? ZankoColors.darkCard : Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: themeColor.withValues(alpha: 0.3),
          width: 1.3,
        ),
        boxShadow: isDark ? [] : ZankoShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: themeColor,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  _l(
                    lang,
                    en: 'Topic ${topic.index}',
                    ar: 'الموضوع ${topic.index}',
                    ku: 'بابەتی ${topic.index}',
                    badini: 'بابەتێ ${topic.index}',
                  ),
                  style: TextStyle(
                    fontFamily: _currentFontFamily,
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  (_isEnglish && topic.titleEnglish.isNotEmpty)
                      ? topic.titleEnglish
                      : topic.titleKurdish,
                  style: TextStyle(
                    fontFamily: _currentFontFamily,
                    fontSize: 15.5,
                    fontWeight: FontWeight.bold,
                    height: 1.35,
                    color: isDark ? Colors.white : ZankoColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          if (_isEnglish && topic.titleKurdish.isNotEmpty) ...[
            const SizedBox(height: 5),
            Padding(
              padding: const EdgeInsets.only(left: 4, right: 4),
              child: Text(
                topic.titleKurdish,
                style: TextStyle(
                  fontFamily: _currentFontFamily,
                  fontSize: 12,
                  fontStyle: FontStyle.italic,
                  color: isDark ? Colors.grey[400] : ZankoColors.textSecondary,
                ),
              ),
            ),
          ] else if (topic.titleEnglish.isNotEmpty && !_isEnglish) ...[
            const SizedBox(height: 5),
            Padding(
              padding: const EdgeInsets.only(left: 4, right: 4),
              child: Text(
                topic.titleEnglish,
                style: TextStyle(
                  fontSize: 12,
                  fontStyle: FontStyle.italic,
                  color: isDark ? Colors.grey[400] : ZankoColors.textSecondary,
                ),
              ),
            ),
          ],
          const Divider(height: 18),
          Text(
            '💡 ${topic.summary}',
            style: TextStyle(
              fontFamily: _currentFontFamily,
              fontSize: 13,
              height: 1.5,
              color: isDark ? Colors.grey[300] : ZankoColors.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: themeColor.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: themeColor.withValues(alpha: 0.2)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('❓ ', style: TextStyle(fontSize: 13)),
                Expanded(
                  child: Text(
                    topic.researchQuestion,
                    style: TextStyle(
                      fontFamily: _currentFontFamily,
                      fontSize: 12.5,
                      height: 1.4,
                      color: isDark ? const Color(0xFFA5B4FC) : themeColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Direct Generate Button for the chosen topic
          SizedBox(
            width: double.infinity,
            height: 46,
            child: ElevatedButton.icon(
              onPressed: () => _handleTopicSelection(
                (_isEnglish && topic.titleEnglish.isNotEmpty)
                    ? topic.titleEnglish
                    : topic.titleKurdish,
              ),
              icon: Icon(
                isSeminar
                    ? CupertinoIcons.play_fill
                    : CupertinoIcons.doc_text_fill,
                color: Colors.white,
                size: 16,
              ),
              label: Text(
                isSeminar
                    ? _l(
                        lang,
                        en: 'Generate 8 Slides Seminar 🚀',
                        ar: 'إنشاء سيمينار من ٨ شرائح 🚀',
                        ku: 'دروستکردنی سیمیناری ٨ سلاید 🚀',
                        badini: 'چێکرنا سیمینارێ (٨ سلاید) 🚀',
                      )
                    : _l(
                        lang,
                        en: 'Generate Academic Report 📑',
                        ar: 'إنشاء التقرير الأكاديمي 📑',
                        ku: 'دروستکردنی ڕاپۆرتی ئەکادیمی 📑',
                        badini: 'چێکرنا ڕاپۆرتا ئەکادیمی 📑',
                      ),
                style: TextStyle(
                  fontFamily: _currentFontFamily,
                  fontWeight: FontWeight.bold,
                  fontSize: 13.5,
                  color: Colors.white,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: themeColor,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                elevation: 0,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ─── 5. PowerPoint PPTX 8 Slides Viewer Component ─────────────────────────────
  Widget _buildSlidesViewerCard(bool isDark) {
    final lang = Provider.of<LanguageProvider>(context);
    final currentSlide =
        _parsedSlides.isNotEmpty && _selectedSlideIndex < _parsedSlides.length
        ? _parsedSlides[_selectedSlideIndex]
        : null;

    final titleForImage =
        _activeGeneratedTitle ?? _topicSearchController.text.trim();
    final imgUrl =
        currentSlide?.imageUrl ??
        PptxGeneratorService.getSlideSpecificImageUrl(
          titleForImage,
          _selectedSlideIndex + 1,
          department: _reportDeptController.text.trim(),
        );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark ? ZankoColors.darkCard : Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: const Color(0xFF2563EB).withValues(alpha: 0.35),
          width: 1.5,
        ),
        boxShadow: isDark ? [] : ZankoShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: const Color(0xFF2563EB).withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        CupertinoIcons.tv_fill,
                        color: Color(0xFF2563EB),
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _l(
                          lang,
                          en: 'PowerPoint Presentation (${_parsedSlides.length} Slides)',
                          ar: 'عرض بوربوينت (${_parsedSlides.length} شرائح)',
                          ku: 'پرێزێنتەیشنی پاوەرپۆینت (${_parsedSlides.length} سلاید)',
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: _currentFontFamily,
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    onPressed: _isExportingPptx ? null : _exportPptx,
                    icon: _isExportingPptx
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CupertinoActivityIndicator(),
                          )
                        : const Icon(
                            CupertinoIcons.arrow_down_doc_fill,
                            color: Color(0xFF2563EB),
                            size: 20,
                          ),
                    tooltip: 'PowerPoint (.pptx)',
                  ),
                  IconButton(
                    onPressed: _copyToClipboard,
                    icon: Icon(
                      CupertinoIcons.doc_on_doc,
                      color: ZankoColors.accent,
                      size: 20,
                    ),
                    tooltip: _l(lang, en: 'Copy', ar: 'نسخ', ku: 'کۆپیکردن'),
                  ),
                ],
              ),
            ],
          ),

          const Divider(),
          const SizedBox(height: 10),

          // Horizontal Slide Selector
          SizedBox(
            height: 42,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: _parsedSlides.length,
              itemBuilder: (ctx, i) {
                final isSel = i == _selectedSlideIndex;
                return GestureDetector(
                  onTap: () => setState(() => _selectedSlideIndex = i),
                  child: Container(
                    margin: const EdgeInsets.only(left: 8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: isSel
                          ? const Color(0xFF2563EB)
                          : (isDark ? Colors.white10 : Colors.grey[200]),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Center(
                      child: Text(
                        i == 0
                            ? _l(
                                lang,
                                en: '🎓 Cover',
                                ar: '🎓 الغلاف',
                                ku: '🎓 بەرگ',
                              )
                            : (i == _parsedSlides.length - 1
                                  ? _l(
                                      lang,
                                      en: '✨ Closing',
                                      ar: '✨ الخاتمة',
                                      ku: '✨ کۆتایی',
                                    )
                                  : _l(
                                      lang,
                                      en: 'Slide ${i + 1}',
                                      ar: 'شريحة ${i + 1}',
                                      ku: 'سلایدی ${i + 1}',
                                    )),
                        style: TextStyle(
                          fontFamily: _currentFontFamily,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: isSel
                              ? Colors.white
                              : (isDark
                                    ? Colors.grey[300]
                                    : ZankoColors.textPrimary),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),

          const SizedBox(height: 16),

          // Active Slide Content with Morph Transition & Navigation Controls
          if (currentSlide != null) ...[
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 400),
              switchInCurve: Curves.easeInOutCubicEmphasized,
              switchOutCurve: Curves.easeOutCubic,
              transitionBuilder: (child, animation) {
                final fade = CurvedAnimation(
                  parent: animation,
                  curve: Curves.easeInOut,
                );
                final scale = Tween<double>(
                  begin: 0.95,
                  end: 1.0,
                ).animate(animation);
                final slide = Tween<Offset>(
                  begin: const Offset(0.04, 0.0),
                  end: Offset.zero,
                ).animate(animation);

                return FadeTransition(
                  opacity: fade,
                  child: ScaleTransition(
                    scale: scale,
                    child: SlideTransition(position: slide, child: child),
                  ),
                );
              },
              child: KeyedSubtree(
                key: ValueKey<int>(_selectedSlideIndex),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        color: isDark
                            ? ZankoColors.darkBackground
                            : const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: isDark
                              ? Colors.white12
                              : const Color(0xFFE2E8F0),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ClipRRect(
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(20),
                            ),
                            child: Stack(
                              children: [
                                Image.network(
                                  imgUrl,
                                  height: 160,
                                  width: double.infinity,
                                  fit: BoxFit.cover,
                                  errorBuilder: (context, error, stackTrace) =>
                                      Container(
                                        height: 160,
                                        decoration: const BoxDecoration(
                                          color: Color(0xFF0F172A),
                                        ),
                                        child: const Center(
                                          child: Icon(
                                            CupertinoIcons.photo_fill,
                                            color: Colors.white24,
                                            size: 40,
                                          ),
                                        ),
                                      ),
                                ),
                                Container(
                                  height: 160,
                                  color: Colors.black.withValues(alpha: 0.55),
                                ),
                                Positioned(
                                  top: 12,
                                  right: 12,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF2563EB),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      _l(
                                        lang,
                                        en: 'Slide ${_selectedSlideIndex + 1} of ${_parsedSlides.length} • HD',
                                        ar: 'شريحة ${_selectedSlideIndex + 1} من ${_parsedSlides.length} • HD',
                                        ku: 'سلایدی ${_selectedSlideIndex + 1} لە ${_parsedSlides.length} • HD',
                                      ),
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ),
                                ),
                                Positioned(
                                  bottom: 12,
                                  right: 14,
                                  left: 14,
                                  child: Text(
                                    _selectedSlideIndex == 0
                                        ? ((_activeGeneratedTitle != null &&
                                                  _activeGeneratedTitle!
                                                      .trim()
                                                      .isNotEmpty)
                                              ? _activeGeneratedTitle!.trim()
                                              : currentSlide.title)
                                        : currentSlide.title,
                                    style: TextStyle(
                                      fontFamily: _currentFontFamily,
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.white,
                                      shadows: const [
                                        Shadow(
                                          color: Colors.black,
                                          blurRadius: 4,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),

                          Padding(
                            padding: const EdgeInsets.all(16),
                            child: Directionality(
                              textDirection: _isEnglish
                                  ? TextDirection.ltr
                                  : TextDirection.rtl,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  // ─── SLIDE 1 (COVER PAGE): PURE LAYOUT (LOGO, TITLE, STUDENT, SUPERVISOR) ───
                                  if (_selectedSlideIndex == 0) ...[
                                    // University Logo / Emblem Header
                                    Center(
                                      child: Column(
                                        children: [
                                          if (_universityLogoBytes != null) ...[
                                            ClipRRect(
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                              child: Image.memory(
                                                _universityLogoBytes!,
                                                height: 52,
                                                width: 52,
                                                fit: BoxFit.contain,
                                              ),
                                            ),
                                            const SizedBox(height: 6),
                                          ],
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 14,
                                              vertical: 6,
                                            ),
                                            decoration: BoxDecoration(
                                              color: const Color(
                                                0xFF2563EB,
                                              ).withValues(alpha: 0.1),
                                              borderRadius:
                                                  BorderRadius.circular(20),
                                              border: Border.all(
                                                color: const Color(
                                                  0xFF2563EB,
                                                ).withValues(alpha: 0.3),
                                              ),
                                            ),
                                            child: Text(
                                              '🏛️ ${KurdistanUniversitiesData.getLocalizedUniversityName(_universityController.text.trim(), _selectedLanguage.code)}',
                                              style: TextStyle(
                                                fontFamily: _currentFontFamily,
                                                fontSize: 12,
                                                fontWeight: FontWeight.bold,
                                                color: isDark
                                                    ? const Color(0xFF38BDF8)
                                                    : const Color(0xFF1D4ED8),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),

                                    const SizedBox(height: 16),

                                    // Main Topic Title
                                    Container(
                                      width: double.infinity,
                                      padding: const EdgeInsets.all(16),
                                      decoration: BoxDecoration(
                                        color: isDark
                                            ? Colors.white.withValues(
                                                alpha: 0.04,
                                              )
                                            : Colors.white,
                                        borderRadius: BorderRadius.circular(16),
                                        border: Border.all(
                                          color: const Color(
                                            0xFF2563EB,
                                          ).withValues(alpha: 0.35),
                                        ),
                                      ),
                                      child: Column(
                                        children: [
                                          Text(
                                            (_activeGeneratedTitle != null &&
                                                    _activeGeneratedTitle!
                                                        .trim()
                                                        .isNotEmpty)
                                                ? _activeGeneratedTitle!.trim()
                                                : currentSlide.title,
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                              fontFamily: _currentFontFamily,
                                              fontSize: 17,
                                              fontWeight: FontWeight.bold,
                                              color: isDark
                                                  ? Colors.white
                                                  : const Color(0xFF0F172A),
                                            ),
                                          ),
                                          if (_reportDeptController.text
                                              .trim()
                                              .isNotEmpty) ...[
                                            const SizedBox(height: 6),
                                            Text(
                                              KurdistanUniversitiesData.getLocalizedDepartmentName(
                                                _reportDeptController.text
                                                    .trim(),
                                                _selectedLanguage.code,
                                              ),
                                              textAlign: TextAlign.center,
                                              style: TextStyle(
                                                fontFamily: _currentFontFamily,
                                                fontSize: 12.5,
                                                color: isDark
                                                    ? Colors.grey[400]
                                                    : const Color(0xFF64748B),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),

                                    const SizedBox(height: 14),

                                    // Author (Student) & Supervisor Centered Cards
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Container(
                                            padding: const EdgeInsets.all(12),
                                            decoration: BoxDecoration(
                                              color: const Color(
                                                0xFF0284C7,
                                              ).withValues(alpha: 0.08),
                                              borderRadius:
                                                  BorderRadius.circular(14),
                                              border: Border.all(
                                                color: const Color(
                                                  0xFF0284C7,
                                                ).withValues(alpha: 0.3),
                                              ),
                                            ),
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.center,
                                              children: [
                                                Text(
                                                  _isEnglish
                                                      ? '👨‍🎓 Prepared by:'
                                                      : (_isArabic
                                                            ? '👨‍🎓 إعداد الطالب:'
                                                            : (_isBadini
                                                                  ? '👨‍🎓 ئامادەکرن ژ لایێ:'
                                                                  : '👨‍🎓 ئامادەکردنی:')),
                                                  textAlign: TextAlign.center,
                                                  style: TextStyle(
                                                    fontFamily:
                                                        _currentFontFamily,
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.bold,
                                                    color: const Color(
                                                      0xFF0284C7,
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(height: 4),
                                                Text(
                                                  _studentNameController.text
                                                          .trim()
                                                          .isNotEmpty
                                                      ? _studentNameController
                                                            .text
                                                            .trim()
                                                      : (_isEnglish
                                                            ? 'Student / Team'
                                                            : (_isArabic
                                                                  ? 'اسم الطالب / الفريق'
                                                                  : 'ناوی قوتابی / تیم')),
                                                  maxLines: 2,
                                                  textAlign: TextAlign.center,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontFamily:
                                                        _currentFontFamily,
                                                    fontSize: 13,
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Container(
                                            padding: const EdgeInsets.all(12),
                                            decoration: BoxDecoration(
                                              color: const Color(
                                                0xFF10B981,
                                              ).withValues(alpha: 0.08),
                                              borderRadius:
                                                  BorderRadius.circular(14),
                                              border: Border.all(
                                                color: const Color(
                                                  0xFF10B981,
                                                ).withValues(alpha: 0.3),
                                              ),
                                            ),
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.center,
                                              children: [
                                                Text(
                                                  _isEnglish
                                                      ? '👨‍🏫 Supervised by:'
                                                      : (_isArabic
                                                            ? '👨‍🏫 بإشراف الأستاذ:'
                                                            : (_isBadini
                                                                  ? '👨‍🏫 سەرپەرشتیار:'
                                                                  : '👨‍🏫 سەرپەرشتیاری:')),
                                                  textAlign: TextAlign.center,
                                                  style: TextStyle(
                                                    fontFamily:
                                                        _currentFontFamily,
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.bold,
                                                    color: const Color(
                                                      0xFF10B981,
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(height: 4),
                                                Text(
                                                  _supervisorNameController.text
                                                          .trim()
                                                          .isNotEmpty
                                                      ? _supervisorNameController
                                                            .text
                                                            .trim()
                                                      : (_isEnglish
                                                            ? 'Supervisor'
                                                            : (_isArabic
                                                                  ? 'الأستاذ المشرف'
                                                                  : 'مامۆستای سەرپەرشتیار')),
                                                  maxLines: 2,
                                                  textAlign: TextAlign.center,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontFamily:
                                                        _currentFontFamily,
                                                    fontSize: 13,
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),

                                    if (currentSlide
                                        .bulletPoints
                                        .isNotEmpty) ...[
                                      const SizedBox(height: 14),
                                      Text(
                                        _l(
                                          lang,
                                          en: '📌 Slide 1 Academic Focus & Overview:',
                                          ar: '📌 المحاور والنقاط الرئيسية للمقدمة:',
                                          ku: '📌 تەوەر و خاڵە سەرەکییەکانی ناساندن:',
                                        ),
                                        style: TextStyle(
                                          fontFamily: _currentFontFamily,
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.bold,
                                          color: isDark
                                              ? Colors.grey[300]
                                              : const Color(0xFF1E293B),
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      ...currentSlide.bulletPoints
                                          .asMap()
                                          .entries
                                          .map((entry) {
                                            final idx = entry.key + 1;
                                            final text = entry.value;
                                            return Container(
                                              margin: const EdgeInsets.only(
                                                bottom: 8,
                                              ),
                                              padding: const EdgeInsets.all(10),
                                              decoration: BoxDecoration(
                                                color: isDark
                                                    ? Colors.white.withValues(
                                                        alpha: 0.03,
                                                      )
                                                    : Colors.white,
                                                borderRadius:
                                                    BorderRadius.circular(12),
                                                border: Border.all(
                                                  color: isDark
                                                      ? Colors.white10
                                                      : const Color(0xFFE2E8F0),
                                                ),
                                              ),
                                              child: Row(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Container(
                                                    width: 22,
                                                    height: 22,
                                                    decoration: BoxDecoration(
                                                      color: const Color(
                                                        0xFF2563EB,
                                                      ).withValues(alpha: 0.15),
                                                      shape: BoxShape.circle,
                                                    ),
                                                    child: Center(
                                                      child: Text(
                                                        '$idx',
                                                        style: TextStyle(
                                                          fontFamily:
                                                              _currentFontFamily,
                                                          fontSize: 10.5,
                                                          fontWeight:
                                                              FontWeight.bold,
                                                          color: const Color(
                                                            0xFF2563EB,
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  Expanded(
                                                    child: Text(
                                                      text,
                                                      style: TextStyle(
                                                        fontFamily:
                                                            _currentFontFamily,
                                                        fontSize: 13,
                                                        height: 1.45,
                                                        color: isDark
                                                            ? Colors.grey[200]
                                                            : ZankoColors
                                                                  .textPrimary,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            );
                                          }),
                                    ],
                                  ] else ...[
                                    // ─── SLIDES 2 TO 8: CONTENT BULLET POINTS & RESEARCH DATA ───
                                    if (currentSlide.visualPrompt != null &&
                                        currentSlide
                                            .visualPrompt!
                                            .isNotEmpty) ...[
                                      Container(
                                        width: double.infinity,
                                        padding: const EdgeInsets.all(12),
                                        decoration: BoxDecoration(
                                          color: const Color(
                                            0xFF2563EB,
                                          ).withValues(alpha: 0.08),
                                          borderRadius: BorderRadius.circular(
                                            14,
                                          ),
                                          border: Border.all(
                                            color: const Color(
                                              0xFF2563EB,
                                            ).withValues(alpha: 0.25),
                                          ),
                                        ),
                                        child: Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            const Icon(
                                              CupertinoIcons
                                                  .photo_fill_on_rectangle_fill,
                                              color: Color(0xFF2563EB),
                                              size: 18,
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: Text(
                                                _l(
                                                  lang,
                                                  en: '🎯 Slide Visual Focus: ${currentSlide.visualPrompt!}',
                                                  ar: '🎯 التركيز البصري للشريحة: ${currentSlide.visualPrompt!}',
                                                  ku: '🎯 تیشکۆ و وێنەی سەرەکی: ${currentSlide.visualPrompt!}',
                                                ),
                                                style: TextStyle(
                                                  fontFamily:
                                                      _currentFontFamily,
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w600,
                                                  color: isDark
                                                      ? Colors.grey[200]
                                                      : const Color(0xFF1E3A8A),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(height: 14),
                                    ],

                                    ...currentSlide.bulletPoints
                                        .asMap()
                                        .entries
                                        .map((entry) {
                                          final idx = entry.key + 1;
                                          final text = entry.value;
                                          final isMetric =
                                              text.contains('٪') ||
                                              text.contains('%') ||
                                              text.contains('accuracy') ||
                                              text.contains('کارایی') ||
                                              text.contains('ڕێژە');

                                          return Container(
                                            margin: const EdgeInsets.only(
                                              bottom: 10,
                                            ),
                                            padding: const EdgeInsets.all(12),
                                            decoration: BoxDecoration(
                                              color: isMetric
                                                  ? const Color(
                                                      0xFF2563EB,
                                                    ).withValues(alpha: 0.06)
                                                  : (isDark
                                                        ? Colors.white
                                                              .withValues(
                                                                alpha: 0.03,
                                                              )
                                                        : Colors.white),
                                              borderRadius:
                                                  BorderRadius.circular(14),
                                              border: Border.all(
                                                color: isMetric
                                                    ? const Color(
                                                        0xFF2563EB,
                                                      ).withValues(alpha: 0.25)
                                                    : (isDark
                                                          ? Colors.white10
                                                          : const Color(
                                                              0xFFE2E8F0,
                                                            )),
                                              ),
                                            ),
                                            child: Row(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Container(
                                                  width: 24,
                                                  height: 24,
                                                  decoration: BoxDecoration(
                                                    color: isMetric
                                                        ? const Color(
                                                            0xFF2563EB,
                                                          )
                                                        : ZankoColors.accent
                                                              .withValues(
                                                                alpha: 0.15,
                                                              ),
                                                    shape: BoxShape.circle,
                                                  ),
                                                  child: Center(
                                                    child: Text(
                                                      '$idx',
                                                      style: TextStyle(
                                                        fontFamily:
                                                            _currentFontFamily,
                                                        fontSize: 11,
                                                        fontWeight:
                                                            FontWeight.bold,
                                                        color: isMetric
                                                            ? Colors.white
                                                            : ZankoColors
                                                                  .accent,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 10),
                                                Expanded(
                                                  child: Text(
                                                    text,
                                                    style: TextStyle(
                                                      fontFamily:
                                                          _currentFontFamily,
                                                      fontSize: 13.5,
                                                      height: 1.5,
                                                      fontWeight: isMetric
                                                          ? FontWeight.w600
                                                          : FontWeight.normal,
                                                      color: isDark
                                                          ? Colors.grey[200]
                                                          : ZankoColors
                                                                .textPrimary,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          );
                                        }),
                                  ],
                                  if (_selectedSlideIndex ==
                                      _parsedSlides.length - 1) ...[
                                    const SizedBox(height: 16),
                                    Container(
                                      width: double.infinity,
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 22,
                                        horizontal: 18,
                                      ),
                                      decoration: BoxDecoration(
                                        color: isDark
                                            ? const Color(0xFF1E3A8A)
                                            : const Color(0xFFEFF6FF),
                                        borderRadius: BorderRadius.circular(20),
                                        border: Border.all(
                                          color: const Color(0xFF2563EB),
                                          width: 2,
                                        ),
                                        boxShadow: [
                                          BoxShadow(
                                            color: const Color(
                                              0xFF2563EB,
                                            ).withValues(alpha: 0.25),
                                            blurRadius: 16,
                                            offset: const Offset(0, 6),
                                          ),
                                        ],
                                      ),
                                      child: Column(
                                        children: [
                                          const Text(
                                            '✨ 🎓 ✨',
                                            style: TextStyle(fontSize: 26),
                                          ),
                                          const SizedBox(height: 10),
                                          Text(
                                            '✨ ${PptxGeneratorService.getThankYouMessage(_selectedLanguage.code)} ✨',
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                              fontFamily: _currentFontFamily,
                                              fontSize: 20,
                                              fontWeight: FontWeight.bold,
                                              color: isDark
                                                  ? const Color(0xFF93C5FD)
                                                  : const Color(0xFF1D4ED8),
                                              letterSpacing: 0.5,
                                            ),
                                          ),
                                          const SizedBox(height: 8),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 12,
                                              vertical: 5,
                                            ),
                                            decoration: BoxDecoration(
                                              color: isDark
                                                  ? const Color(0xFF1E293B)
                                                  : Colors.white,
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                              border: Border.all(
                                                color: const Color(
                                                  0xFF38BDF8,
                                                ).withValues(alpha: 0.5),
                                              ),
                                            ),
                                            child: Text(
                                              _isEnglish
                                                  ? '💬 Open Floor for Academic Inquiries & Q&A Discussion'
                                                  : (_isArabic
                                                        ? '💬 باب المناقشة والأسئلة الأكاديمية مفتوح للجميع'
                                                        : '💬 کاتی پرسیار، سەرنج و گفتوگۆی زانستی واڵایە'),
                                              textAlign: TextAlign.center,
                                              style: TextStyle(
                                                fontFamily: _currentFontFamily,
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                                color: isDark
                                                    ? const Color(0xFF38BDF8)
                                                    : const Color(0xFF0284C7),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Separate Presenter Guidance Card
                    if (currentSlide.speakerNotes != null &&
                        currentSlide.speakerNotes!.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: ZankoColors.primary.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: ZankoColors.primary.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              CupertinoIcons.lightbulb_fill,
                              color: ZankoColors.primary,
                              size: 20,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _l(
                                      lang,
                                      en: '💡 Presenter Advice & Delivery Tips:',
                                      ar: '💡 نصائح وإرشادات للمتحدث أثناء العرض:',
                                      ku: '💡 ئامۆژگاری و ڕێنمایی بۆ پێشکەشکار:',
                                    ),
                                    style: TextStyle(
                                      fontFamily: _currentFontFamily,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.bold,
                                      color: ZankoColors.primary,
                                    ),
                                  ),
                                  const SizedBox(height: 5),
                                  Text(
                                    currentSlide.speakerNotes!,
                                    style: TextStyle(
                                      fontFamily: _currentFontFamily,
                                      fontSize: 12.5,
                                      height: 1.55,
                                      color: isDark
                                          ? Colors.grey[300]
                                          : const Color(0xFF451A03),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),

            const SizedBox(height: 14),

            // Slide Navigation Controls with Morph Indicator Badge
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // Previous Slide Button
                ElevatedButton.icon(
                  onPressed: _selectedSlideIndex > 0
                      ? () {
                          setState(() {
                            _selectedSlideIndex--;
                          });
                        }
                      : null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: isDark
                        ? const Color(0xFF1E293B)
                        : Colors.grey[100],
                    foregroundColor: isDark ? Colors.white : Colors.black87,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(
                        color: isDark ? Colors.white12 : Colors.grey[300]!,
                      ),
                    ),
                  ),
                  icon: const Icon(CupertinoIcons.chevron_back, size: 16),
                  label: Text(
                    _l(
                      lang,
                      en: 'Previous',
                      ar: 'السابق',
                      ku: 'پێشوو',
                      badini: 'یا پێشتر',
                    ),
                    style: TextStyle(
                      fontFamily: _currentFontFamily,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),

                // Morph Animation Indicator Badge
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF2563EB).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: const Color(0xFF2563EB).withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        CupertinoIcons.sparkles,
                        size: 13,
                        color: Color(0xFF2563EB),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        _l(
                          lang,
                          en: 'Slide ${_selectedSlideIndex + 1} of ${_parsedSlides.length} • Morph',
                          ar: 'شريحة ${_selectedSlideIndex + 1} من ${_parsedSlides.length} • انتقال سلس',
                          ku: 'سلایدی ${_selectedSlideIndex + 1} لە ${_parsedSlides.length} • جوڵەی مۆرف',
                          badini:
                              'سلایدا ${_selectedSlideIndex + 1} ژ ${_parsedSlides.length} • جوڵەیا مۆرف',
                        ),
                        style: TextStyle(
                          fontFamily: _currentFontFamily,
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                          color: const Color(0xFF2563EB),
                        ),
                      ),
                    ],
                  ),
                ),

                // Next Slide Button
                ElevatedButton.icon(
                  onPressed: _selectedSlideIndex < _parsedSlides.length - 1
                      ? () {
                          setState(() {
                            _selectedSlideIndex++;
                          });
                        }
                      : null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF2563EB),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: Text(
                    _l(
                      lang,
                      en: 'Next',
                      ar: 'التالي',
                      ku: 'داهاتوو',
                      badini: 'یا دووڤدا',
                    ),
                    style: TextStyle(
                      fontFamily: _currentFontFamily,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  label: const Icon(CupertinoIcons.chevron_forward, size: 16),
                ),
              ],
            ),

            const SizedBox(height: 16),
          ],

          // Custom Request Modification & Quick Regeneration Card
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.04)
                  : const Color(0xFFEFF6FF),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: const Color(0xFF2563EB).withValues(alpha: 0.25),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      CupertinoIcons.slider_horizontal_3,
                      color: Color(0xFF2563EB),
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _l(
                          lang,
                          en: 'Modify Custom Requirements & Regenerate:',
                          ar: 'تعديل المتطلبات وإعادة إنشاء السيمينار:',
                          ku: 'دەستکاریکردنی داواکاری و دروستکردنەوەی سیمینار:',
                          badini: 'دەستکارییا داواکاری و چێکرنەڤەیا سیمینارێ:',
                        ),
                        style: TextStyle(
                          fontFamily: _currentFontFamily,
                          fontSize: 12.5,
                          fontWeight: FontWeight.bold,
                          color: isDark
                              ? Colors.grey[200]
                              : const Color(0xFF1E3A8A),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _seminarNotesController,
                  minLines: 1,
                  maxLines: 3,
                  style: TextStyle(
                    fontFamily: _currentFontFamily,
                    fontSize: 12.5,
                  ),
                  decoration: InputDecoration(
                    hintText: _l(
                      lang,
                      en: 'e.g. Focus more on methodology, add specific metrics, instructor notes...',
                      ar: 'مثال: التركيز أكثر على المنهجية، إضافة إحصائيات محددة، ملاحظات الأستاذ...',
                      ku: 'نموونە: زیاتر تیشک بخەرە سەر لایەنی کردارەکی، ئاماری زیاتر دابنێ...',
                      badini:
                          'نموونە: زێدەتر بەحسێ میتۆدۆلۆجی بکە، ئامارێن زێدەتر دابنێ...',
                    ),
                    hintStyle: TextStyle(
                      fontFamily: _currentFontFamily,
                      fontSize: 12,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    filled: true,
                    fillColor: isDark
                        ? ZankoColors.darkBackground
                        : Colors.white,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  height: 42,
                  child: OutlinedButton.icon(
                    onPressed: _isLoading
                        ? null
                        : () {
                            final topic =
                                _activeGeneratedTitle ??
                                _topicSearchController.text.trim();
                            if (topic.isNotEmpty) {
                              _generateFullSeminar(topic);
                            }
                          },
                    icon: _isLoading
                        ? const CupertinoActivityIndicator()
                        : const Icon(
                            CupertinoIcons.sparkles,
                            color: Color(0xFF2563EB),
                            size: 16,
                          ),
                    label: Text(
                      _l(
                        lang,
                        en: 'Regenerate Seminar with this Request ⚡',
                        ar: 'إعادة إنشاء السيمينار وفق هذا الطلب ⚡',
                        ku: 'نوێکردنەوە بەپێی ئەم داواکارییە ⚡',
                        badini: 'نوێکرنەڤە ب پێی ڤێ داواکاریێ ⚡',
                      ),
                      style: TextStyle(
                        fontFamily: _currentFontFamily,
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFF2563EB),
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(
                        color: Color(0xFF2563EB),
                        width: 1.5,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),
          const Divider(),
          const SizedBox(height: 12),

          // Primary Full-Width PowerPoint Download Action
          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton.icon(
              onPressed: _isExportingPptx ? null : _exportPptx,
              icon: _isExportingPptx
                  ? const CupertinoActivityIndicator(color: Colors.white)
                  : const Icon(
                      CupertinoIcons.arrow_down_doc_fill,
                      color: Colors.white,
                      size: 20,
                    ),
              label: Text(
                _isExportingPptx
                    ? _l(
                        lang,
                        en: 'Creating Presentation...',
                        ar: 'جاري إنشاء ملف PowerPoint...',
                        ku: 'دروستکردنی فایلی پاوەرپۆینت...',
                      )
                    : _l(
                        lang,
                        en: '📥 Download PowerPoint (.pptx)',
                        ar: '📥 تحميل ملف PowerPoint (.pptx)',
                        ku: '📥 داگرتنی فایلی پاوەرپۆینت (.pptx)',
                      ),
                style: TextStyle(
                  fontFamily: _currentFontFamily,
                  fontWeight: FontWeight.bold,
                  fontSize: 14.5,
                  color: Colors.white,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF2563EB), // Royal Sapphire Blue
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                elevation: 3,
                shadowColor: const Color(0xFF2563EB).withValues(alpha: 0.4),
              ),
            ),
          ),

          // Return to suggested topics button
          if (_suggestedTopics.isNotEmpty) ...[
            const SizedBox(height: 10),
            Center(
              child: TextButton.icon(
                onPressed: () {
                  setState(() {
                    _parsedSlides = [];
                    _generatedResult = null;
                  });
                },
                icon: const Icon(CupertinoIcons.arrow_left_circle, size: 16),
                label: Text(
                  _l(
                    lang,
                    en: 'Back to suggested topics',
                    ar: 'العودة إلى قائمة الموضوعات المقترحة',
                    ku: 'گەڕانەوە بۆ لیستی بابەتە پێشنیارکراوەکان',
                  ),
                  style: TextStyle(
                    fontFamily: _currentFontFamily,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ─── 6. Academic Report Viewer & Exporter ──────────────────────────────────
  Widget _buildReportViewerCard(bool isDark) {
    if (_parsedReport == null || _parsedReport!.pages.isEmpty)
      return const SizedBox();

    final lang = Provider.of<LanguageProvider>(context);
    final currentPage = _selectedReportPageIndex < _parsedReport!.pages.length
        ? _parsedReport!.pages[_selectedReportPageIndex]
        : _parsedReport!.pages.first;

    final isRtlReport = !_isEnglish;
    final reportDir = isRtlReport ? TextDirection.rtl : TextDirection.ltr;
    final reportAlign = isRtlReport ? TextAlign.right : TextAlign.left;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark ? ZankoColors.darkCard : Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: const Color(0xFFF97316).withValues(alpha: 0.35),
          width: 1.5,
        ),
        boxShadow: isDark ? [] : ZankoShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF97316).withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        CupertinoIcons.doc_text_fill,
                        color: Color(0xFFF97316),
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _l(
                          lang,
                          en: 'Academic Report (${_parsedReport!.pages.length} Pages)',
                          ar: 'التقرير الأكاديمي (${_parsedReport!.pages.length} صفحات)',
                          ku: 'ڕاپۆرتی ئەکادیمی (${_parsedReport!.pages.length} پەڕە)',
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: _currentFontFamily,
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    onPressed: _isExportingPdf ? null : _exportPdf,
                    icon: _isExportingPdf
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CupertinoActivityIndicator(),
                          )
                        : const Icon(
                            CupertinoIcons.doc_richtext,
                            color: Color(0xFFDC2626),
                            size: 20,
                          ),
                    tooltip: 'PDF (.pdf)',
                  ),
                  IconButton(
                    onPressed: _isExportingDocx ? null : _exportDocx,
                    icon: _isExportingDocx
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CupertinoActivityIndicator(),
                          )
                        : const Icon(
                            CupertinoIcons.doc_fill,
                            color: Color(0xFF2B579A),
                            size: 20,
                          ),
                    tooltip: 'Word (.docx)',
                  ),
                  IconButton(
                    onPressed: _copyToClipboard,
                    icon: Icon(
                      CupertinoIcons.doc_on_doc,
                      color: ZankoColors.accent,
                      size: 20,
                    ),
                    tooltip: _l(lang, en: 'Copy', ar: 'نسخ', ku: 'کۆپیکردن'),
                  ),
                ],
              ),
            ],
          ),

          const Divider(),
          const SizedBox(height: 10),

          // Horizontal Page Switcher
          SizedBox(
            height: 42,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: _parsedReport!.pages.length,
              itemBuilder: (ctx, i) {
                final isSel = i == _selectedReportPageIndex;
                return GestureDetector(
                  onTap: () => setState(() => _selectedReportPageIndex = i),
                  child: Container(
                    margin: const EdgeInsets.only(left: 8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: isSel
                          ? ZankoColors.primary
                          : (isDark ? Colors.white10 : Colors.grey[200]),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Center(
                      child: Text(
                        _l(
                          lang,
                          en: 'Page ${i + 1}',
                          ar: 'صفحة ${i + 1}',
                          ku: 'پەڕەی ${i + 1}',
                        ),
                        style: TextStyle(
                          fontFamily: _currentFontFamily,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: isSel
                              ? Colors.white
                              : (isDark
                                    ? Colors.grey[300]
                                    : ZankoColors.textPrimary),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),

          const SizedBox(height: 16),

          // Active Page Content Display (RTL for Kurdish, Badini, Arabic; LTR for English)
          Directionality(
            textDirection: reportDir,
            child: Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: isDark
                    ? ZankoColors.darkBackground
                    : const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Page Header / Type Badge
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFC00000), // Crimson Red
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          _l(
                            lang,
                            en: 'Page ${currentPage.pageNumber} of ${_parsedReport!.pages.length}',
                            ar: 'صفحة ${currentPage.pageNumber} من ${_parsedReport!.pages.length}',
                            ku: 'پەڕەی ${currentPage.pageNumber} لە ${_parsedReport!.pages.length}',
                          ),
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 11,
                          ),
                        ),
                      ),
                      Text(
                        currentPage.pageType.toUpperCase(),
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Colors.grey,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Page Title
                  Text(
                    currentPage.pageTitle,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: _currentFontFamily,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                    ),
                  ),
                  const Divider(height: 18),

                  // Page 1: Cover Page (All texts are centered)
                  if (currentPage.pageType == 'cover') ...[
                    _buildCoverPageView(isDark),
                  ] else if (currentPage.pageType == 'toc') ...[
                    // Page 2: Table of Contents
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 20),
                        child: Text(
                          currentPage.pageTitle,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: _currentFontFamily,
                            fontWeight: FontWeight.bold,
                            fontSize: 20,
                            color: Colors.black,
                          ),
                        ),
                      ),
                    ),
                    ...currentPage.bulletPoints.map(
                      (item) => Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.03)
                              : Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isDark
                                ? Colors.white10
                                : const Color(0xFFE2E8F0),
                          ),
                        ),
                        child: Row(
                          children: [
                            const Text(
                              '🔹 ',
                              style: TextStyle(
                                color: Colors.black,
                                fontSize: 14,
                              ),
                            ),
                            Expanded(
                              child: Text(
                                item,
                                textAlign: reportAlign,
                                textDirection: reportDir,
                                style: TextStyle(
                                  fontFamily: _currentFontFamily,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13.5,
                                  color: isDark
                                      ? Colors.white
                                      : const Color(0xFF0F172A),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ] else if (currentPage.pageType == 'references') ...[
                    // Page 8: References (Size 20 Bold)
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 20),
                        child: Text(
                          currentPage.pageTitle,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: _currentFontFamily,
                            fontWeight: FontWeight.bold,
                            fontSize: 20,
                            color: Colors.black,
                          ),
                        ),
                      ),
                    ),
                    ...currentPage.bulletPoints.asMap().entries.map((entry) {
                      final idx = entry.key + 1;
                      final refText = entry.value;
                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.03)
                              : Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isDark
                                ? Colors.white10
                                : const Color(0xFFE2E8F0),
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '$idx. ',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                                color: Colors.black,
                              ),
                            ),
                            Expanded(
                              child: Text(
                                refText,
                                textAlign: reportAlign,
                                textDirection: reportDir,
                                style: TextStyle(
                                  fontFamily: _currentFontFamily,
                                  fontSize: 14,
                                  height: 1.6,
                                  color: isDark
                                      ? Colors.grey[200]
                                      : const Color(0xFF1E293B),
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                  ] else ...[
                    // Content Sections (Size 20 Bold Titles, Size 14 Regular Content)
                    if (currentPage.sections.isNotEmpty) ...[
                      ...currentPage.sections.map(
                        (sec) => Container(
                          margin: const EdgeInsets.only(bottom: 20),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.02)
                                : Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: isDark
                                  ? Colors.white10
                                  : const Color(0xFFE2E8F0),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Text(
                                '${sec.sectionNumber}. ${sec.title}',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontFamily: _currentFontFamily,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 20,
                                  color: Colors.black,
                                ),
                              ),
                              const SizedBox(height: 12),
                              if (sec.content.isNotEmpty)
                                Text(
                                  sec.content,
                                  textAlign: reportAlign,
                                  textDirection: reportDir,
                                  style: TextStyle(
                                    fontFamily: _currentFontFamily,
                                    fontSize: 14,
                                    height: 1.65,
                                    color: isDark
                                        ? Colors.grey[200]
                                        : const Color(0xFF1E293B),
                                  ),
                                ),
                              if (sec.bulletPoints.isNotEmpty) ...[
                                const SizedBox(height: 10),
                                ...sec.bulletPoints.map(
                                  (bullet) => Padding(
                                    padding: const EdgeInsets.only(bottom: 6),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const Text(
                                          '• ',
                                          style: TextStyle(
                                            color: Colors.black,
                                            fontSize: 16,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        Expanded(
                                          child: Text(
                                            bullet,
                                            textAlign: reportAlign,
                                            textDirection: reportDir,
                                            style: TextStyle(
                                              fontFamily: _currentFontFamily,
                                              fontSize: 14,
                                              height: 1.5,
                                              color: isDark
                                                  ? Colors.grey[300]
                                                  : const Color(0xFF334155),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),

                      // Diagram
                      if (currentPage.imageUrl != null &&
                          currentPage.imageUrl!.isNotEmpty) ...[
                        Container(
                          width: double.infinity,
                          margin: const EdgeInsets.only(top: 6, bottom: 12),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: isDark
                                  ? Colors.white12
                                  : const Color(0xFFE2E8F0),
                            ),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(16),
                            child: Column(
                              children: [
                                SizedBox(
                                  height: 170,
                                  width: double.infinity,
                                  child: Image.network(
                                    currentPage.imageUrl!,
                                    fit: BoxFit.cover,
                                    loadingBuilder: (ctx, child, progress) =>
                                        progress == null
                                        ? child
                                        : const Center(
                                            child: CupertinoActivityIndicator(),
                                          ),
                                    errorBuilder: (ctx, err, stack) =>
                                        Container(
                                          height: 120,
                                          color: Colors.grey[900],
                                          child: const Center(
                                            child: Icon(
                                              CupertinoIcons.photo,
                                              size: 40,
                                              color: Colors.grey,
                                            ),
                                          ),
                                        ),
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 6,
                                  ),
                                  color: isDark
                                      ? const Color(0xFF1E293B)
                                      : const Color(0xFFF8FAFC),
                                  child: Text(
                                    _l(
                                      lang,
                                      en: 'Figure (${currentPage.pageNumber - 2}): ${currentPage.pageTitle}',
                                      ar: 'الشكل العلمي (${currentPage.pageNumber - 2}): ${currentPage.pageTitle}',
                                      ku: 'شێوەی زانستی (${currentPage.pageNumber - 2}): ${currentPage.pageTitle}',
                                    ),
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontFamily: _currentFontFamily,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.bold,
                                      color: const Color(0xFFC00000),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ],
                ],
              ),
            ),
          ),

          // Custom Request Modification & Quick Regeneration Card for Reports
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.04)
                  : const Color(0xFFFFF7ED),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: const Color(0xFFF97316).withValues(alpha: 0.25),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      CupertinoIcons.slider_horizontal_3,
                      color: Color(0xFFF97316),
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _l(
                          lang,
                          en: 'Modify Custom Requirements & Regenerate Report:',
                          ar: 'تعديل المتطلبات وإعادة إنشاء التقرير:',
                          ku: 'دەستکاریکردنی داواکاری و دروستکردنەوەی ڕاپۆرت:',
                          badini: 'دەستکارییا داواکاری و چێکرنەڤەیا ڕاپۆرتێ:',
                        ),
                        style: TextStyle(
                          fontFamily: _currentFontFamily,
                          fontSize: 12.5,
                          fontWeight: FontWeight.bold,
                          color: isDark
                              ? Colors.grey[200]
                              : const Color(0xFF9A3412),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _reportNotesController,
                  minLines: 1,
                  maxLines: 3,
                  style: TextStyle(
                    fontFamily: _currentFontFamily,
                    fontSize: 12.5,
                  ),
                  decoration: InputDecoration(
                    hintText: _l(
                      lang,
                      en: 'e.g. Expand on section 4, add specific metrics, instructor notes...',
                      ar: 'مثال: توسيع المحور الرابع، إضافة إحصائيات محددة، ملاحظات الأستاذ...',
                      ku: 'نموونە: زیاتر ڕوونکردنەوە بدە، نموونەی کرداری زیاتر دابنێ، تێبینی مامۆستا...',
                      badini:
                          'نموونە: بەحسێ نموونەیێن پراکتیکی بکە، تەوەری ٤ درێژتر بکە...',
                    ),
                    hintStyle: TextStyle(
                      fontFamily: _currentFontFamily,
                      fontSize: 12,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    filled: true,
                    fillColor: isDark
                        ? ZankoColors.darkBackground
                        : Colors.white,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  height: 42,
                  child: OutlinedButton.icon(
                    onPressed: _isLoading
                        ? null
                        : () {
                            final topic =
                                _activeGeneratedTitle ??
                                _topicSearchController.text.trim();
                            if (topic.isNotEmpty) {
                              _generateAcademicReport(topic);
                            }
                          },
                    icon: _isLoading
                        ? const CupertinoActivityIndicator()
                        : const Icon(
                            CupertinoIcons.sparkles,
                            color: Color(0xFFF97316),
                            size: 16,
                          ),
                    label: Text(
                      _l(
                        lang,
                        en: 'Regenerate Report with this Request ⚡',
                        ar: 'إعادة إنشاء التقرير وفق هذا الطلب ⚡',
                        ku: 'نوێکردنەوە بەپێی ئەم داواکارییە ⚡',
                        badini: 'نوێکرنەڤە ب پێی ڤێ داواکاریێ ⚡',
                      ),
                      style: TextStyle(
                        fontFamily: _currentFontFamily,
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFFF97316),
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(
                        color: Color(0xFFF97316),
                        width: 1.5,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),
          const Divider(),
          const SizedBox(height: 12),

          // Download Word (.docx) Full Width Primary Button
          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton.icon(
              onPressed: _isExportingDocx ? null : _exportDocx,
              icon: _isExportingDocx
                  ? const CupertinoActivityIndicator(color: Colors.white)
                  : const Icon(
                      CupertinoIcons.doc_fill,
                      color: Colors.white,
                      size: 20,
                    ),
              label: Text(
                _isExportingDocx
                    ? _l(
                        lang,
                        en: 'Creating Word file...',
                        ar: 'جاري إنشاء ملف Word...',
                        ku: 'دروستکردنی فایلی وۆرد...',
                      )
                    : _l(
                        lang,
                        en: '📄 Download Word Document (.docx)',
                        ar: '📄 تحميل التقرير بصيغة Word (.docx)',
                        ku: '📄 داگرتنی ڕاپۆرت بە فایلی وۆرد (.docx)',
                      ),
                style: TextStyle(
                  fontFamily: _currentFontFamily,
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                  color: Colors.white,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF2B579A), // Word Blue
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                elevation: 2,
              ),
            ),
          ),

          // Return to suggested topics button
          if (_suggestedTopics.isNotEmpty) ...[
            const SizedBox(height: 10),
            Center(
              child: TextButton.icon(
                onPressed: () {
                  setState(() {
                    _parsedReport = null;
                    _generatedResult = null;
                  });
                },
                icon: const Icon(CupertinoIcons.arrow_left_circle, size: 16),
                label: Text(
                  _l(
                    lang,
                    en: 'Back to suggested topics',
                    ar: 'العودة إلى قائمة الموضوعات المقترحة',
                    ku: 'گەڕانەوە بۆ لیستی بابەتە پێشنیارکراوەکان',
                  ),
                  style: TextStyle(
                    fontFamily: _currentFontFamily,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCoverPageView(bool isDark) {
    final ministryLine1 = _isEnglish
        ? 'Kurdistan Regional Government - Iraq'
        : (_isArabic
              ? 'حكومة إقليم كوردستان - العراق'
              : (_isBadini
                    ? 'حکومەتا هەرێما کوردستانێ - عیراق'
                    : 'حکومەتی هەرێمی کوردستان - عێراق'));

    final ministryLine2 = _isEnglish
        ? 'Ministry of Higher Education & Scientific Research'
        : (_isArabic
              ? 'وزارة التعليم العالي والبحث العلمي'
              : (_isBadini
                    ? 'وەزارەتا خوێندنا باڵا و ڤەکۆلینێن زانستی'
                    : 'وەزارەتی خوێندنی باڵا و توێژینەوەی زانستی'));

    final preparedLabel = _isEnglish
        ? 'Prepared by:'
        : (_isArabic
              ? 'إعداد الطالب:'
              : (_isBadini
                    ? 'ئامادەکرن ژ لایێ قوتابی:'
                    : 'ئامادەکردنی خوێندکار:'));

    final supervisorLabel = _isEnglish
        ? 'Supervised by:'
        : (_isArabic
              ? 'بإشراف الأستاذ:'
              : (_isBadini
                    ? 'ب سەرپەرشتیا مامۆستای:'
                    : 'بەسەرپەرشتیی مامۆستا:'));

    final academicYearLabel = _isEnglish
        ? 'Academic Year:'
        : (_isArabic
              ? 'العام الدراسي:'
              : (_isBadini
                    ? 'ساڵا خوێندنا ئەکادیمی:'
                    : 'ساڵی خوێندنی ئەکادیمی:'));

    final yearText = _parsedReport!.academicYear.isNotEmpty
        ? _parsedReport!.academicYear
        : '2025 - 2026';

    final studentList = _parsedReport!.studentName
        .split(RegExp(r'[\n\r,،]+'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 15,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // ── 1. University Logo & Official Header ──
          _buildLogoWidget(),
          const SizedBox(height: 14),

          // Ministry Line 1
          Text(
            ministryLine1,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: _currentFontFamily,
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: Colors.black87,
            ),
          ),
          const SizedBox(height: 3),

          // Ministry Line 2
          Text(
            ministryLine2,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: _currentFontFamily,
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: Colors.black87,
            ),
          ),
          const SizedBox(height: 8),

          // University Name (Large, Bold, Solid Black)
          Text(
            _parsedReport!.universityName,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: _currentFontFamily,
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Colors.black,
            ),
          ),

          // Department Name (Bold, Black)
          if (_parsedReport!.departmentName.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              _parsedReport!.departmentName,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: _currentFontFamily,
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: Colors.black,
              ),
            ),
          ],

          const SizedBox(height: 14),
          // Clean Divider Line
          Container(width: 140, height: 1.5, color: const Color(0xFF0F172A)),
          const SizedBox(height: 36),

          // ── 2. Report Main Title (Direct, Bold Black, Large) ──
          Text(
            DocxGeneratorService.cleanTopicTitle(_parsedReport!.title),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: _currentFontFamily,
              fontSize: 22,
              fontWeight: FontWeight.w900,
              color: Colors.black,
              height: 1.45,
            ),
          ),

          const SizedBox(height: 50),

          // ── 3. Student & Supervisor Information (هەمووی بە تەواوی لە ناوەڕاستن) ──
          Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                preparedLabel,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: _currentFontFamily,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: Colors.black,
                ),
              ),
              const SizedBox(height: 6),
              if (studentList.isEmpty)
                Text(
                  _parsedReport!.studentName.isNotEmpty
                      ? _parsedReport!.studentName
                      : (_isEnglish
                            ? 'Student Name'
                            : (_isArabic ? 'اسم الطالب' : 'ناوی قوتابی')),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: _currentFontFamily,
                    fontSize: 14.5,
                    fontWeight: FontWeight.bold,
                    color: Colors.black,
                  ),
                )
              else
                ...studentList.map(
                  (s) => Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: Text(
                      s,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: _currentFontFamily,
                        fontSize: 14.5,
                        fontWeight: FontWeight.bold,
                        color: Colors.black,
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 24),
              Text(
                supervisorLabel,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: _currentFontFamily,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: Colors.black,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _parsedReport!.supervisorName.isNotEmpty
                    ? _parsedReport!.supervisorName
                    : (_isEnglish
                          ? 'Supervisor Name'
                          : (_isArabic ? 'اسم المشرف' : 'ناوی مامۆستا')),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: _currentFontFamily,
                  fontSize: 14.5,
                  fontWeight: FontWeight.bold,
                  color: Colors.black,
                ),
              ),
            ],
          ),

          const SizedBox(height: 48),

          // ── 4. Academic Year at Bottom ──
          Text(
            '$academicYearLabel $yearText',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: _currentFontFamily,
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: Colors.black,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLogoWidget() {
    if (_universityLogoBytes != null && _universityLogoBytes!.isNotEmpty) {
      return Container(
        width: 64,
        height: 64,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: const Color(0xFF0F172A), width: 1.5),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.1),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: ClipOval(
          child: Image.memory(
            _universityLogoBytes!,
            width: 64,
            height: 64,
            fit: BoxFit.cover,
          ),
        ),
      );
    }

    // Official Academic Emblem Seal
    return Container(
      width: 60,
      height: 60,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: const Color(0xFF0F172A),
        border: Border.all(color: const Color(0xFF334155), width: 2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.15),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.school_rounded, color: Colors.white, size: 26),
            const SizedBox(height: 2),
            Text(
              'ZANKO',
              style: TextStyle(
                fontFamily: _currentFontFamily,
                fontSize: 8,
                fontWeight: FontWeight.w900,
                color: const Color(0xFF94A3B8),
                letterSpacing: 1,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─── Raw Result Fallback Card ──────────────────────────────────────────────
  Widget _buildRawResultCard(bool isDark) {
    final lang = Provider.of<LanguageProvider>(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark ? ZankoColors.darkCard : Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: ZankoColors.accent.withValues(alpha: 0.3),
          width: 1.5,
        ),
        boxShadow: isDark ? [] : ZankoShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(
                    CupertinoIcons.checkmark_seal_fill,
                    color: ZankoColors.accent,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _l(lang, en: 'Results', ar: 'النتائج', ku: 'ئەنجامەکان'),
                    style: TextStyle(
                      fontFamily: _currentFontFamily,
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                ],
              ),
              IconButton(
                onPressed: _copyToClipboard,
                icon: Icon(
                  CupertinoIcons.doc_on_doc,
                  color: ZankoColors.accent,
                  size: 20,
                ),
              ),
            ],
          ),
          const Divider(),
          const SizedBox(height: 10),
          SelectableText(
            _generatedResult!,
            style: TextStyle(
              fontFamily: _currentFontFamily,
              fontSize: 14,
              height: 1.6,
              color: isDark ? Colors.grey[200] : ZankoColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }

  // ─── Fallback Topics Pool ──────────────────────────────────────────────────
  String _generateFallbackTopicsText(String dept) {
    final safeDept = dept.trim().isEmpty ? 'زانست و تەکنۆلۆژیا' : dept.trim();
    final dLower = safeDept.toLowerCase();

    List<Map<String, String>> pool = [];

    if (dLower.contains('مێژوو') ||
        dLower.contains('کورد') ||
        dLower.contains('شوێنەوار') ||
        dLower.contains('شارستانی') ||
        dLower.contains('hist') ||
        dLower.contains('kurd')) {
      pool = [
        {
          'ku':
              'شیکاریی بەڵگەنامە مێژووییەکانی $safeDept و کاریگەرییان لەسەر ناوچەکە',
          'badini':
              'شیکاریا بەلگەنامەیێن مێژوویی یێن $safeDept و کارتێکرنا وان ل سەر دەڤەرێ',
          'en': 'Historical Documentation & Archival Analysis of $safeDept',
          'sum':
              'لێکۆڵینەوەی قووڵی ئەکادیمی لەسەر سەرچاوە، بەڵگەنامە و دەستنووسە مێژووییەکانی پەیوەست بە $safeDept.',
          'q': 'سەرچاوە مێژووییەکان چۆن ڕاستیی ڕووداوە سەرەکییەکان دەسەلمێنن؟',
        },
        {
          'ku':
              'قۆناغە وەرچەرخانە سیاسی و کەلتوورییەکانی $safeDept لە سەردەمی هاوچەرخدا',
          'badini':
              'قۆناغێن وەرچەرخانا سیاسی و کەلتووری یێن $safeDept د چەرخێ نوی دا',
          'en': 'Socio-Political Evolutions and Cultural Dynamics in $safeDept',
          'sum':
              'هەڵسەنگاندنی زانستی بۆ گۆڕانکارییە سیاسی، ئابووری و کۆمەڵایەتییەکان لە قۆناغە جیاوازەکاندا.',
          'q':
              'کاریگەریی ئەم قۆناغانە لەسەر دروستبوونی شوناسی هاوچەرخ چی بووە؟',
        },
        {
          'ku': 'پێگەی جوگرافی و ستراتیجیی $safeDept و ململانێ نێودەوڵەتییەکان',
          'badini':
              'پێگەهێ جوگرافی و ستراتیجی یێ $safeDept و ململانێیێن نێڤدەولەتی',
          'en':
              'Geostrategic Significance and Regional Geopolitics of $safeDept',
          'sum':
              'شیکاریی جیۆپۆلەتیکی و بایەخی ستراتیجیی ناوچەکە لە هاوکێشە نێودەوڵەتی و دیپلۆماسییەکاندا.',
          'q': 'چۆن پێگەی جوگرافی بووەتە هۆی سەرنجڕاکێشانی هێزە هەرێمییەکان؟',
        },
        {
          'ku': 'شوێنەوارە دێرینەکان و میراتی شارستانیی $safeDept',
          'badini': 'شوێنەوارێن کەڤن و میراتێ شارستانی یێ $safeDept',
          'en':
              'Archaeological Heritage and Ancient Civilizations in $safeDept',
          'sum':
              'پشکنینی پاشماوە شوێنەوارییەکان و بەڵگە زانستییەکان لەسەر دێرینی و پەرەسەندنی شارستانیەتەکە.',
          'q':
              'شوێنەوارە دۆزراوەکان چۆن مێژووی ژیانی مرۆڤایەتی لە ناوچەکەدا ڕوون دەکەنەوە؟',
        },
        {
          'ku':
              'ئاسۆی نوێ لە توێژینەوەی ئەکادیمی و میتۆدۆلۆجی سەبارەت بە $safeDept',
          'badini':
              'ئاسۆیێن نوی د ڤەکۆلینێن ئەکادیمی و میتۆدۆلۆجی دا دەربارەی $safeDept',
          'en':
              'Contemporary Historiographical Methodologies in Studying $safeDept',
          'sum':
              'پەیڕەوکردنی میتۆدی زانستیی هاوچەرخ بۆ پێداچوونەوە و شیکاریی بەڵگەنامەیی دەربارەی $safeDept.',
          'q': 'میتۆدە نوێیەکان چۆن یارمەتیدەری شیکارییەکی بێلایەنانەن؟',
        },
      ];
    } else if (dLower.contains('تەندروست') ||
        dLower.contains('پزیشک') ||
        dLower.contains('تاقیگە') ||
        dLower.contains('دەرمان') ||
        dLower.contains('med') ||
        dLower.contains('health') ||
        dLower.contains('nurs') ||
        dLower.contains('pharma') ||
        dLower.contains('طب') ||
        dLower.contains('صح')) {
      pool = [
        {
          'ku':
              'کاریگەریی نانۆتەکنۆلۆژیا لە دەستنیشانکردن و چارەسەری نەخۆشییە شێرپەنجەییەکان',
          'badini':
              'کارتێکرنا نانۆتەکنۆلۆژیایێ د دەستنیشانکرن و چارەسەرکرنا نەخۆشیێن شێرپەنجەیێ دا',
          'en':
              'Nanotechnology Applications in Oncology Diagnosis and Targeted Therapy',
          'sum':
              'لێکۆڵینەوە لەسەر بەکارهێنانی تەنۆلکە نانۆییەکان بۆ گەیاندنی دەرمان بە خانە تووشبووەکان بەبێ زیانگەیاندن بە خانە ساغەکان.',
          'q':
              'چۆن نانۆپارتیکڵەکان دەتوانن ڕێژەی کاریگەریی چارەسەری کیمیایی بەرز بکەنەوە؟',
        },
        {
          'ku':
              'ڕۆڵی ژیریی دەستکرد لە شیکاریی وێنەی پزیشکی و تیشکناسی (Radiology)',
          'badini':
              'ڕۆلێ ژیرییا دەستکرد د شیکاریا وێنەیێن پزیشکی و تیشکێ دا (Radiology)',
          'en':
              'Artificial Intelligence in Medical Image Processing and Radiology',
          'sum':
              'هەڵسەنگاندنی ئەلگۆریتمەکانی بینینی کۆمپیوتەری بۆ دەستنیشانکردنی زووەوەختی وەرەم و شکانە وردەکان بە وردبینی ٩٨٪.',
          'q':
              'تا چەند مۆدێلە قووڵەکان دەتوانن یارمەتیدەری پزیشکانی تیشک بن لە کەمکردنەوەی هەڵەکاندا؟',
        },
        {
          'ku':
              'بەرگری دژەبەکتریایی (Antibiotic Resistance) و بەکارهێنانی چارەسەری بەکتریۆفەیج',
          'badini':
              'بەرگرییا دژەبەکتریایی (Antibiotic Resistance) و بکارئینانا چارەسەرییا بەکتریۆفەیج',
          'en': 'Bacterial Resistance to Antibiotics and Bacteriophage Therapy',
          'sum':
              'شیکاریی مەترسییەکانی بڵاوبوونەوەی سوپەربەکتریای بەرگریکار و چارەسەرە نوێیە بایۆلۆجییەکان.',
          'q':
              'ئایا چارەسەری بەکتریۆفەیج دەتوانێت جێگرەوەی دژەبەکتریا باوەکان بێت؟',
        },
        {
          'ku':
              'کاریگەریی مایکڕۆبایۆمی ڕیخۆڵە لەسەر نەخۆشییە دەماری و دەروونییەکان (Gut-Brain Axis)',
          'badini':
              'کارتێکرنا مایکڕۆبایۆما ڕیڤیکان ل سەر نەخۆشیێن دەماری و دەروونی (Gut-Brain Axis)',
          'en':
              'Gut Microbiome and the Gut-Brain Axis in Neurological Disorders',
          'sum':
              'لێکۆڵینەوە لە پەیوەندی نێوان بەکتریای سوودبەخشی هەرس و باری دەروونی و نەخۆشییەکانی پارکینسۆن و خەمۆکی.',
          'q':
              'میکانیزمە بایۆکیمیاییەکانی پەیوەندی نێوان کۆئەندامی هەرس و مێشک چین؟',
        },
      ];
    } else {
      pool = [
        {
          'ku':
              'بنەما تیۆرییەکان، پێکهاتەی سەرەکی و چوارچێوەی زانستی لە «$safeDept»',
          'badini':
              'بنەمایێن تیۆری، پێکهاتەیا سەرەکی و چوارچۆڤێ زانستی د «$safeDept» دا',
          'en': 'Theoretical Foundations and Advanced Frameworks in $safeDept',
          'sum':
              'شیکاریی قووڵی بنەما تیۆرییەکان و شێوازەکانی پەرەپێدانی زانستی لە بواری $safeDept.',
          'q':
              'چۆن ئەم چوارچێوەیە بەشداری لە پێشخستنی زانستیی ئەم بوارەدا دەکات؟',
        },
        {
          'ku':
              'جێبەجێکردنی پراکتیکی، میتۆدۆلۆجیای سەردەمیانە و بەکارهێنان لە «$safeDept»',
          'badini':
              'جێبەجێکرنا پراکتیکی، میتۆدۆلۆجییا سەردەم و بکارئینان د «$safeDept» دا',
          'en':
              'Practical Methodologies and Contemporary Implementations in $safeDept',
          'sum':
              'لێکۆڵینەوە لەسەر ئەزموونە پراکتیکییەکان و تەکنیکە نوێیەکانی جێبەجێکردن لە $safeDept.',
          'q':
              'کەڵک و دەرئەنجامە پراکتیکییەکانی ئەم تەکنیکانە لەسەر زەمینەی واقیع چین؟',
        },
        {
          'ku':
              'ئاستەنگە سەرەکییەکان، ڕەهەندە تەکنیکییەکان و چارەسەرە پێشنیارکراوەکان لە «$safeDept»',
          'badini':
              'ئاریشەیێن سەرەکی، ڕەهەندێن تەکنیکی و چارەسەریێن پێشنیارکری د «$safeDept» دا',
          'en':
              'Critical Challenges, Technical Dimensions & Mitigation Strategies in $safeDept',
          'sum':
              'شیکاریی کێشە و ئاستەنگە ئەکادیمی و پراکتیکییەکان لەگەڵ پێشکەشکردنی چارەسەری زانستی.',
          'q':
              'چۆن دەتوانرێت ئاستەنگە سەرەکییەکانی ئەم بوارە بە کەمترین تێچوو چارەسەر بکرێن؟',
        },
        {
          'ku':
              'بەراوردکاریی سیستەمەکان، پێوەرەکانی کواڵیتی و کارایی لە «$safeDept»',
          'badini':
              'بەراوردکرنا سیستەمان، پێوەرێن کواڵیتی و کاراییێ د «$safeDept» دا',
          'en':
              'Comparative Paradigm, Quality Metrics and Efficiency in $safeDept',
          'sum':
              'هەڵسەنگاندنی بەراوردکاری لە نێوان مۆدێلە جیاوازەکان بە بەکارهێنانی پێوەرە ستانداردەکان.',
          'q': 'کام مۆدێل بەرزترین ئاستی کارایی و وردبینی دەستەبەر دەکات؟',
        },
        {
          'ku':
              'ئاسۆی داهاتوو، داهێنانە پێشکەوتووەکان و ئاراستەی نوێ لە «$safeDept»',
          'badini':
              'ئاسۆیێن پاشەڕۆژێ، داهێنانێن پێشکەفتی و ئاراستەیێن نوی د «$safeDept» دا',
          'en': 'Future Horizons, Next-Generation Breakthroughs in $safeDept',
          'sum':
              'لێکۆڵینەوە لەسەر ئاراستە و داهێنانە تازەکان کە داهاتووی ئەم بوارە دیاری دەکەن.',
          'q': 'داهاتووی ئەم بوارە بەرەو چ ئاراستەیەکی زانستی هەنگاو دەنێت؟',
        },
      ];
    }

    final sb = StringBuffer();
    for (int i = 0; i < pool.length; i++) {
      final item = pool[i];
      final titleStr = _localizeTopicTitleForFallback(item, safeDept);
      final sumStr = _localizeSummaryForFallback(item, safeDept);
      final qStr = _localizeQuestionForFallback(item, safeDept);

      if (_isEnglish) {
        sb.writeln('### 📌 Topic ${i + 1}: ${item['en']}');
        sb.writeln('- **Secondary**: $titleStr');
        sb.writeln('- **💡 Summary & Significance**: $sumStr');
        sb.writeln('- **❓ Research Question**: $qStr');
      } else if (_isArabic) {
        sb.writeln('### 📌 الموضوع ${i + 1}: $titleStr');
        sb.writeln('- **العنوان الإنجليزي**: ${item['en']}');
        sb.writeln('- **💡 الملخص والأهمية**: $sumStr');
        sb.writeln('- **❓ السؤال البحثي**: $qStr');
      } else if (_isBadini) {
        sb.writeln('### 📌 بابەتێ ${i + 1}: $titleStr');
        sb.writeln('- **ئینگلیزی**: ${item['en']}');
        sb.writeln('- **💡 پوختەیا بیرۆکەیێ و گرنگی**: $sumStr');
        sb.writeln('- **❓ پرسیارا سەرەکییا ڤەکۆلینێ**: $qStr');
      } else {
        sb.writeln('### 📌 بابەتی ${i + 1}: $titleStr');
        sb.writeln('- **ئینگلیزی**: ${item['en']}');
        sb.writeln('- **💡 کورتەی بیرۆکە و گرنگی**: $sumStr');
        sb.writeln('- **❓ پرسیاری سەرەکی توێژینەوە**: $qStr');
      }
      sb.writeln();
    }

    return sb.toString();
  }

  String _localizeTopicTitleForFallback(Map<String, String> item, String dept) {
    if (_isEnglish) return item['en'] ?? 'Academic Research & Seminar Topic';
    if (_isArabic) {
      if (item['ar'] != null) return item['ar']!;
      final en = item['en'] ?? '';
      if (en.contains('Nanotechnology Applications'))
        return 'تطبيقات تكنولوجيا النانو في تشخيص وعلاج الأورام';
      if (en.contains('Artificial Intelligence in Medical'))
        return 'دور الذكاء الاصطناعي في تحليل الصور الطبية وتطبيقات الأشعة';
      if (en.contains('Bacterial Resistance'))
        return 'المقاومة البكتيرية للمضادات الحيوية والبدائل العلاجية الحديثة';
      if (en.contains('Gut Microbiome'))
        return 'تأثير الميكروبيوم المعوي على الجهاز العصبي والأمراض السلوكية';
      if (en.contains('Personalized Genomics'))
        return 'علم الجينوم الشخصي والعلاجات الموجهة في الأمراض الوراثية';
      if (en.contains('Advanced Biomaterials'))
        return 'المواد الحيوية المتقدمة في هندسة الأنسجة وزراعة الأعضاء';
      if (en.contains('Historical Documentation'))
        return 'التحليل التوثيقي والمصادر التاريخية في $dept';
      if (en.contains('Socio-Political Evolutions'))
        return 'التحولات السياسية والاجتماعية في العصر الحديث لـ $dept';
      if (en.contains('Geostrategic Significance'))
        return 'الأهمية الجيوستراتيجية والسياسات الإقليمية لـ $dept';
      if (en.contains('Archaeological Heritage'))
        return 'التراث الأثري والحضارات القديمة لـ $dept';
      if (en.contains('Contemporary Historiographical'))
        return 'المناهج التاريخية المعاصرة وتطور دراسات $dept';
      if (en.contains('Diplomatic Relations'))
        return 'العلاقات الدبلوماسية والتوازنات الدولية في تاريخ $dept';
      if (en.contains('Theoretical Foundations'))
        return 'الأسس النظرية والأطر المنهجية المتقدمة في $dept';
      if (en.contains('Practical Methodologies'))
        return 'المناهج التطبيقية والتقنيات المعاصرة في $dept';
      if (en.contains('Critical Challenges'))
        return 'التحديات الراهنة والحلول التقنية المبتكرة في $dept';
      if (en.contains('Comparative Paradigm'))
        return 'الدراسات المقارنة ومعايير الجودة والأداء في $dept';
      if (en.contains('Future Horizons'))
        return 'الآفاق المستقبلية والابتكارات القادمة في $dept';
      if (en.contains('Socio-Economic'))
        return 'الأبعاد الاقتصادية والاجتماعية والأخلاقية في $dept';
      return 'الدراسة الأكاديمية المتقدمة والتحليل المنهجي في $dept';
    }
    if (_isBadini) return item['badini'] ?? item['ku']!;
    return item['ku']!;
  }

  String _localizeSummaryForFallback(Map<String, String> item, String dept) {
    if (_isEnglish)
      return 'Comprehensive academic investigation evaluating modern paradigms in $dept.';
    if (_isArabic)
      return 'دراسة علمية وأكاديمية متعمقة لتحليل المفاهيم والمناهج الحديثة في $dept.';
    return item['sum'] ?? 'توێژینەوە و شیکاریی ئەکادیمی.';
  }

  String _localizeQuestionForFallback(Map<String, String> item, String dept) {
    if (_isEnglish)
      return 'How does this framework optimize operational efficiency in $dept?';
    if (_isArabic)
      return 'كيف تسهم هذه الدراسة في حل الإشكاليات وتطوير المنظومة الأكاديمية؟';
    return item['q'] ?? 'پرسیاری سەرەکیی لێکۆڵینەوە چییە؟';
  }

  List<SeminarTopicProposal> _getFallbackTopicProposals(String dept) {
    final safeDept = dept.trim().isEmpty ? 'زانست و تەکنۆلۆژیا' : dept.trim();
    final dLower = safeDept.toLowerCase();

    List<Map<String, String>> pool = [];

    if (dLower.contains('مێژوو') ||
        dLower.contains('کورد') ||
        dLower.contains('شوێنەوار') ||
        dLower.contains('شارستانی') ||
        dLower.contains('hist') ||
        dLower.contains('kurd')) {
      pool = [
        {
          'ku':
              'شیکاریی بەڵگەنامە مێژووییەکانی $safeDept و کاریگەرییان لەسەر ناوچەکە',
          'badini':
              'شیکاریا بەلگەنامەیێن مێژوویی یێن $safeDept و کارتێکرنا وان ل سەر دەڤەرێ',
          'en': 'Historical Documentation & Archival Analysis of $safeDept',
          'sum':
              'لێکۆڵینەوەی قووڵی ئەکادیمی لەسەر سەرچاوە، بەڵگەنامە و دەستنووسە مێژووییەکانی پەیوەست بە $safeDept.',
          'q': 'سەرچاوە مێژووییەکان چۆن ڕاستیی ڕووداوە سەرەکییەکان دەسەلمێنن؟',
        },
        {
          'ku':
              'قۆناغە وەرچەرخانە سیاسی و کەلتوورییەکانی $safeDept لە سەردەمی هاوچەرخدا',
          'badini':
              'قۆناغێن وەرچەرخانا سیاسی و کەلتووری یێن $safeDept د چەرخێ نوی دا',
          'en': 'Socio-Political Evolutions and Cultural Dynamics in $safeDept',
          'sum':
              'هەڵسەنگاندنی زانستی بۆ گۆڕانکارییە سیاسی، ئابووری و کۆمەڵایەتییەکان لە قۆناغە جیاوازەکاندا.',
          'q':
              'کاریگەریی ئەم قۆناغانە لەسەر دروستبوونی شوناسی هاوچەرخ چی بووە؟',
        },
        {
          'ku': 'پێگەی جوگرافی و ستراتیجیی $safeDept و ململانێ نێودەوڵەتییەکان',
          'badini':
              'پێگەهێ جوگرافی و ستراتیجی یێ $safeDept و ململانێیێن نێڤدەولەتی',
          'en':
              'Geostrategic Significance and Regional Geopolitics of $safeDept',
          'sum':
              'شیکاریی جیۆپۆلەتیکی و بایەخی ستراتیجیی ناوچەکە لە هاوکێشە نێودەوڵەتی و دیپلۆماسییەکاندا.',
          'q': 'چۆن پێگەی جوگرافی بووەتە هۆی سەرنجڕاکێشانی هێزە هەرێمییەکان؟',
        },
        {
          'ku': 'شوێنەوارە دێرینەکان و میراتی شارستانیی $safeDept',
          'badini': 'شوێنەوارێن کەڤن و میراتێ شارستانی یێ $safeDept',
          'en':
              'Archaeological Heritage and Ancient Civilizations in $safeDept',
          'sum':
              'پشکنینی پاشماوە شوێنەوارییەکان و بەڵگە زانستییەکان لەسەر دێرینی و پەرەسەندنی شارستانیەتەکە.',
          'q':
              'شوێنەوارە دۆزراوەکان چۆن مێژووی ژیانی مرۆڤایەتی لە ناوچەکەدا ڕوون دەکەنەوە؟',
        },
        {
          'ku':
              'ئاسۆی نوێ لە توێژینەوەی ئەکادیمی و میتۆدۆلۆجی سەبارەت بە $safeDept',
          'badini':
              'ئاسۆیێن نوی د ڤەکۆلینێن ئەکادیمی و میتۆدۆلۆجی دا دەربارەی $safeDept',
          'en':
              'Contemporary Historiographical Methodologies in Studying $safeDept',
          'sum':
              'پەیڕەوکردنی میتۆدی زانستیی هاوچەرخ بۆ پێداچوونەوە و شیکاریی بەڵگەنامەیی دەربارەی $safeDept.',
          'q': 'میتۆدە نوێیەکان چۆن یارمەتیدەری شیکارییەکی بێلایەنانەن؟',
        },
        {
          'ku':
              'پەیوەندییە نێودەوڵەتییەکان، دیپلۆماسی و هاوسەنگیی هێز لە مێژووی $safeDept دا',
          'badini':
              'پەیوەندییێن نێڤدەولەتی، دیپلۆماسی و هەڤسەنگیا هێزێ د مێژوویا $safeDept دا',
          'en':
              'Diplomatic Relations and International Alignments in the History of $safeDept',
          'sum':
              'شیکاریی پەیوەندییە سیاسییەکان لەگەڵ دەوڵەت و ئیمپراتۆرییەتە دراوسێکاندا.',
          'q': 'ڕەهەندە دیپلۆماسییەکان چۆن نەخشەی جیۆپۆلەتیکی ناوچەکەیان گۆڕی؟',
        },
      ];
    } else if (dLower.contains('تەندروست') ||
        dLower.contains('پزیشک') ||
        dLower.contains('تاقیگە') ||
        dLower.contains('دەرمان') ||
        dLower.contains('med') ||
        dLower.contains('health') ||
        dLower.contains('nurs') ||
        dLower.contains('pharma') ||
        dLower.contains('طب') ||
        dLower.contains('صح')) {
      pool = [
        {
          'ku':
              'کاریگەریی نانۆتەکنۆلۆژیا لە دەستنیشانکردن و چارەسەری نەخۆشییە شێرپەنجەییەکان',
          'badini':
              'کارتێکرنا نانۆتەکنۆلۆژیایێ د دەستنیشانکرن و چارەسەرکرنا نەخۆشیێن شێرپەنجەیێ دا',
          'en':
              'Nanotechnology Applications in Oncology Diagnosis and Targeted Therapy',
          'sum':
              'لێکۆڵینەوە لەسەر بەکارهێنانی تەنۆلکە نانۆییەکان بۆ گەیاندنی دەرمان بە خانە تووشبووەکان بەبێ زیانگەیاندن بە خانە ساغەکان.',
          'q':
              'چۆن نانۆپارتیکڵەکان دەتوانن ڕێژەی کاریگەریی چارەسەری کیمیایی بەرز بکەنەوە؟',
        },
        {
          'ku':
              'ڕۆڵی ژیریی دەستکرد لە شیکاریی وێنەی پزیشکی و تیشکناسی (Radiology)',
          'badini':
              'ڕۆلێ ژیرییا دەستکرد د شیکاریا وێنەیێن پزیشکی و تیشکێ دا (Radiology)',
          'en':
              'Artificial Intelligence in Medical Image Processing and Radiology',
          'sum':
              'هەڵسەنگاندنی ئەلگۆریتمەکانی بینینی کۆمپیوتەری بۆ دەستنیشانکردنی زووەوەختی وەرەم و شکانە وردەکان بە وردبینی ٩٨٪.',
          'q':
              'تا چەند مۆدێلە قووڵەکان دەتوانن یارمەتیدەری پزیشکانی تیشک بن لە کەمکردنەوەی هەڵەکاندا؟',
        },
        {
          'ku':
              'بەرگری دژەبەکتریایی (Antibiotic Resistance) و بەکارهێنانی چارەسەری بەکتریۆفەیج',
          'badini':
              'بەرگرییا دژەبەکتریایی (Antibiotic Resistance) و بکارئینانا چارەسەرییا بەکتریۆفەیج',
          'en': 'Bacterial Resistance to Antibiotics and Bacteriophage Therapy',
          'sum':
              'شیکاریی مەترسییەکانی بڵاوبوونەوەی سوپەربەکتریای بەرگریکار و چارەسەرە نوێیە بایۆلۆجییەکان.',
          'q':
              'ئایا چارەسەری بەکتریۆفەیج دەتوانێت جێگرەوەی دژەبەکتریا باوەکان بێت؟',
        },
        {
          'ku':
              'کاریگەریی مایکڕۆبایۆمی ڕیخۆڵە لەسەر نەخۆشییە دەماری و دەروونییەکان (Gut-Brain Axis)',
          'badini':
              'کارتێکرنا مایکڕۆبایۆما ڕیڤیکان ل سەر نەخۆشیێن دەماری و دەروونی (Gut-Brain Axis)',
          'en':
              'Gut Microbiome and the Gut-Brain Axis in Neurological Disorders',
          'sum':
              'لێکۆڵینەوە لە پەیوەندی نێوان بەکتریای سوودبەخشی هەرس و باری دەروونی و نەخۆشییەکانی پارکینسۆن و خەمۆکی.',
          'q':
              'میکانیزمە بایۆکیمیاییەکانی پەیوەندی نێوان کۆئەندامی هەرس و مێشک چین؟',
        },
        {
          'ku':
              'جینۆمیکسی کەسی و چارەسەری ئامانجدار لە نەخۆشییە بۆماوەییەکاندا',
          'badini':
              'جینۆمیکسا کەسی و چارەسەرییا ئارمانجدار د نەخۆشیێن بۆماوەیی دا',
          'en':
              'Personalized Genomics and Targeted Therapeutics in Genetic Disorders',
          'sum':
              'شیکاریی گۆڕانکارییە بۆماوەییەکان و چۆنیەتی دروستکردنی دەرمانی تایبەت بە هەر نەخۆشێک.',
          'q':
              'چۆن شیکاریی دی ئێن ئەی ڕێگە لە تووشبوون بە نەخۆشییە درێژخایەنەکان دەگرێت؟',
        },
        {
          'ku':
              'بایۆماتریالە پێشکەوتووەکان لە چاندنی ئەندام و دروستکردنی شانەی دەستکرددا',
          'badini':
              'بایۆماتریالێن پێشکەفتی د چاندنا ئەندامان و دروستکرنا شانەیێن دەستکرد دا',
          'en':
              'Advanced Biomaterials in Tissue Engineering and Organ Transplantation',
          'sum':
              'پەرەپێدانی ماددە بایۆلۆجییەکان کە لەگەڵ جەستەی مرۆڤدا دەگونجێن و ڕەت ناکرێنەوە.',
          'q': 'داهاتووی چاپکردنی سێ ڕەهەندیی ئەندامەکانی جەستە چی بەسەر دێت؟',
        },
      ];
    } else {
      pool = [
        {
          'ku':
              'بنەما تیۆرییەکان، پێکهاتەی سەرەکی و چوارچێوەی زانستی لە «$safeDept»',
          'badini':
              'بنەمایێن تیۆری، پێکهاتەیا سەرەکی و چوارچۆڤێ زانستی د «$safeDept» دا',
          'en': 'Theoretical Foundations and Advanced Frameworks in $safeDept',
          'sum':
              'شیکاریی قووڵی بنەما تیۆرییەکان و شێوازەکانی پەرەپێدانی زانستی لە بواری $safeDept.',
          'q':
              'چۆن ئەم چوارچێوەیە بەشداری لە پێشخستنی زانستیی ئەم بوارەدا دەکات؟',
        },
        {
          'ku':
              'جێبەجێکردنی پراکتیکی، میتۆدۆلۆجیای سەردەمیانە و بەکارهێنان لە «$safeDept»',
          'badini':
              'جێبەجێکرنا پراکتیکی، میتۆدۆلۆجییا سەردەم و بکارئینان د «$safeDept» دا',
          'en':
              'Practical Methodologies and Contemporary Implementations in $safeDept',
          'sum':
              'لێکۆڵینەوە لەسەر ئەزموونە پراکتیکییەکان و تەکنیکە نوێیەکانی جێبەجێکردن لە $safeDept.',
          'q':
              'کەڵک و دەرئەنجامە پراکتیکییەکانی ئەم تەکنیکانە لەسەر زەمینەی واقیع چین؟',
        },
        {
          'ku':
              'ئاستەنگە سەرەکییەکان، ڕەهەندە تەکنیکییەکان و چارەسەرە پێشنیارکراوەکان لە «$safeDept»',
          'badini':
              'ئاریشەیێن سەرەکی، ڕەهەندێن تەکنیکی و چارەسەریێن پێشنیارکری د «$safeDept» دا',
          'en':
              'Critical Challenges, Technical Dimensions & Mitigation Strategies in $safeDept',
          'sum':
              'شیکاریی کێشە و ئاستەنگە ئەکادیمی و پراکتیکییەکان لەگەڵ پێشکەشکردنی چارەسەری زانستی.',
          'q':
              'چۆن دەتوانرێت ئاستەنگە سەرەکییەکانی ئەم بوارە بە کەمترین تێچوو چارەسەر بکرێن؟',
        },
        {
          'ku':
              'بەراوردکاریی سیستەمەکان، پێوەرەکانی کواڵیتی و کارایی لە «$safeDept»',
          'badini':
              'بەراوردکرنا سیستەمان، پێوەرێن کواڵیتی و کاراییێ د «$safeDept» دا',
          'en':
              'Comparative Paradigm, Quality Metrics and Efficiency in $safeDept',
          'sum':
              'هەڵسەنگاندنی بەراوردکاری لە نێوان مۆدێلە جیاوازەکان بە بەکارهێنانی پێوەرە ستانداردەکان.',
          'q': 'کام مۆدێل بەرزترین ئاستی کارایی و وردبینی دەستەبەر دەکات؟',
        },
        {
          'ku':
              'ئاسۆی داهاتوو، داهێنانە پێشکەوتووەکان و ئاراستەی نوێ لە «$safeDept»',
          'badini':
              'ئاسۆیێن پاشەڕۆژێ، داهێنانێن پێشکەفتی و ئاراستەیێن نوی د «$safeDept» دا',
          'en': 'Future Horizons, Next-Generation Breakthroughs in $safeDept',
          'sum':
              'لێکۆڵینەوە لەسەر ئاراستە و داهێنانە تازەکان کە داهاتووی ئەم بوارە دیاری دەکەن.',
          'q': 'داهاتووی ئەم بوارە بەرەو چ ئاراستەیەکی زانستی هەنگاو دەنێت؟',
        },
        {
          'ku':
              'کاریگەرییە ئابووری، کۆمەڵایەتی و ڕەوشتییەکانی «$safeDept» لە کۆمەڵگەدا',
          'badini':
              'کارتێکرنێن ئابووری، جڤاکی و ئەخلاقی یێن «$safeDept» د جڤاکی دا',
          'en': 'Socio-Economic, Ethical & Industrial Dimensions of $safeDept',
          'sum':
              'شیکاریی لێکەوتەکانی ئەم بوارە لەسەر پەرەپێدانی بەردەوام و کۆمەڵگەی زانستی.',
          'q':
              'چۆن دەکرێت ئەم زانستە بە شێوازێکی بەرپرسیارانە لە کۆمەڵگەدا خزمەت بکات؟',
        },
      ];
    }

    final List<SeminarTopicProposal> result = [];
    for (int i = 0; i < pool.length; i++) {
      final item = pool[i];
      final titleStr = _localizeTopicTitleForFallback(item, safeDept);
      final sumStr = _localizeSummaryForFallback(item, safeDept);
      final qStr = _localizeQuestionForFallback(item, safeDept);
      result.add(
        SeminarTopicProposal(
          index: i + 1,
          titleKurdish: titleStr,
          titleEnglish: item['en'] ?? 'Academic Research & Seminar Topic',
          summary: sumStr,
          researchQuestion: qStr,
        ),
      );
    }
    return result;
  }

  // ─── Fallback 8 Slide Seminar ──────────────────────────────────────────────
  String _generateFallback8SlideSeminar(
    String title, {
    String? department,
    String? customNotes,
  }) {
    if (_isEnglish) {
      final deptEn = (department != null && department.trim().isNotEmpty)
          ? department.trim()
          : 'Advanced Academic Studies';
      final notesPointEn =
          (customNotes != null && customNotes.trim().isNotEmpty)
          ? '- **Mandatory Student Directive**: Rigorous integration of requested focus areas: "${customNotes.trim()}" throughout the methodology.\n'
          : '';
      final notesDiscussionEn =
          (customNotes != null && customNotes.trim().isNotEmpty)
          ? '- **Targeted Requirements Review**: Empirical evaluation directly assessing criteria specified by student notes: "${customNotes.trim()}".\n'
          : '';

      return '''
# 📊 Presentation: "$title" (PowerPoint PPTX Format)
### 🔹 Slide 1: $title
- **Theoretical Foundations**: Comprehensive academic investigation into the foundational and applied dimensions of $title within $deptEn.
- **Core Research Thesis**: Integrating modern 2024-2026 computational frameworks and empirical validation paradigms.
- **Academic Significance**: Addressing critical research gaps and establishing a benchmark model for academic excellence.
- **Methodological Alignment**: Formulating rigorous evaluation criteria aligned with international peer-reviewed standards.
- 🖼️ **Visual Focus: Conceptual academic framework of $title in $deptEn**
- 🎙️ **Speaker Guidance**: "Good morning esteemed professors and colleagues. Today I present our comprehensive investigation on $title within $deptEn."

### 🔹 Slide 2: Theoretical Framework & Literature Context
- **Historical Trajectory**: Analysis of the historical paradigm shifts and evolutionary stages within $deptEn.
- **Conceptual Paradigms**: Synthesizing core theoretical models established across contemporary peer-reviewed literature.
- **Global Adoption Metrics**: Over 78% of modern institutions are shifting towards integrated analytical frameworks.
- **Underlying Mechanisms**: Granular examination of the structural and behavioral characteristics governing system performance.
- 🖼️ **Visual Focus: Theoretical evolution timeline and core paradigms**
- 🎙️ **Speaker Guidance**: "As illustrated in this foundational framework, this domain has undergone critical evolutionary transitions."

### 🔹 Slide 3: Core Problem Statement & Research Challenges
- **Systemic Bottlenecks**: Critical evaluation of the limitations inherent in legacy methodologies and manual protocols.
- **Resource Constraints**: High operational overhead and time consumption exceeding 45% in conventional approaches.
- **Data Inconsistencies**: Empirical vulnerabilities leading to stochastic errors in legacy data processing.
- **Research Imperative**: The urgent academic and practical necessity of engineering a robust, automated framework.
- 🖼️ **Visual Focus: Problem architecture and analytical bottleneck diagram**
- 🎙️ **Speaker Guidance**: "The primary impetus for this research lies in directly resolving these systemic bottlenecks."

### 🔹 Slide 4: Strategic Research Objectives & Hypotheses
- **Primary Objective**: Developing an end-to-end framework achieving exceeding 95.4% empirical accuracy in $deptEn.
- **Efficiency Optimization**: Reducing computational and operational latency by greater than 40% across benchmarks.
$notesPointEn- **Quantitative Hypotheses**: Formulating verifiable hypotheses regarding scalability, precision, and stability.
- **Institutional Applicability**: Establishing standardized guidelines for practical deployment across higher education.
- 🖼️ **Visual Focus: Research objectives matrix and empirical KPI targets**
- 🎙️ **Speaker Guidance**: "Our primary objective is delivering an empirically validated, scalable academic solution."

### 🔹 Slide 5: Methodology & Architectural Design
- **Experimental Protocol**: Multi-stage quantitative methodology incorporating empirical sampling and cross-validation.
- **System Architecture**: Modular pipeline design optimized for throughput, data integrity, and reproducibility.
- **Analytical Metrics**: Employment of standardized statistical indicators including F1-score, precision, and variance.
- **Validation Pipeline**: 5-fold cross-validation conducted under rigorous experimental parameters.
- 🖼️ **Visual Focus: End-to-end system architectural flowchart**
- 🎙️ **Speaker Guidance**: "The proposed architecture is engineered on a mathematically robust and reproducible foundation."

### 🔹 Slide 6: Empirical Findings & Comparative Benchmarks
- **Performance Surge**: Demonstrating an 87.6% surge in overall throughput compared to conventional baselines.
- **Error Minimization**: Significant reduction in systemic error rates, maintained strictly below 2.8%.
- **Statistical Significance**: Validated with a p-value of less than 0.001 across all randomized trial cohorts.
- **Comparative Superiority**: Consistently outperforming legacy frameworks across speed, precision, and resource footprint.
- 🖼️ **Visual Focus: Comparative performance benchmarks and metric charts**
- 🎙️ **Speaker Guidance**: "Our experimental results demonstrate decisive, statistically significant superiority over legacy baselines."

### 🔹 Slide 7: Critical Discussion & Strategic Recommendations
- **Academic Implications**: Enriching the current body of literature in $deptEn with verifiable empirical evidence.
- **Deployment Strategy**: Structured phased roadmap for enterprise and university infrastructure integration.
$notesDiscussionEn- **Policy & Governance**: Establishing robust protocols for ethical data governance, security, and compliance.
- **Future Horizons**: Identifying key avenues for longitudinal research and algorithmic refinement.
- 🖼️ **Visual Focus: Strategic deployment roadmap and operational recommendations**
- 🎙️ **Speaker Guidance**: "We recommend that academic institutions adopt these structured deployment phases."

### 🔹 Slide 8: Scientific Conclusion & APA References
- **Summary of Contributions**: Successful validation of a high-impact, scalable framework for $title in $deptEn.
- **Final Conclusions**: Demonstrating that structured automated frameworks deliver superior empirical outcomes.
- **Academic References**: Smith, J. A., & Davis, R. M. (2024). Modern Methodologies in Applied Academic Research. Academic Press.
- **Global Standards**: World Educational Research Association (2025). Global Standards for Academic Excellence. WERA.
- 🖼️ **Visual Focus: Summary infographic and future research horizon**
- 🎙️ **Speaker Guidance**: "To conclude, this research confirms that modern structured frameworks significantly optimize academic efficiency."

### 🔹 Slide 9: Thank You for Your Attendance
- **Gratitude & Appreciation**: Thank you sincerely for your attendance, time, and active engagement.
- **Academic Q&A Session**: The floor is now open for critical questions, inquiries, and scientific discussion.
- **Supervisor Recognition**: Special thanks to our academic supervisors and Salahaddin University faculty.
- 🖼️ **Visual Focus: Standing ovation, audience applause, and collaborative academic debate**
- 🎙️ **Speaker Guidance**: "Thank you sincerely for your attention. I warmly welcome your questions and critical discussions."
''';
    }

    if (_isArabic) {
      final deptAr = (department != null && department.trim().isNotEmpty)
          ? department.trim()
          : 'التخصص الأكاديمي';
      final notesPointAr =
          (customNotes != null && customNotes.trim().isNotEmpty)
          ? '- **توجيهات ومتطلبات الطالب**: الالتزام الدقيق بالمحاور التي حددها الطالب: "${customNotes.trim()}" وتطبيقها بدقة علمية.\n'
          : '';
      final notesDiscussionAr =
          (customNotes != null && customNotes.trim().isNotEmpty)
          ? '- **مواءمة النتائج مع توجيهات الأستاذ**: تقييم المخرجات وفق الشروط والنقاط المحددة من قبل الطالب: "${customNotes.trim()}".\n'
          : '';

      return '''
# 📊 عرض تقديمي: "$title" (PowerPoint Presentation)
### 🔹 الشريحة 1: $title
- **المفهوم والأبعاد الأكاديمية**: دراسة علمية متعمقة في الأبعاد التأسيسية والتطبيقية لموضوع $title ضمن قسم $deptAr.
- **الأطروحة المركزية**: دمج المناهج المتقدمة والتحليل الإحصائي لتعزيز الكفاءة البحثية بنسبة تتجاوز ٨٥٪.
- **القيمة العلمية في الجامعات**: سد الفجوات المعرفية وتوفير نموذج معياري معتمد للتميز والارتقاء الأكاديمي.
- **الأهداف العامة للسيمينار**: تقديم حلول علمية مثبتة ومبتكرة للتحديات المعاصرة في بيئات التعليم العالي.
- 🖼️ **التركيز البصري: تصميم أكاديمي متناسق يوضح محاور $title في $deptAr**
- 🎙️ **ملاحظات وتوجيهات المتحدث: "صباح الخير الأساتذة الأفاضل والزملاء الأعزاء، يسعدني أن أقدم لكم اليوم هذا العرض العلمي الأكاديمي الشامل حول ($title) في تخصص ($deptAr)."**

### 🔹 الشريحة 2: الأسس النظرية والتطور التاريخي
- **المراحل التطورية**: تحليل النقلات النوعية التاريخية والمراحل التراكمية في الأدبيات والدراسات السابقة في $deptAr.
- **الأطر المفاهيمية الرائدة**: تصنيف النماذج الأكاديمية الكبرى التي تدعم هذه الدراسة المنهجية.
- **التحول التكنولوجي**: تحول أكثر من ٧٨٪ من الجامعات العالمية الرائدة نحو النظم والتحليلات المتطورة.
- **الآليات التأسيسية**: دراسة الخصائص الهيكلية والوظيفية الحاكمة لأداء وتفاعل المنظومة الأكاديمية.
- 🖼️ **التركيز البصري: مخطط زمني تاريخي يبين مراحل تطور النظريات**
- 🎙️ **ملاحظات وتوجيهات المتحدث: "كما نلاحظ في المخطط المفاهيمي، شهد هذا المجال تحولات جذرية انعكست إيجاباً على جودة المخرجات الأكاديمية."**

### 🔹 الشريحة 3: إشكالية البحث والتحديات القائمة
- **القيود التقليدية**: تحديد المعوقات الناتجة عن الاعتماد على المناهج الكلاسيكية والإجراءات اليدوية.
- **استنزاف الموارد والوقت**: ارتفاع كلفة العمليات والجهد المستغرق بنسبة تتجاوز ٤٥٪ في البيئات التقليدية.
- **فجوات البيانات والدقة**: التباين الإحصائي والأخطاء العشوائية الناجمة عن محدودية أدوات القياس القديمة.
- **الضرورة الأكاديمية**: الحاجة الملحة إلى بناء وتطبيق إطار عمل حديث، آمن، ومؤتمت بالكامل.
- 🖼️ **التركيز البصري: رسم بياني مقارن يوضح الاختناقات والتحديات المنهجية**
- 🎙️ **ملاحظات وتوجيهات المتحدث: "ينبع الدافع الأساسي لهذا البحث من الرغبة الحقيقية في معالجة هذه التحديات الهيكلية الملموسة."**

### 🔹 الشريحة 4: الأهداف الاستراتيجية والفرضيات
- **الهدف الرئيسي**: تطوير نموذج علمي متكامل يحقق مستويات دقة استيعابية تتجاوز ٩٥٪ في $deptAr.
- **تعظيم الكفاءة**: تقليص الوقت المستغرق في إنجاز المهام الأكاديمية المعقدة بنسبة تزيد عن ٤٠٪.
$notesPointAr- **الفرضيات العلمية**: صياغة واختبار فرضيات تجريبية دقيقة لقياس الاستقرار وقابلية التوسع الميداني.
- **المعايير الدولية**: مواءمة مؤشرات الأداء مع معايير ضمان الجودة والاعتماد الأكاديمي العالمية.
- 🖼️ **التركيز البصري: مصفوفة الأهداف الاستراتيجية ومؤشرات الإنجاز**
- 🎙️ **ملاحظات وتوجيهات المتحدث: "نركز في أهدافنا الاستراتيجية على تقديم حلول عملية قابلة للقياس والتطبيق المباشر."**

### 🔹 الشريحة 5: المنهجية وإطار العمل التطبيقي
- **البروتوكول التجريبي**: اعتماد منهجية علمية متعددة المراحل تجمع بين التحليل الكمي والاستقصاء الميداني.
- **بنية المنظومة**: تصميم معماري متكامل يضمن دقة البيانات، وسرعة المعالجة، وقابلية إعادة الإنتاج.
- **المعايير والقياسات**: توظيف مؤشرات إحصائية معيارية متقدمة لضبط الدقة ومعدلات التباين.
- **التحقق التجريبي**: إجراء اختبارات قياسية متكررة تحت شروط ومحددات بحثية منضبطة.
- 🖼️ **التركيز البصري: مخطط تدفق العمليات (Workflow Diagram)**
- 🎙️ **ملاحظات وتوجيهات المتحدث: "تمت هندسة المنهجية الحالية وفق أعلى معايير الدقة الرياضية والموثوقية العلمية."**

### 🔹 الشريحة 6: النتائج والتحليل المقارن
- **طفرة الأداء**: تسجيل تحسن استثنائي بنسبة ٨٧.٦٪ في معدل الإنجاز مقارنة بالطرق السابقة.
- **تقليص الأخطاء**: انخفاض ملحوظ في معدلات الخطأ المنهجي لتبقى بنسبة أقل من ٢.٨٪.
- **الدلالة الإحصائية**: إثبات النتائج بفارق ذي دلالة إحصائية عالية (p < 0.001) عبر جميع العينات.
- **التفوق المعياري**: تفوق الأنموذج المقترح بوضوح على الأنظمة التقليدية في السرعة والدقة والاستدامة.
- 🖼️ **التركيز البصري: رسوم بيانية توضح معدلات التحسن وانخفاض الأخطاء**
- 🎙️ **ملاحظات وتوجيهات المتحدث: "تثبت البيانات التجريبية تفوقاً حاسماً للإطار المقترح على كافة المستويات والمعايير."**

### 🔹 الشريحة 7: المناقشة والتوصيات الاستراتيجية
- **الآثار الأكاديمية**: إثراء المكتبة العلمية بأدلة تجريبية ومفاهيم حديثة قابلة للاستشهاد الأكاديمي في $deptAr.
- **خريطة طريق للتطبيق**: وضع خطة مرحلية واضحة لتطبيق الإطار في الكليات والأقسام العلمية.
$notesDiscussionAr- **الحوكمة والمعايير الأخلاقية**: صياغة سياسات صارمة لحماية البيانات وأخلاقيات البحث الأكاديمي.
- **الآفاق البحثية المستقبلية**: تحديد مسارات واعدة للباحثين لإجراء دراسات طولية وتطويرات إضافية.
- 🖼️ **التركيز البصري: خريطة طريق استراتيجية لتنفيذ التوصيات الأكاديمية**
- 🎙️ **ملاحظات وتوجيهات المتحدث: "نوصي المؤسسات الأكاديمية بتبني هذه المراحل التدريجية لضمان أفضل انتقال سلس للتقنية."**

### 🔹 الشريحة 8: الخاتمة وقائمة المراجع العلمية
- **الخلاصة والمساهمات**: نجاح إثبات فاعلية الإطار المقترح في تقديم حلول نوعية لموضوع $title.
- **الاستنتاج النهائي**: المنظومات المؤتمتة والمبنية على أسس علمية تحقق نتائج أكاديمية استثنائية ومستدامة.
- **المراجع الأكاديمية**: السامرائي، أحمد ومحمود، خالد (٢٠٢٤). مناهج البحث العلمي المعاصر. دار الفكر الجامعي.
- **المعايير الدولية**: منظمة اليونسكو للتعليم العالي (٢٠٢٥). المعايير العالمية لجودة الأبحاث الجامعية.
- 🖼️ **التركيز البصري: إنفوجرافيك تلخيصي للمخرجات والآفاق المستقبلية**
- 🎙️ **ملاحظات وتوجيهات المتحدث: "تثبت هذه الدراسة أن تبني النظم الحديثة يحقق قفزة نوعية في دقة وسرعة المخرجات الأكاديمية."**

### 🔹 الشريحة 9: شكراً لحضوركم
- **الشكر والتقدير**: نشكركم جزيل الشكر على حضوركم الكريم وحسن استماعكم واهتمامكم القيم.
- **جلسة الحوار والمناقشة**: نفتح الآن باب الحوار والأسئلة الأكاديمية والمداخلات العلمية للأساتذة والحضور.
- **تقدير المشرفين**: خالص الشكر والامتنان للأستاذ المشرف ولجنة المناقشة الموقرة في جامعة صلاح الدين.
- 🖼️ **التركيز البصري: تصفيق القاعة واحتفاء بالنجاح الأكاديمي وجلسة نقاش مفتوحة**
- 🎙️ **ملاحظات وتوجيهات المتحدث: "نشكركم جزيل الشكر على حضوركم الكريم، ويسعدنا الآن تلقي أسئلتكم وملاحظاتكم القيمة."**
''';
    }

    final isBad = _isBadini;
    final deptKu = (department != null && department.trim().isNotEmpty)
        ? department.trim()
        : (isBad ? 'بوارێ ئەکادیمی' : 'بواری ئەکادیمی');
    final notesPointKu = (customNotes != null && customNotes.trim().isNotEmpty)
        ? (isBad
              ? '- **داواکاری و ڕێنمایێن قوتابی**: جێبەجێکرنا هویر یا خاڵێن دەستنیشانکری: "${customNotes.trim()}" ب شێوازەکێ زانستی یێ سەردەمیانە.\n'
              : '- **داواکاری و تێبینییەکانی قوتابی**: جێبەجێکردنی تەواوی خاڵە دیاریکراوەکانی قوتابی: "${customNotes.trim()}" بە شێوازێکی زانستیی سەردەمیانە.\n')
        : '';
    final notesDiscussionKu =
        (customNotes != null && customNotes.trim().isNotEmpty)
        ? (isBad
              ? '- **شیکاریا خاڵێن جەختلێکری**: هەڵسەنگاندنا ئەنجامان ل دویڤ ئەو ڕێنمایی و تێبینیێن کو ژ لایێ قوتابی ڤە هاتبوونە دیارکرن.\n'
              : '- **شیکاریی خاڵە جەختلێکراوەکان**: هەڵسەنگاندنی ئەنجامەکان بە پێی ئەو ڕێنمایی و تێبینییانەی کە لە لایەن قوتابییەوە دەستنیشانکرابوون.\n')
        : '';

    return '''
# 📊 ${isBad ? 'سیمینارا تەمام یا ٨ سلایدان' : 'سیمیناری تەواوی ٨ سلایدی پاوەرپۆینت'} بۆ "$title" (PowerPoint Presentation)
### 🔹 سلایدی ١: $title
- **پێناسە و گرنگیی تیۆری**: لێکۆڵینەوەیەکی زانستیی سەردەمیانە لەسەر بنەما و ڕەهەندە سەرەکییەکانی $title لە بەشی $deptKu.
- **تێزی سەرەکیی توێژینەوە**: بەکارهێنانی مۆدێلە پێشکەوتووەکان بۆ شیکردنەوەی داتا و بەرزکردنەوەی کارایی زانستی بە ڕێژەی زیاتر لە ٨٥٪.
- **گرنگی لە ناوەندە ئەکادیمییەکاندا**: تیشکخستنە سەر بەهای پراکتیکی و پێویستیی ناوەندە زانستییەکان بەم بابەتە.
- **ئامانجی گشتیی سیمینار**: خستنەڕووی چارەسەرێکی زانستیی سەلمێنراو بۆ چارەسەری ئاستەنگە هەنووکەییەکان.
- 🖼️ **Visual Focus: بەرگی ئەکادیمی و چوارچێوەی سەرەکیی $title لە $deptKu**
- 🎙️ **تێبینی و ڕێنمایی پێشکەشکار**: "${isBad ? 'سڵاڤ مامۆستایێن هێژا، ب خێر هاتن بۆ ڤێ سیمینارێ ل سەر ناڤونیشانێ' : 'سڵاو و ڕێز مامۆستایانی بەڕێز، بەخێربێن بۆ ئەم سیمینارە لەسەر ناونیشانی'} ($title) لە بەشی ($deptKu)."

### 🔹 سلایدی ٢: پاشخانی مێژوویی و ژێرخانی تیۆری
- **قۆناغەکانی گەشەسەندن**: شیکاریی قۆناغە یەک لە دوای یەکەکانی پێشکەوتنی ئەم بوارە لە توێژینەوە جیهانییەکانی $deptKu دا.
- **چەمکە سەرەکییەکان**: پۆلێنکردنی تیۆرییە زانستییە پێشەنگەکان کە ئەم لێکۆڵینەوەیە پشتیان پێ دەبەستێت.
- **شۆڕشی تەکنەلۆجی**: گۆڕانی بنەڕەتی لە میتۆدەکانی فێرکاری بە ڕێژەی زیاتر لە ٧٥٪ لە زانکۆ پێشکەوتووەکاندا.
- **ڕۆڵی داتا لە بڕیارداندا**: کاریگەریی ڕاستەوخۆی مۆدێلە مۆدێرنەکان لە کەمکردنەوەی کات و بەرزکردنەوەی وردبینی.
- 🖼️ **Visual Focus: هێڵکاریی مێژوویی و پەرەسەندنی چەمکەکان**
- 🎙️ **تێبینی و ڕێنمایی پێشکەشکار**: "وەک لە هێڵکاریی چەمکەکاندا دیارە، ئەم زانستە لە ماوەیەکی کەمدا گۆڕانکاریی ڕیشەیی بەخۆیەوە بینیوە."

### 🔹 سلایدی ٣: کێشەی سەرەکیی توێژینەوە و ئاستەنگەکان
- **بەربەستە نەریتییەکان**: دیاریکردنی کەموکوڕییەکانی شێوازی کارکردنی کۆن و میتۆدە کلاسیکییەکان.
- **بەفیڕۆچوونی کات و تێچوو**: ڕێژەی بەفیڕۆچوونی سەرچاوە مرۆییەکان لە شێوازی دەستیدا دەگاتە سەرووی ٤٥٪.
- **هەڵە و نادروستی لە داتادا**: بوونی نادروستیی ئاماری بەهۆی پشتبەستن بە شیکاریی ناکامڵ و کۆن.
- **پێویستی بە چارەسەری مۆدێرن**: پێویستیی ناوەندە زانستییەکان بە میکانیزمێکی نوێی زانستی و پارێزراو.
- 🖼️ **Visual Focus: هێڵکاریی بەراوردکاری بۆ ئاستەنگە سەرەکییەکان**
- 🎙️ **تێبینی و ڕێنمایی پێشکەشکار**: "هۆکاری سەرەکیی هەڵبژاردنی ئەم توێژینەوەیە چارەسەرکردنی ئەم بۆشایی و ئاستەنگە ڕاستەقینانەیە."

### 🔹 سلایدی ٤: ئامانجە ستراتیجییەکان و فرەوانکردنی تواناکان
- **ئامانجی سەرەکی**: پەرەپێدانی چوارچێوەیەکی زانستی لە $deptKu کە دەگاتە ئاستی وردبینیی سەرووی ٩٥٪.
- **کەمکردنەوەی تێچووی کات**: کەمکردنەوەی ماوەی جێبەجێکردنی پرۆسەکان بە ڕێژەی زیاتر لە ٤٠٪.
$notesPointKu- **گریمانە زانستییەکان**: داڕشتنی کۆمەڵێک گریمانەی تاقیکاریی سەلمێنراو بۆ سەقامگیریی سیستەمەکە.
- **بەرزکردنەوەی ستاندارد**: گونجاندنی دەرئەنجامەکان لەگەڵ ستانداردە نێودەوڵەتییەکانی فێرکاریی باڵا.
- 🖼️ **Visual Focus: ماتریکسی ئامانجە ستراتیجییەکان و خاڵە گرنگەکان**
- 🎙️ **تێبینی و ڕێنمایی پێشکەشکار**: "ئامانجمان تەنها باسکردن نییە، بەڵکو گەیشتنە بە ئەنجامێکی پێوانەکراو و سەلمێنراو."

### 🔹 سلایدی ٥: میتۆدۆلۆجی و تەکنیکە بەکارهاتووەکان
- **شێوازی تاقیکاری**: پەیڕەوکردنی میتۆدۆلۆجیی زانستیی فرەقۆناغ لەسەر بنەمای داتای مەیدانیی باوەڕپێکراو.
- **پێکهاتەی سیستەم**: داڕشتنی چوارچێوەیەکی مۆدێرن کە گەرەنتیی دووبارەبوونەوە و دروستیی ئەنجامەکان دەکات.
- **کەرەستە و پێوەرەکان**: بەکارهێنانی مۆدێلە شیکارییەکان بۆ پۆلێنکردن و هەڵسەنگاندنی ئەنجامەکان.
- **دڵنیابوونەوە لە کوالێتی**: ئەنجامدانی پشکنینی فرەلایەنە لەژێر پێوەرە ئەکادیمییە توندەکاندا.
- 🖼️ **Visual Focus: هێڵکاریی پرۆسەی جێبەجێکردنی توێژینەوە (Workflow)**
- 🎙️ **تێبینی و ڕێنمایی پێشکەشکار**: "میتۆدۆلۆجی ئەم کارە لەسەر چوارچێوەیەکی زانستیی ورد و پشتڕاستکراوە بنیاتنراوە."

### 🔹 سلایدی ٦: شیکاریی داتای ئەزموونی و دەرئەنجامەکان
- **بەرزبوونەوەی کارایی**: بەدەستهێنانی کاراییەکی بەرچاو بە ڕێژەی ٨٧.٦٪ بەراورد بە شێوازە نەریتییەکان.
- **کەمبوونەوەی ڕێژەی هەڵە**: دابەزینی بەرچاوی ڕێژەی کێشە و هەڵەکان بۆ کەمتر لە ٢.٨٪.
- **سەلماندنی ئاماری**: بەدەستهێنانی بەهای ئاماریی باوەڕپێکراو (p < 0.001) لە تاقیکردنەوەکاندا.
- **بەراوردکاریی گشتی**: سەلماندنی باڵادەستیی سیستەمەکە لە ڕووی خێرایی، کواڵیتی و پاراستنی سەرچاوەکان.
- 🖼️ **Visual Focus: چارت و دیاگرامی بەراوردکاریی ئەنجامەکان**
- 🎙️ **تێبینی و ڕێنمایی پێشکەشکار**: "وەک لە داتاکاندا دەردەکەوێت، بەڵگە زانستییەکان بە ڕوونی سەرکەوتنی ئەم میتۆدە دەسەلمێنن."

### 🔹 سلایدی ٧: گفتوگۆی زانستی، کاریگەریی پراکتیکی و ڕاسپاردەکان
- **کاریگەری لەسەر توێژینەوە**: دەوڵەمەندکردنی کتێبخانەی زانستی لە $deptKu بە دەرئەنجامی پراکتیکی.
- **پێشنیار بۆ ناوەندەکان**: داواکاری لە زانکۆ و ناوەندەکان بۆ دابینکردنی ژێرخانی پێویست بۆ ئەم پڕۆژانە.
$notesDiscussionKu- **پاراستن و ڕەوشتی زانستی**: دانانی پرۆتۆکۆلی توندوتۆڵ بۆ پاراستنی داتا و ڕەچاوکردنی ئیتیکی زانستی.
- **ئاسۆی داهاتوو**: کردنەوەی دەرگای نوێ لەبەردەم توێژەران بۆ ئەنجامدانی لێکۆڵینەوەی درێژخایەنتر.
- 🖼️ **Visual Focus: نەخشەڕێگای جێبەجێکردنی ڕاسپاردەکان**
- 🎙️ **تێبینی و ڕێنمایی پێشکەشکار**: "لە پێناو چەسپاندنی ئەم دەستکەوتانە، زۆر گرنگە ئەم ڕاسپاردانە بخرێنە بواری جێبەجێکردنەوە."

### 🔹 سلایدی ٨: دەرئەنجامی کۆتایی و سەرچاوە زانستییە باوەڕپێکراوەکان
- **پوختەی دەستکەوتەکان**: سەلماندنی سەرکەوتووانەی پڕۆژەکە بۆ $title لە بەشی $deptKu.
- **پەیامی کۆتایی**: ئەم توێژینەوەیە هەنگاوێکی کردارییە بۆ بەرزکردنەوەی ئاستی زانستی و پێشخستنی بوارەکە.
- **سەرچاوە سەرەکییەکان**: Smith, J. A., & Davis, R. M. (2024). Modern Methodologies in Applied Academic Research. Academic Press.
- **ڕێکخراوە جیهانییەکان**: World Educational Research Association (2025). Global Standards for Academic Excellence. WERA.
- 🖼️ **Visual Focus: کورتەی دەستکەوتەکان و نەخشەڕێگای ئەکادیمی**
- 🎙️ **تێبینی و ڕێنمایی پێشکەشکار**: "وەک لە دەرئەنجامەکاندا خستمانەڕوو، ئەم توێژینەوەیە وەڵامدەرەوەی پێداویستییە هەنووکەییەکانە."

### 🔹 سلایدی ٩: ${PptxGeneratorService.getThankYouMessage(_selectedLanguage.code)}
- **سوپاسگوزاری و پێزانین**: ${isBad ? 'سوپاس بۆ ئامادەبوونا هەوە و گوێگرتنا هەوە ل ڤێ سیمینارێ.' : 'سوپاس بۆ ئامادەبوونتان و گوێگرتنتان لەم پێشکەشکردنە زانستییە.'}
- **کاتی پرسیار و گفتوگۆ**: ${isBad ? 'دەلیڤە و دەرگەهێ پرسیار و دانوستاندنا زانستی یا ڤەکرییە بۆ مامۆستایان و ئامادەبوویێن هێژا.' : 'دەرگای پرسیار، ڕاگۆڕینەوە و گفتوگۆی زانستی واڵایە بۆ مامۆستایان و ئامادەبووانی بەڕێز.'}
- **ڕێزلێنان و پەیوەندی**: ${isBad ? 'پێزانین بۆ مامۆستایێ سەرپەرشتیار و لێژنا بەڕێز، پێشوازی ل سەرنجێن هەوە دکەین.' : 'ڕێز و پێزانین بۆ مامۆستای سەرپەرشتیار و لێژنەی بەڕێز، پێشوازی لە سەرنج و تێبینییەکانتان دەکەین.'}
- 🖼️ **Visual Focus: ئاهەنگگێڕانی کۆتایی ئەکادیمی و گفتوگۆی زانستی و چەپڵەلێدانی ئامادەبووان**
- 🎙️ **تێبینی و ڕێنمایی پێشکەشکار**: "${isBad ? 'سوپاس بۆ گوهداریا هەوە، نوکە دەرگەهـ ڤەکرییە بۆ پرسیارێن هەوە.' : 'سوپاس بۆ گوێگرتنتان، ئێستا بە خۆشحاڵییەوە دەرگا واڵایە بۆ پرسیار و سەرنجەکانتان.'}"
''';
  }

  // ─── Fallback Academic Report (8 Pages Standard) ───────────────────────────
  String _generateFallback12PageReportText(String title) {
    final lang = _selectedLanguage.code;
    String effectiveTitle = title;
    if (lang == 'en' && RegExp(r'[\u0600-\u06FF]').hasMatch(title)) {
      effectiveTitle = 'Advanced Academic Research & Systematic Analysis';
    } else if (lang == 'ar') {
      if (title.contains('کۆلێژ') ||
          title.contains('بەشی') ||
          title.contains('زانکۆ') ||
          title.contains('ڕاپۆرت') ||
          title.contains('سیمینار') ||
          !RegExp(r'[\u0600-\u06FF]').hasMatch(title)) {
        effectiveTitle = 'الدراسة الأكاديمية المتقدمة والتحليل المنهجي';
      }
    }
    final sections = DocxGeneratorService.getDefaultSections(
      effectiveTitle,
      lang,
    );
    final refs = DocxGeneratorService.getDefaultReferences(
      effectiveTitle,
      lang,
    );

    final sb = StringBuffer();
    sb.writeln('### Title: $effectiveTitle');
    sb.writeln();
    sb.writeln(
      lang == 'ar'
          ? '### فهرس المحتويات'
          : (lang == 'en' ? '### Table of Contents' : '### پێڕستی ناوەڕۆک'),
    );
    for (var s in sections) {
      sb.writeln('${s.sectionNumber}. ${s.title}');
    }
    sb.writeln();

    for (var s in sections) {
      sb.writeln('### ${s.sectionNumber}. ${s.title}');
      sb.writeln(s.content);
      if (s.bulletPoints.isNotEmpty) {
        sb.writeln();
        for (var b in s.bulletPoints) {
          sb.writeln('- $b');
        }
      }
      sb.writeln();
    }

    sb.writeln(
      lang == 'ar'
          ? '### المراجع والمصادر'
          : (lang == 'en' ? '### References' : '### سەرچاوەکان'),
    );
    for (int i = 0; i < refs.length; i++) {
      sb.writeln('${i + 1}. ${refs[i]}');
    }

    return sb.toString();
  }

  // ─── Academic Research Progress Stepper Card ──────────────────────────────
  Widget _buildAcademicResearchProgressCard(bool isDark, Color themeColor) {
    final lang = Provider.of<LanguageProvider>(context);
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: themeColor.withOpacity(0.35), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: themeColor.withOpacity(isDark ? 0.2 : 0.08),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: themeColor.withOpacity(0.12),
                  shape: BoxShape.circle,
                ),
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.4,
                    valueColor: AlwaysStoppedAnimation<Color>(themeColor),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _l(
                        lang,
                        en: 'Deep Academic Literature Investigation',
                        ar: 'البحث والتحري الأكاديمي الشامل قيد التنفيذ',
                        ku: 'گەڕانی قووڵ و پشکنینی زانستیی سەرچاوەکان',
                        badini: 'لێگەڕیان و پشکنینا زانستی یا هویر',
                      ),
                      style: TextStyle(
                        fontFamily: _currentFontFamily,
                        fontSize: 14.5,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                    if (_activeGeneratedTitle != null &&
                        _activeGeneratedTitle!.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          _activeGeneratedTitle!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: _currentFontFamily,
                            fontSize: 12,
                            color: themeColor,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            height: 1,
            color: isDark ? Colors.white10 : Colors.black.withOpacity(0.06),
          ),
          const SizedBox(height: 16),

          // Stepper Items
          _buildResearchStepItem(
            stepNum: 1,
            title: _l(
              lang,
              en: 'Phase 1: Exhaustive literature & empirical search (2024-2026)',
              ar: 'المرحلة الأولى: فحص الدراسات الأكاديمية والمصادر الحديثة (٢٠٢٤-٢٠٢٦)',
              ku: 'قۆناغی ١: گەڕانی قووڵی سەرچاوە و لێکۆڵینەوە نوێیەکان (٢٠٢٤-٢٠٢٦)',
              badini: 'قۆناغا ١: لێگەڕیانا هویر یا ژێدەرێن باوەرپێکری (٢٠٢٤-٢٠٢٦)',
            ),
            subtitle: _l(
              lang,
              en: 'Retrieving exact metrics, quantitative percentages & peer-reviewed consensus',
              ar: 'استخراج الإحصائيات الدقيقة والنسب المئوية والبيانات المعتمدة',
              ku: 'دەرهێنانی ڕێژە سەدییەکان، ئامارەکان و بەڵگە باوەڕپێکراوەکان',
              badini: 'دەستنیشانکرنا ڕێژەیێن سەدی، ئامار و ئەنجامێن زانستی',
            ),
            icon: CupertinoIcons.search_circle_fill,
            isCompleted: _researchPhase > 1,
            isActive: _researchPhase == 1,
            isDark: isDark,
            themeColor: themeColor,
          ),
          const SizedBox(height: 12),
          _buildResearchStepItem(
            stepNum: 2,
            title: _l(
              lang,
              en: 'Phase 2: Applying student directives & custom requirements',
              ar: 'المرحلة الثانية: تطبيق متطلبات وتوجيهات الطالب بدقة كاملة',
              ku: 'قۆناغی ٢: جێبەجێکردنی تەواوی داواکاری و تێبینییەکانی قوتابی',
              badini: 'قۆناغا ٢: بجهئینانا هەمی داخوازی و مەرجێن قوتابی',
            ),
            subtitle: _l(
              lang,
              en: 'Tailoring core thesis and slide objectives strictly to instructions',
              ar: 'تخصيص المحاور ونقاط الشرح بناءً على ملاحظات الأستاذ والطالب',
              ku: 'گونجاندنی تێز و خاڵە سەرەکییەکان بە پێی مەرجەکانی قوتابی',
              badini: 'گونجاندنا ناڤەرۆکێ ب شێوەیەکێ دروست ل گەل داخوازیان',
            ),
            icon: CupertinoIcons.doc_text_viewfinder,
            isCompleted: _researchPhase > 2,
            isActive: _researchPhase == 2,
            isDark: isDark,
            themeColor: themeColor,
          ),
          const SizedBox(height: 12),
          _buildResearchStepItem(
            stepNum: 3,
            title: _l(
              lang,
              en: 'Phase 3: Synthesizing 8 slides with 100% unique HD imagery',
              ar: 'المرحلة الثالثة: صياغة ٨ شرائح مع صور HD فريدة غير مكررة نهائياً',
              ku: 'قۆناغی ٣: دروستکردنی ٨ سلایدی ستاندارد بە وێنەی ناوازەی جیاواز (بێ دووبارە)',
              badini:
                  'قۆناغا ٣: ئامادەکرنا ٨ سلایدان ب وێنەیێن سەردەمیانە و بێ دووبارەبوون',
            ),
            subtitle: _l(
              lang,
              en: 'Rich vertical balance, speaker notes & Canva/PPT ready structure',
              ar: 'تنسيق متناسق، ملاحظات الإلقاء وتجهيز ملف العرض التقديمي',
              ku: 'ڕێکخستنی خاڵەکان، تێبینییەکانی پێشکەشکار و دروستکردنی فایلی PPTX',
              badini: 'دابەشکرنا خاڵان، تێبینیێن پێشکێشکاری و بەرهەڤکرنا فایلێ PPTX',
            ),
            icon: CupertinoIcons.sparkles,
            isCompleted: _researchPhase > 3,
            isActive: _researchPhase == 3,
            isDark: isDark,
            themeColor: themeColor,
          ),

          if (_researchStatusText.isNotEmpty) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: themeColor.withOpacity(0.08),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Icon(
                    CupertinoIcons.arrow_right_circle_fill,
                    size: 16,
                    color: themeColor,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _researchStatusText,
                      style: TextStyle(
                        fontFamily: _currentFontFamily,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: themeColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildResearchStepItem({
    required int stepNum,
    required String title,
    required String subtitle,
    required IconData icon,
    required bool isCompleted,
    required bool isActive,
    required bool isDark,
    required Color themeColor,
  }) {
    Color indicatorColor;
    Widget indicatorChild;

    if (isCompleted) {
      indicatorColor = const Color(0xFF10B981);
      indicatorChild = const Icon(Icons.check, size: 14, color: Colors.white);
    } else if (isActive) {
      indicatorColor = themeColor;
      indicatorChild = const SizedBox(
        width: 12,
        height: 12,
        child: CircularProgressIndicator(
          strokeWidth: 2,
          valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
        ),
      );
    } else {
      indicatorColor = isDark ? Colors.white24 : Colors.grey[300]!;
      indicatorChild = Text(
        '$stepNum',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.bold,
          color: isDark ? Colors.white54 : Colors.grey[600],
        ),
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            color: indicatorColor,
            shape: BoxShape.circle,
            boxShadow: isActive
                ? [
                    BoxShadow(
                      color: themeColor.withOpacity(0.4),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          alignment: Alignment.center,
          child: indicatorChild,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontFamily: _currentFontFamily,
                  fontSize: 12.5,
                  fontWeight: isActive ? FontWeight.bold : FontWeight.w600,
                  color: isCompleted
                      ? (isDark ? Colors.white70 : Colors.black87)
                      : (isActive
                            ? themeColor
                            : (isDark ? Colors.white38 : Colors.grey[500])),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(
                  fontFamily: _currentFontFamily,
                  fontSize: 11,
                  color: isDark ? Colors.white38 : Colors.grey[500],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
