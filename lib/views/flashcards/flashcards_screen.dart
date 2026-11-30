import 'dart:math';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/flashcard_model.dart';
import '../../services/ai_service.dart';
import '../../services/database_service.dart';
import '../../services/language_provider.dart';
import '../../theme.dart';
import 'qr_share_sheet.dart';
import '../../widgets/ad_banner_widget.dart';

class FlashcardsScreen extends StatefulWidget {
  const FlashcardsScreen({super.key});

  @override
  State<FlashcardsScreen> createState() => _FlashcardsScreenState();
}

class _FlashcardsScreenState extends State<FlashcardsScreen> {
  final TextEditingController _topicController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  bool _isGenerating = false;
  int _currentIndex = 0;
  final Set<int> _learnedCardIndices = {};
  List<FlashcardModel> _localCards = [];

  String _l(
    LanguageProvider lang, {
    required String en,
    required String ar,
    required String ku,
  }) => lang.isEnglish ? en : (lang.isArabic ? ar : ku);

  List<Map<String, String>> _quickTopics(LanguageProvider lang) => [
    {
      'title': _l(
        lang,
        en: 'Computer Networks',
        ar: 'شبكات الحاسوب',
        ku: 'تۆڕەکانی کۆمپیوتەر',
      ),
      'icon': '🌐',
    },
    {
      'title': _l(
        lang,
        en: 'Operating Systems',
        ar: 'أنظمة التشغيل',
        ku: 'سیستەمی کارپێکردن',
      ),
      'icon': '💻',
    },
    {
      'title': _l(
        lang,
        en: 'Math & Calculus',
        ar: 'الرياضيات والتفاضل والتكامل',
        ku: 'ماتماتیک و کالکولەس',
      ),
      'icon': '🧮',
    },
    {
      'title': _l(
        lang,
        en: 'Artificial Intelligence (AI)',
        ar: 'الذكاء الاصطناعي AI',
        ku: 'ژیرەیی دەستکرد AI',
      ),
      'icon': '🤖',
    },
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final db = Provider.of<DatabaseService>(context, listen: false);
      if (db.flashcards.isNotEmpty && mounted) {
        setState(() {
          _localCards = List.from(db.flashcards);
        });
      }
    });
  }

  @override
  void dispose() {
    _topicController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _generateCards([String? predefinedTopic]) async {
    // Dismiss keyboard immediately so user can see generated cards
    FocusScope.of(context).unfocus();

    final topic = predefinedTopic ?? _topicController.text.trim();
    if (topic.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            Provider.of<LanguageProvider>(
              context,
              listen: false,
            ).translate('snackbar_enter_topic'),
            style: const TextStyle(fontFamily: 'DroidKufi'),
          ),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    if (predefinedTopic != null) {
      _topicController.text = predefinedTopic;
    }

    setState(() {
      _isGenerating = true;
    });

    final aiService = Provider.of<AiService>(context, listen: false);
    final dbService = Provider.of<DatabaseService>(context, listen: false);
    final langProvider = Provider.of<LanguageProvider>(context, listen: false);

    try {
      var cards = await aiService.generateFlashcards(topic);
      if (cards.isEmpty) {
        cards = _generateFallbackCards(topic, langProvider);
      }
      setState(() {
        _localCards = cards;
        _isGenerating = false;
        _currentIndex = 0;
        _learnedCardIndices.clear();
      });

      // Update database asynchronously without blocking
      dbService.clearFlashcards().then((_) {
        for (var card in cards) {
          dbService.addFlashcard(card);
        }
      });

      // Smoothly scroll down to make the flashcards visible
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollController.hasClients) {
          _scrollController.animateTo(
            180.0,
            duration: const Duration(milliseconds: 350),
            curve: Curves.easeOut,
          );
        }
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _l(
                langProvider,
                en: '✅ ${cards.length} flashcards generated successfully!',
                ar: '✅ تم إنشاء ${cards.length} بطاقة تعليمية بنجاح!',
                ku: '✅ ${cards.length} فلاشکارد بە سەرکەوتوویی دروستکران!',
              ),
            ),
            backgroundColor: const Color(0xFF10B981),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      final fallbackCards = _generateFallbackCards(topic, langProvider);
      setState(() {
        _localCards = fallbackCards;
        _isGenerating = false;
        _currentIndex = 0;
        _learnedCardIndices.clear();
      });

      dbService.clearFlashcards().then((_) {
        for (var card in fallbackCards) {
          dbService.addFlashcard(card);
        }
      });

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollController.hasClients) {
          _scrollController.animateTo(
            180.0,
            duration: const Duration(milliseconds: 350),
            curve: Curves.easeOut,
          );
        }
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _l(
                langProvider,
                en: '✅ ${fallbackCards.length} flashcards prepared successfully!',
                ar: '✅ تم تجهيز ${fallbackCards.length} بطاقة تعليمية بنجاح!',
                ku: '✅ ${fallbackCards.length} فلاشکارد بە سەرکەوتوویی ئامادەکران!',
              ),
            ),
            backgroundColor: const Color(0xFF10B981),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    }
  }

  List<FlashcardModel> _generateFallbackCards(
    String topic,
    LanguageProvider lang,
  ) {
    return [
      FlashcardModel(
        id: 'fc_1_${DateTime.now().millisecondsSinceEpoch}',
        front: _l(
          lang,
          en: 'What is the core concept of $topic?',
          ar: 'ما هو المفهوم الأساسي لموضوع ($topic)؟',
          ku: 'چەمکی بنەڕەتی بابەتەکە ($topic) چییە؟',
        ),
        back: _l(
          lang,
          en: 'The general definition of $topic covers the core scientific rules and concepts used to analyze and understand this field.',
          ar: 'التعريف العام لـ ($topic) يشمل مجموعة القواعد والمفاهيم العلمية المستخدمة في تحليل وفهم هذا المجال.',
          ku: 'پێناسەی گشتی ($topic) بریتییە لە کۆمەڵە یاسا و چەمکە زانستییەکان کە بۆ شیکارکردن و تێگەیشتن لە بابەتەکە بەکاردێن.',
        ),
      ),
      FlashcardModel(
        id: 'fc_2_${DateTime.now().millisecondsSinceEpoch}',
        front: _l(
          lang,
          en: 'What is the main scientific goal of $topic?',
          ar: 'ما هو الهدف العلمي الأهم لـ ($topic)؟',
          ku: 'گرنگترین ئامانجی ($topic) لە بواری زانستیدا چییە؟',
        ),
        back: _l(
          lang,
          en: 'Improving efficiency, reducing human error, and achieving accurate, comprehensive scientific outcomes.',
          ar: 'تحسين السرعة وتقليل الأخطاء البشرية والوصول إلى نتائج علمية دقيقة وشاملة.',
          ku: 'باشترکردنی خێرایی، کەمکردنەوەی هەڵە مرۆییەکان، و گەیشتن بە ئەنجامی تێروتەسەلی زانستی.',
        ),
      ),
      FlashcardModel(
        id: 'fc_3_${DateTime.now().millisecondsSinceEpoch}',
        front: _l(
          lang,
          en: 'How is data analyzed in $topic?',
          ar: 'كيف يتم تحليل البيانات في ($topic)؟',
          ku: 'چۆن داتاکانی ($topic) شی دەکرێنەوە؟',
        ),
        back: _l(
          lang,
          en: 'By applying mathematical models, standard formulas, and statistical tools throughout the learning process.',
          ar: 'باستخدام النماذج الرياضية والصيغ القياسية والأدوات الإحصائية في عملية التعلم.',
          ku: 'بە بەکارهێنانی مۆدێلی بیرکاری، فۆرمولە ستانداردەکان، و ئامرازە ئامارییەکان لە پرۆسەی فێربووندا.',
        ),
      ),
      FlashcardModel(
        id: 'fc_4_${DateTime.now().millisecondsSinceEpoch}',
        front: _l(
          lang,
          en: 'What is the role of AI in $topic?',
          ar: 'ما هو دور الذكاء الاصطناعي (AI) في ($topic)؟',
          ku: 'ڕۆڵی زیرەکی دەستکرد (AI) لە ($topic) چییە؟',
        ),
        back: _l(
          lang,
          en: 'Automating repetitive workflows, generating intelligent predictions, and supporting academic learning.',
          ar: 'أتمتة العمليات المتكررة، وإنشاء تنبؤات ذكية، وتسهيل التعلم الأكاديمي.',
          ku: 'ئۆتۆماتیکردنی پرۆسە دووبارەبووەکان، دروستکردنی پێشبینی زیرەکانە، و ئاسانکاری فێربوونی ئەکادیمی.',
        ),
      ),
    ];
  }

  void _shuffleDeck(List<FlashcardModel> cards) {
    if (cards.length <= 1) return;
    final langProvider = Provider.of<LanguageProvider>(context, listen: false);
    setState(() {
      cards.shuffle(Random());
      _localCards = List.from(cards);
      _currentIndex = 0;
      _learnedCardIndices.clear();
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          _l(
            langProvider,
            en: '🎲 Cards shuffled!',
            ar: '🎲 تم خلط البطاقات!',
            ku: '🎲 کارتەکان تێکەڵکرانەوە!',
          ),
        ),
        duration: const Duration(seconds: 1),
        backgroundColor: ZankoColors.primary,
      ),
    );
  }

  void _showAddCardModal(BuildContext context) {
    final frontCtrl = TextEditingController();
    final backCtrl = TextEditingController();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final dbService = Provider.of<DatabaseService>(context, listen: false);
    final langProvider = Provider.of<LanguageProvider>(context, listen: false);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: isDark ? ZankoColors.darkCard : Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    _l(
                      langProvider,
                      en: '➕ Add New Flashcard',
                      ar: '➕ إضافة بطاقة تعليمية جديدة',
                      ku: '➕ زیادکردنی فلاشکاردی نوێ',
                    ),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(CupertinoIcons.xmark_circle_fill),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: frontCtrl,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: _l(
                    langProvider,
                    en: 'Front (Question or term)',
                    ar: 'الوجه الأمامي (سؤال أو مصطلح)',
                    ku: 'ڕووی پێشەوە (پرسیار یان دەستەواژە)',
                  ),
                  hintText: _l(
                    langProvider,
                    en: 'e.g. What is a database?',
                    ar: 'مثال: ما هو مفهوم قاعدة البيانات؟',
                    ku: 'نموونە: چەمکی داتابەیس چییە؟',
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: backCtrl,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: _l(
                    langProvider,
                    en: 'Back (Answer or explanation)',
                    ar: 'الوجه الخلفي (إجابة أو شرح)',
                    ku: 'ڕووی دواوە (وەڵام یان شیکار)',
                  ),
                  hintText: _l(
                    langProvider,
                    en: 'e.g. An organized collection of structured data...',
                    ar: 'مثال: هي مجموعة منظمة من البيانات...',
                    ku: 'نموونە: بریتییە لە کۆمەڵە زانیارییەکی ڕێکخراو...',
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: ZankoColors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: () {
                  final f = frontCtrl.text.trim();
                  final b = backCtrl.text.trim();
                  if (f.isEmpty || b.isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          _l(
                            langProvider,
                            en: 'Please fill in both sides of the flashcard (front and back)',
                            ar: 'يرجى ملء وجهي البطاقة (السؤال والإجابة)',
                            ku: 'تکایە هەردوو ڕووی فلاشکاردەکە بنووسە (پرسیار و وەڵام)',
                          ),
                        ),
                        backgroundColor: Colors.orange,
                        duration: const Duration(seconds: 2),
                      ),
                    );
                    return;
                  }
                  Navigator.pop(ctx);
                  FocusScope.of(context).unfocus();

                  final newCard = FlashcardModel(
                    id: 'fc_${DateTime.now().millisecondsSinceEpoch}',
                    front: f,
                    back: b,
                  );

                  dbService.addFlashcard(newCard);
                  setState(() {
                    _localCards.insert(0, newCard);
                    _currentIndex = 0;
                  });

                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (_scrollController.hasClients) {
                      _scrollController.animateTo(
                        180.0,
                        duration: const Duration(milliseconds: 300),
                        curve: Curves.easeOut,
                      );
                    }
                  });

                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          _l(
                            langProvider,
                            en: '✅ Flashcard saved successfully!',
                            ar: '✅ تم حفظ البطاقة التعليمية بنجاح!',
                            ku: '✅ فلاشکاردەکە بە سەرکەوتوویی پاشەکەوت کرا!',
                          ),
                        ),
                        backgroundColor: const Color(0xFF10B981),
                        duration: const Duration(seconds: 2),
                      ),
                    );
                  }
                },
                child: Text(
                  _l(langProvider, en: 'Save', ar: 'حفظ', ku: 'پاشەکەوتکردن'),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              const SizedBox(height: 10),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final langProvider = Provider.of<LanguageProvider>(context);
    String t(String key) => langProvider.translate(key);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final dbService = Provider.of<DatabaseService>(context);

    final dbCards = dbService.flashcards;
    final cards = _localCards.isNotEmpty ? _localCards : dbCards;
    final quickTopics = _quickTopics(langProvider);

    return Directionality(
      textDirection: langProvider.textDirection,
      child: Scaffold(
        backgroundColor: isDark
            ? ZankoColors.darkBackground
            : ZankoColors.background,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          title: Text(
            t('flashcards_title'),
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: isDark ? Colors.white : ZankoColors.textPrimary,
            ),
          ),
          centerTitle: true,
          actions: [
            IconButton(
              icon: Icon(
                CupertinoIcons.plus_circle_fill,
                color: ZankoColors.primary,
              ),
              tooltip: _l(
                langProvider,
                en: 'Add Flashcard',
                ar: 'إضافة بطاقة',
                ku: 'زیادکردنی فلاشکارد',
              ),
              onPressed: () => _showAddCardModal(context),
            ),
            IconButton(
              icon: Icon(
                CupertinoIcons.qrcode_viewfinder,
                color: ZankoColors.primary,
              ),
              tooltip: t('scan_qr_deck'),
              onPressed: () async {
                final success = await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const QrScannerView(),
                  ),
                );
                if (success == true) {
                  setState(() {
                    _currentIndex = 0;
                    _learnedCardIndices.clear();
                  });
                }
              },
            ),
            if (cards.isNotEmpty)
              IconButton(
                icon: Icon(CupertinoIcons.qrcode, color: ZankoColors.primary),
                tooltip: t('share_qr_deck'),
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => QrShareSheet(deck: cards),
                    ),
                  );
                },
              ),
          ],
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            controller: _scrollController,
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Ad Banner for Flashcards
                const AdBannerWidget(screenName: 'flashcards'),

                // Quick Topic Suggestions Chips
                SizedBox(
                  height: 38,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: quickTopics.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (context, index) {
                      final item = quickTopics[index];
                      return GestureDetector(
                        onTap: () => _generateCards(item['title']),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: isDark ? ZankoColors.darkCard : Colors.white,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: ZankoColors.primary.withValues(
                                alpha: 0.25,
                              ),
                            ),
                          ),
                          child: Row(
                            children: [
                              Text(
                                item['icon']!,
                                style: const TextStyle(fontSize: 13),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                item['title']!,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: isDark
                                      ? Colors.white
                                      : ZankoColors.textPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),

                const SizedBox(height: 16),

                // Generator Input Card
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: isDark ? ZankoColors.darkCard : Colors.white,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: isDark
                          ? Colors.white12
                          : ZankoColors.primary.withValues(alpha: 0.15),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(
                          alpha: isDark ? 0.2 : 0.04,
                        ),
                        blurRadius: 16,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextField(
                        controller: _topicController,
                        maxLines: 2,
                        style: TextStyle(
                          fontSize: 14,
                          color: isDark
                              ? Colors.white
                              : ZankoColors.textPrimary,
                        ),
                        decoration: InputDecoration(
                          hintText: _l(
                            langProvider,
                            en: 'Enter a topic or paste text here...',
                            ar: 'اكتب موضوعاً أو الصق نصاً هنا...',
                            ku: 'بابەتێک بنووسە یان دەقێک لێرە دابنێ...',
                          ),
                          hintStyle: TextStyle(
                            fontSize: 13,
                            color: isDark
                                ? Colors.grey[400]
                                : ZankoColors.textSecondary,
                          ),
                          filled: true,
                          fillColor: isDark
                              ? ZankoColors.darkBackground
                              : const Color(0xFFF8FAFC),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide.none,
                          ),
                          contentPadding: const EdgeInsets.all(14),
                        ),
                      ),
                      const SizedBox(height: 12),
                      _isGenerating
                          ? Container(
                              height: 48,
                              alignment: Alignment.center,
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.5,
                                      color: ZankoColors.primary,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Text(
                                    _l(
                                      langProvider,
                                      en: 'AI is generating flashcards...',
                                      ar: 'الذكاء الاصطناعي ينشئ البطاقات...',
                                      ku: 'زیرەکی دەستکرد لە حاڵەتی دروستکردنی فلاشکاردایە...',
                                    ),
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            )
                          : Container(
                              height: 48,
                              decoration: BoxDecoration(
                                color: const Color(0xFF6C5CE7),
                                borderRadius: BorderRadius.circular(16),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(
                                      0xFF6C5CE7,
                                    ).withValues(alpha: 0.35),
                                    blurRadius: 10,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: ElevatedButton.icon(
                                onPressed: () => _generateCards(),
                                icon: const Icon(
                                  CupertinoIcons.sparkles,
                                  color: Colors.white,
                                  size: 18,
                                ),
                                label: Text(
                                  t('flashcards_generate_btn'),
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                  ),
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.transparent,
                                  shadowColor: Colors.transparent,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                ),
                              ),
                            ),
                    ],
                  ),
                ),

                const SizedBox(height: 24),

                if (cards.isEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      vertical: 40,
                      horizontal: 20,
                    ),
                    alignment: Alignment.center,
                    child: Column(
                      children: [
                        Icon(
                          CupertinoIcons.layers,
                          size: 54,
                          color: ZankoColors.primary.withValues(alpha: 0.5),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          t('flashcards_empty_state'),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: isDark
                                ? Colors.grey[400]
                                : ZankoColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 18),
                        ElevatedButton.icon(
                          onPressed: () => _showAddCardModal(context),
                          icon: const Icon(
                            CupertinoIcons.plus_circle_fill,
                            size: 18,
                            color: Colors.white,
                          ),
                          label: Text(
                            _l(
                              langProvider,
                              en: 'Create a flashcard manually',
                              ar: 'أنشئ بطاقة تعليمية يدوياً',
                              ku: 'فلاشکاردێک بە دەستی خۆت بنووسە',
                            ),
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: ZankoColors.primary,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                else ...[
                  // Progress & Action Bar
                  Row(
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
                              color: ZankoColors.primary.withValues(
                                alpha: 0.12,
                              ),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              _l(
                                langProvider,
                                en: 'Card ${_currentIndex + 1} of ${cards.length}',
                                ar: 'بطاقة ${_currentIndex + 1} من ${cards.length}',
                                ku: 'کارتی ${_currentIndex + 1} لە ${cards.length}',
                              ),
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: ZankoColors.primary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (_learnedCardIndices.contains(_currentIndex))
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(
                                  0xFF10B981,
                                ).withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    CupertinoIcons.checkmark_seal_fill,
                                    size: 13,
                                    color: Color(0xFF10B981),
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    _l(
                                      langProvider,
                                      en: 'Learned',
                                      ar: 'تم تعلّمها',
                                      ku: 'زانراوە',
                                    ),
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF10B981),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                      IconButton(
                        icon: Icon(
                          CupertinoIcons.shuffle,
                          color: ZankoColors.primary,
                          size: 20,
                        ),
                        tooltip: _l(
                          langProvider,
                          en: 'Shuffle',
                          ar: 'خلط',
                          ku: 'تێکەڵکردن',
                        ),
                        onPressed: () => _shuffleDeck(cards),
                      ),
                    ],
                  ),

                  const SizedBox(height: 12),

                  // 3D Flip Card Container
                  Center(
                    child: FlipCardWidget(
                      key: ValueKey(
                        '${cards[_currentIndex].id}_$_currentIndex',
                      ),
                      front: _buildCardFace(
                        context,
                        content: cards[_currentIndex].front,
                        title: _l(
                          langProvider,
                          en: 'Front • Question',
                          ar: 'الأمام • السؤال',
                          ku: 'پێشەوە • پرسیار',
                        ),
                        badgeIcon: CupertinoIcons.question_circle_fill,
                        gradientColors: isDark
                            ? [
                                const Color(0xFF0F172A),
                                ZankoColors.darkCardSecondary,
                              ]
                            : [Colors.white, const Color(0xFFF8FAFC)],
                        borderColor: ZankoColors.primary,
                        textColor: isDark
                            ? Colors.white
                            : ZankoColors.textPrimary,
                        tip: _l(
                          langProvider,
                          en: 'Tap to flip card 🔄',
                          ar: 'اضغط لقلب البطاقة 🔄',
                          ku: 'کلیک بکە بۆ گۆڕینی لای کارتەکە 🔄',
                        ),
                      ),
                      back: _buildCardFace(
                        context,
                        content: cards[_currentIndex].back,
                        title: _l(
                          langProvider,
                          en: 'Back • Answer & Explanation',
                          ar: 'الخلف • الإجابة والشرح',
                          ku: 'دواوە • وەڵام و شیکاری',
                        ),
                        badgeIcon: CupertinoIcons.lightbulb_fill,
                        gradientColors: isDark
                            ? [const Color(0xFF064E3B), const Color(0xFF047857)]
                            : [
                                const Color(0xFFECFDF5),
                                const Color(0xD1D1FADF),
                              ],
                        borderColor: const Color(0xFF10B981),
                        textColor: isDark
                            ? Colors.white
                            : const Color(0xFF064E3B),
                        tip: _l(
                          langProvider,
                          en: 'Tap to flip card 🔄',
                          ar: 'اضغط لقلب البطاقة 🔄',
                          ku: 'کلیک بکە بۆ گۆڕینی لای کارتەکە 🔄',
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 20),

                  // Bottom Controls Navigation & Marking
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      // Prev Button
                      GestureDetector(
                        onTap: _currentIndex > 0
                            ? () {
                                setState(() {
                                  _currentIndex--;
                                });
                              }
                            : null,
                        child: Container(
                          width: 46,
                          height: 46,
                          decoration: BoxDecoration(
                            color: _currentIndex > 0
                                ? (isDark ? ZankoColors.darkCard : Colors.white)
                                : (isDark ? Colors.white10 : Colors.grey[200]),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: _currentIndex > 0
                                  ? ZankoColors.primary.withValues(alpha: 0.3)
                                  : Colors.transparent,
                            ),
                          ),
                          child: Icon(
                            CupertinoIcons.chevron_left,
                            color: _currentIndex > 0
                                ? (isDark
                                      ? Colors.white
                                      : ZankoColors.textPrimary)
                                : Colors.grey,
                            size: 20,
                          ),
                        ),
                      ),

                      // Mark as Learned Toggle Button
                      GestureDetector(
                        onTap: () {
                          setState(() {
                            if (_learnedCardIndices.contains(_currentIndex)) {
                              _learnedCardIndices.remove(_currentIndex);
                            } else {
                              _learnedCardIndices.add(_currentIndex);
                            }
                          });
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: _learnedCardIndices.contains(_currentIndex)
                                ? const Color(0xFF10B981)
                                : ZankoColors.primary.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                _learnedCardIndices.contains(_currentIndex)
                                    ? CupertinoIcons.checkmark_alt_circle_fill
                                    : CupertinoIcons.checkmark_alt_circle,
                                color:
                                    _learnedCardIndices.contains(_currentIndex)
                                    ? Colors.white
                                    : ZankoColors.primary,
                                size: 18,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                _learnedCardIndices.contains(_currentIndex)
                                    ? _l(
                                        langProvider,
                                        en: 'Learned ✅',
                                        ar: 'تعلّمتها ✅',
                                        ku: 'فێربووم ✅',
                                      )
                                    : _l(
                                        langProvider,
                                        en: 'Mark as Learned',
                                        ar: 'تحديد كمُتعلّمة',
                                        ku: 'نیشانکردن بە فێربوو',
                                      ),
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                  color:
                                      _learnedCardIndices.contains(
                                        _currentIndex,
                                      )
                                      ? Colors.white
                                      : ZankoColors.primary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      // Next Button
                      GestureDetector(
                        onTap: _currentIndex < cards.length - 1
                            ? () {
                                setState(() {
                                  _currentIndex++;
                                });
                              }
                            : null,
                        child: Container(
                          width: 46,
                          height: 46,
                          decoration: BoxDecoration(
                            color: _currentIndex < cards.length - 1
                                ? (isDark ? ZankoColors.darkCard : Colors.white)
                                : (isDark ? Colors.white10 : Colors.grey[200]),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: _currentIndex < cards.length - 1
                                  ? ZankoColors.primary.withValues(alpha: 0.3)
                                  : Colors.transparent,
                            ),
                          ),
                          child: Icon(
                            CupertinoIcons.chevron_right,
                            color: _currentIndex < cards.length - 1
                                ? (isDark
                                      ? Colors.white
                                      : ZankoColors.textPrimary)
                                : Colors.grey,
                            size: 20,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCardFace(
    BuildContext context, {
    required String content,
    required String title,
    required IconData badgeIcon,
    required List<Color> gradientColors,
    required Color borderColor,
    required Color textColor,
    required String tip,
  }) {
    return Container(
      width: double.infinity,
      height: 290,
      decoration: BoxDecoration(
        color: gradientColors.first,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(
          color: borderColor.withValues(alpha: 0.5),
          width: 1.8,
        ),
        boxShadow: [
          BoxShadow(
            color: borderColor.withValues(alpha: 0.25),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      padding: const EdgeInsets.all(22),
      child: Column(
        children: [
          // Header Pill Badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: borderColor.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(badgeIcon, size: 14, color: textColor),
                const SizedBox(width: 6),
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: textColor,
                    letterSpacing: 0.5,
                  ),
                ),
              ],
            ),
          ),

          const Spacer(),

          // Card Main Text Body
          Center(
            child: Text(
              content,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                height: 1.5,
                color: textColor,
              ),
            ),
          ),

          const Spacer(),

          // Flip Hint Footer
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                CupertinoIcons.refresh_thin,
                size: 14,
                color: textColor.withValues(alpha: 0.7),
              ),
              const SizedBox(width: 6),
              Text(
                tip,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: textColor.withValues(alpha: 0.7),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// Custom Flip Card animation widget using standard AnimatedBuilder
class FlipCardWidget extends StatefulWidget {
  final Widget front;
  final Widget back;
  const FlipCardWidget({super.key, required this.front, required this.back});

  @override
  State<FlipCardWidget> createState() => _FlipCardWidgetState();
}

class _FlipCardWidgetState extends State<FlipCardWidget>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;
  bool _isFront = true;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 450),
    );
    _animation = Tween<double>(begin: 0.0, end: pi).animate(_controller);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _toggleCard() {
    if (_isFront) {
      _controller.forward();
    } else {
      _controller.reverse();
    }
    _isFront = !_isFront;
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _toggleCard,
      child: AnimatedBuilder(
        animation: _animation,
        builder: (context, child) {
          final value = _animation.value;
          final matrix = Matrix4.identity()
            ..setEntry(3, 2, 0.001) // 3D perspective
            ..rotateY(value);

          return Transform(
            transform: matrix,
            alignment: Alignment.center,
            child: value < pi / 2
                ? widget.front
                : Transform(
                    transform: Matrix4.identity()..rotateY(pi),
                    alignment: Alignment.center,
                    child: widget.back,
                  ),
          );
        },
      ),
    );
  }
}
