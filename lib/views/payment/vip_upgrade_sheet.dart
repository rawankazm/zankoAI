import 'dart:async';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../services/auth_service.dart';
import '../../services/language_provider.dart';
import '../../services/vip_firestore_service.dart';
import '../../theme.dart';
import '../auth/login_screen.dart';

class VipUpgradeSheet extends StatefulWidget {
  const VipUpgradeSheet({super.key});

  static void show(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const VipUpgradeSheet(),
    );
  }

  @override
  State<VipUpgradeSheet> createState() => _VipUpgradeSheetState();
}

class _VipUpgradeSheetState extends State<VipUpgradeSheet> {
  String _selectedPlan = '1_month'; // '1_month', '3_months', '9_months'
  bool _showAccounts = true;

  String _whatsappNumber = '07509987345';
  String _telegramUsername = 'rawankurdi';
  String _fibNumber = '07509987345';
  String _fastPayNumber = '07509987345';
  String _zainCashNumber = '07509987345';

  int _price1Month = 5000;
  int _price3Months = 12000;
  int _price9Months = 40000;

  int get _planPrice {
    switch (_selectedPlan) {
      case '3_months':
        return _price3Months;
      case '9_months':
        return _price9Months;
      case '1_month':
      default:
        return _price1Month;
    }
  }

  String get _planTitle {
    switch (_selectedPlan) {
      case '3_months':
        return 'پلانی وەرزی (٣ مانگ)';
      case '9_months':
        return 'پلانی ساڵانە (٩ مانگ)';
      case '1_month':
      default:
        return 'پلانی مانگانە (١ مانگ)';
    }
  }

  Timer? _vipPollTimer;

  @override
  void initState() {
    super.initState();
    _listenToPaymentConfig();
    _startVipStatusPolling();
  }

  @override
  void dispose() {
    _vipPollTimer?.cancel();
    super.dispose();
  }

  void _startVipStatusPolling() {
    _vipPollTimer?.cancel();
    _vipPollTimer = Timer.periodic(const Duration(seconds: 4), (_) async {
      if (!mounted) return;
      final authService = Provider.of<AuthService>(context, listen: false);
      final user = authService.currentUser;
      if (user == null || user.isGuest) return;

      final isVip = await VipFirestoreService.checkAndSyncVipStatus(
        userId: user.id,
        userEmail: user.email,
      );

      if (isVip && mounted) {
        _vipPollTimer?.cancel();
        await authService.reloadUser();
        if (!mounted) return;
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Row(
              children: [
                Icon(Icons.workspace_premium, color: Colors.amber),
                SizedBox(width: 8),
                Text(
                  'پیرۆزە! بەشداربوونی VIPی تۆ بە سەرکەوتوویی چالاککرا',
                ),
              ],
            ),
            backgroundColor: Color(0xFF1E293B),
            duration: Duration(seconds: 5),
          ),
        );
      } else if (mounted) {
        final prefs = await SharedPreferences.getInstance();
        final reqStatus = prefs.getString(
          'zanko_last_vip_req_status_' + user.id,
        );
        if (reqStatus == 'rejected' && mounted) {
          _vipPollTimer?.cancel();
          Navigator.pop(context);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Row(
                children: [
                  Icon(Icons.cancel_rounded, color: Colors.redAccent),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'داواکاری بەشداریکردنی VIPەکەت پەسەند نەکرا.',
                    ),
                  ),
                ],
              ),
              backgroundColor: Color(0xFF1E293B),
              duration: Duration(seconds: 5),
            ),
          );
        }
      }
    });
  }

  void _listenToPaymentConfig() {
    void parseData(Map<String, dynamic>? data) {
      if (data == null || !mounted) return;
      setState(() {
        final whatsapp =
            data['whatsappNumber'] ??
            data['whatsAppNumber'] ??
            data['whatsapp'] ??
            data['whatsapp_number'];
        if (whatsapp != null && whatsapp.toString().trim().isNotEmpty) {
          _whatsappNumber = whatsapp.toString().trim();
        }

        final telegram =
            data['telegramUsername'] ??
            data['telegram'] ??
            data['telegramUser'] ??
            data['telegram_username'];
        if (telegram != null && telegram.toString().trim().isNotEmpty) {
          _telegramUsername = telegram.toString().trim();
        }

        final fib = data['fibNumber'] ?? data['fib'] ?? data['fib_number'];
        if (fib != null && fib.toString().trim().isNotEmpty) {
          _fibNumber = fib.toString().trim();
        }

        final fastpay =
            data['fastPayNumber'] ??
            data['fastpay'] ??
            data['fastPay'] ??
            data['fastpay_number'];
        if (fastpay != null && fastpay.toString().trim().isNotEmpty) {
          _fastPayNumber = fastpay.toString().trim();
        }

        final zaincash =
            data['zainCashNumber'] ??
            data['zaincash'] ??
            data['zainCash'] ??
            data['zaincash_number'];
        if (zaincash != null && zaincash.toString().trim().isNotEmpty) {
          _zainCashNumber = zaincash.toString().trim();
        }

        final p1 =
            data['monthlyVipPrice'] ??
            data['price_1_month'] ??
            data['price1Month'];
        if (p1 is num && p1 > 0) _price1Month = p1.toInt();

        final p3 =
            data['semesterVipPrice'] ??
            data['price_3_months'] ??
            data['price3Months'];
        if (p3 is num && p3 > 0) _price3Months = p3.toInt();

        final p9 =
            data['annualVipPrice'] ??
            data['price_9_months'] ??
            data['price9Months'];
        if (p9 is num && p9 > 0) _price9Months = p9.toInt();
      });
    }

    // 1. Fetch authoritative config from Firestore (which zanko-admin.vercel.app updates)
    VipFirestoreService.getPaymentConfig()
        .then((fsData) {
          if (fsData != null && mounted) {
            parseData(fsData);
          }
        })
        .catchError((e) {
          debugPrint('Firestore payment config fetch notice: $e');
        });

    // 2. Also check Supabase config table as fallback
    Supabase.instance.client
        .from('config')
        .select()
        .eq('key', 'payment_config')
        .maybeSingle()
        .then((data) {
          if (data != null) parseData(data);
        })
        .catchError((_) {});
  }

  String _formatPrice(int price) {
    return price.toString().replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (Match m) => '${m[1]},',
    );
  }

  // ── Register VIP Request to Supabase for Admin Panel ─────────────────────
  Future<bool> _registerVipRequest({
    required BuildContext ctx,
    required dynamic user,
    required String platform,
  }) async {
    if (user == null || user.isGuest == true) {
      if (mounted) {
        ScaffoldMessenger.of(ctx).showSnackBar(
          SnackBar(
            content: const Text(
              'تکایە سەرەتا بچۆ ژوورەوە (Login) بۆ ئەوەی داواکارییەکەت لە سیستەم تۆمار بکرێت',
            ),
            backgroundColor: Colors.orange[800],
            action: SnackBarAction(
              label: 'داخیلبوون',
              textColor: Colors.white,
              onPressed: () {
                Navigator.push(
                  ctx,
                  MaterialPageRoute(builder: (_) => const LoginScreen()),
                );
              },
            ),
          ),
        );
      }
      return false;
    }

    try {
      await VipFirestoreService.submitVipRequest(
        userId: user.id,
        userName: user.name,
        userEmail: user.email,
        planId: _selectedPlan,
        amountIqd: _planPrice,
        paymentMethod: platform,
        transactionId: 'RECEIPT-${DateTime.now().millisecondsSinceEpoch}',
      );
      return true;
    } catch (e) {
      debugPrint('Notice creating payment transaction: $e');
      return true; // proceed to open chat
    }
  }

  // ── Open WhatsApp ─────────────────────────────────────────────────────────
  Future<void> _launchWhatsApp() async {
    final authService = Provider.of<AuthService>(context, listen: false);
    final user = authService.currentUser;

    final registered = await _registerVipRequest(
      ctx: context,
      user: user,
      platform: 'WhatsApp',
    );
    if (!registered) return;

    final userName = user?.name ?? 'خوێندکار';
    final userEmail = user?.email ?? 'نادیار';
    final userId = user?.id ?? '';

    final priceStr = _formatPrice(_planPrice);
    final message =
        '''
سڵاو بەڕێزم 👑
دەمەوێت بەشداری VIP لە Zanko AI چالاک بکەم:

📌 زانیاری داواکاری:
• پلان: $_planTitle
• بڕی پارە: $priceStr دیناری عێراقی
• ناوی خوێندکار: $userName
• ئیمەیڵ: $userEmail
• ئایدی هەژمار: $userId

(وێنەی وەسڵی پارەدانەکەم لە خوارەوە هاوپێچ کردووە 🧾👇)
'''
            .trim();

    String cleanPhone = _whatsappNumber.replaceAll(RegExp(r'[^0-9]'), '');
    if (cleanPhone.startsWith('07')) {
      cleanPhone = '964${cleanPhone.substring(1)}';
    } else if (cleanPhone.startsWith('7')) {
      cleanPhone = '964$cleanPhone';
    }

    final urlString =
        'https://wa.me/$cleanPhone?text=${Uri.encodeComponent(message)}';
    final uri = Uri.parse(urlString);

    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else {
        await launchUrl(uri, mode: LaunchMode.platformDefault);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('نەتوانرا واتسئاپ بکرێتەوە: $_whatsappNumber'),
            backgroundColor: ZankoColors.error,
          ),
        );
      }
    }
  }

  // ── Open Telegram ─────────────────────────────────────────────────────────
  Future<void> _launchTelegram() async {
    final authService = Provider.of<AuthService>(context, listen: false);
    final user = authService.currentUser;

    final registered = await _registerVipRequest(
      ctx: context,
      user: user,
      platform: 'Telegram',
    );
    if (!registered) return;

    final userName = user?.name ?? 'خوێندکار';
    final userEmail = user?.email ?? 'نادیار';
    final userId = user?.id ?? '';

    final priceStr = _formatPrice(_planPrice);
    final message =
        '''
سڵاو بەڕێزم 👑
دەمەوێت بەشداری VIP لە Zanko AI چالاک بکەم:

📌 زانیاری داواکاری:
• پلان: $_planTitle
• بڕی پارە: $priceStr دیناری عێراقی
• ناوی خوێندکار: $userName
• ئیمەیڵ: $userEmail
• ئایدی هەژمار: $userId

(وێنەی وەسڵی پارەدانەکەم لە خوارەوە هاوپێچ کردووە 🧾👇)
'''
            .trim();

    String cleanUsername = _telegramUsername
        .replaceAll('@', '')
        .replaceAll('https://t.me/', '')
        .trim();

    final urlString =
        'https://t.me/$cleanUsername?text=${Uri.encodeComponent(message)}';
    final uri = Uri.parse(urlString);

    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else {
        await launchUrl(uri, mode: LaunchMode.platformDefault);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('نەتوانرا تەلەگرام بکرێتەوە: @$_telegramUsername'),
            backgroundColor: ZankoColors.error,
          ),
        );
      }
    }
  }

  void _copyToClipboard(String text, String label) {
    final lang = Provider.of<LanguageProvider>(context, listen: false);
    Clipboard.setData(ClipboardData(text: text));
    HapticFeedback.mediumImpact();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          _l(
            lang,
            en: '$label number copied: $text',
            ar: 'تم نسخ رقم $label: $text',
            ku: 'ژمارەی $label کۆپی کرا: $text',
          ),
        ),
        backgroundColor: ZankoColors.success,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  String _l(
    LanguageProvider lang, {
    required String en,
    required String ar,
    required String ku,
  }) {
    if (lang.isEnglish) return en;
    if (lang.isArabic) return ar;
    return ku;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final lang = Provider.of<LanguageProvider>(context);
    final authService = Provider.of<AuthService>(context);
    final user = authService.currentUser;
    final isVip = user?.isVip == true;

    final bg = isDark ? const Color(0xFF0A0F1A) : const Color(0xFFF6F8FC);
    final cardBg = isDark ? const Color(0xFF131926) : Colors.white;
    final borderCol = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0xFFE2E8F0);
    final primary = ZankoColors.primary;
    final textPrimary = isDark ? Colors.white : const Color(0xFF0F172A);
    final textSecondary =
        isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    return Directionality(
      textDirection: lang.textDirection,
      child: SafeArea(
        top: true,
        child: Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.94,
          ),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: Column(
            children: [
              // Drag handle
              Padding(
                padding: const EdgeInsets.only(top: 10, bottom: 4),
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: isDark ? Colors.white24 : Colors.black12,
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),

              // Minimal Top Bar
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    GestureDetector(
                      onTap: () => Navigator.of(context).pop(),
                      child: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.08)
                              : Colors.black.withValues(alpha: 0.05),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          CupertinoIcons.xmark,
                          size: 15,
                          color: textSecondary,
                        ),
                      ),
                    ),
                    Text(
                      isVip
                          ? _l(lang, en: 'VIP Member', ar: 'عضو VIP', ku: 'ئەندامی VIP')
                          : 'ZankoAI VIP',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: textPrimary,
                      ),
                    ),
                    const SizedBox(width: 34),
                  ],
                ),
              ),

              Expanded(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: EdgeInsets.only(
                    left: 16,
                    right: 16,
                    top: 10,
                    bottom: MediaQuery.of(context).viewInsets.bottom + 28,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Clean Centered Paywall Hero
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 22,
                        ),
                        decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(color: borderCol),
                        ),
                        child: Column(
                          children: [
                            Container(
                              width: 56,
                              height: 56,
                              decoration: BoxDecoration(
                                color: primary,
                                borderRadius: BorderRadius.circular(18),
                              ),
                              child: const Center(
                                child: Icon(
                                  Icons.workspace_premium_rounded,
                                  color: Colors.white,
                                  size: 30,
                                ),
                              ),
                            ),
                            const SizedBox(height: 14),
                            Text(
                              isVip
                                  ? _l(
                                      lang,
                                      en: 'VIP Subscription Active',
                                      ar: 'اشتراك VIP مفعل',
                                      ku: 'بەشداربوونی VIP چالاکە',
                                    )
                                  : _l(
                                      lang,
                                      en: 'Premium VIP Access',
                                      ar: 'اشتراك VIP المميز',
                                      ku: 'بەشداریکردنی نایابی VIP',
                                    ),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.w900,
                                color: textPrimary,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              _l(
                                lang,
                                en: 'Unlimited access to all AI study tools',
                                ar: 'وصول غير محدود لجميع أدوات الدراسة الذكية',
                                ku: 'دەستگەیشتنی بێسنوور بە هەموو ئامرازە زیرەکەکان',
                              ),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12,
                                color: textSecondary,
                              ),
                            ),
                            const SizedBox(height: 14),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              alignment: WrapAlignment.center,
                              children: [
                                _pill(
                                  CupertinoIcons.doc_text_fill,
                                  'Word & PPTX',
                                  isDark,
                                  primary,
                                ),
                                _pill(
                                  CupertinoIcons.chat_bubble_2_fill,
                                  _l(
                                    lang,
                                    en: 'Unlimited Chat',
                                    ar: 'دردشة غير محدودة',
                                    ku: 'چاتی بێسنوور',
                                  ),
                                  isDark,
                                  primary,
                                ),
                                _pill(
                                  CupertinoIcons.sparkles,
                                  _l(
                                    lang,
                                    en: 'AI Exams',
                                    ar: 'امتحانات AI',
                                    ku: 'تاقیکردنەوەی AI',
                                  ),
                                  isDark,
                                  primary,
                                ),
                                _pill(
                                  CupertinoIcons.waveform,
                                  _l(
                                    lang,
                                    en: 'Voice Tutor',
                                    ar: 'معلم صوتي',
                                    ku: 'دەنگی کوردی',
                                  ),
                                  isDark,
                                  primary,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 12),

                      // Clean Info Callout
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 11,
                        ),
                        decoration: BoxDecoration(
                          color: primary.withValues(alpha: isDark ? 0.12 : 0.06),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: primary.withValues(alpha: 0.22),
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(top: 1),
                              child: Icon(
                                CupertinoIcons.info_circle_fill,
                                size: 17,
                                color: primary,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                _l(
                                  lang,
                                  en: 'Print shops charge 15,000+ IQD for a single seminar or report. With ZankoAI VIP for 5,000 IQD/month, generate dozens of seminars, reports, and exam predictions.',
                                  ar: 'المكاتب تطلب أكثر من 15,000 د.ع لتقرير أو سيمينار واحد، مع ZankoAI VIP بـ 5,000 د.ع شهرياً احصل على عشرات التقارير والسيمينارات وتوقعات الامتحانات.',
                                  ku: 'لە مەکتەبەکان بۆ یەک سێمینار یان ڕاپۆرت ١٥,٠٠٠+ د.ع لێدەدرێت، لە ZankoAI بە ٥,٠٠٠ د.ع تەواوی مانگەکە دەیان سێمینار و ڕاپۆرت بەدەست بهێنە.',
                                ),
                                style: TextStyle(
                                  fontSize: 11.5,
                                  height: 1.5,
                                  fontWeight: FontWeight.w600,
                                  color: isDark
                                      ? Colors.blue[100]
                                      : const Color(0xFF1E3A8A),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 20),

                      // Step 1: Plan Selector
                      _sectionLabel(
                        _l(
                          lang,
                          en: '1. Choose your plan',
                          ar: '١. اختر الخطة المناسبة',
                          ku: '١. پلانی گونجاو هەڵبژێرە',
                        ),
                        isDark,
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: _buildPlanCard(
                              id: '1_month',
                              title: _l(lang, en: '1 Month', ar: '١ شهر', ku: '١ مانگ'),
                              subtitle: _l(lang, en: 'Starter', ar: 'أساسي', ku: 'سەرەتایی'),
                              price: lang.isEnglish ? '5,000' : '٥,٠٠٠',
                              currency: _l(lang, en: 'IQD', ar: 'د.ع', ku: 'د.ع'),
                              badge: null,
                              isSelected: _selectedPlan == '1_month',
                              isDark: isDark,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _buildPlanCard(
                              id: '3_months',
                              title: _l(lang, en: '3 Months', ar: '٣ أشهر', ku: '٣ مانگ'),
                              subtitle: _l(lang, en: 'Semester', ar: 'فصلي', ku: 'وەرزی'),
                              price: lang.isEnglish ? '12,000' : '١٢,٠٠٠',
                              currency: _l(lang, en: 'IQD', ar: 'د.ع', ku: 'د.ع'),
                              badge: _l(lang, en: 'Popular', ar: 'مقترح', ku: 'پێشنیارکراو'),
                              badgeColor: primary,
                              discount: _l(lang, en: '20% Off', ar: 'خصم ٢٠٪', ku: '٢٠٪ داشکاندن'),
                              isSelected: _selectedPlan == '3_months',
                              isDark: isDark,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _buildPlanCard(
                              id: '9_months',
                              title: _l(lang, en: '9 Months', ar: '٩ أشهر', ku: '٩ مانگ'),
                              subtitle: _l(lang, en: 'Full Year', ar: 'سنة كاملة', ku: 'تەواوی ساڵ'),
                              price: lang.isEnglish ? '40,000' : '٤٠,٠٠٠',
                              currency: _l(lang, en: 'IQD', ar: 'د.ع', ku: 'د.ع'),
                              badge: _l(lang, en: 'Best Value', ar: 'الأفضل', ku: 'باشترین'),
                              badgeColor: const Color(0xFF0F766E),
                              discount: _l(lang, en: 'Save 5,000', ar: 'وفر ٥,٠٠٠', ku: 'پاشەکەوتی ٥,٠٠٠'),
                              isSelected: _selectedPlan == '9_months',
                              isDark: isDark,
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 20),

                      // Step 2: Payment Accounts
                      _sectionLabel(
                        _l(
                          lang,
                          en: '2. Transfer to one of these accounts',
                          ar: '٢. حول المبلغ إلى أحد هذه الأرقام',
                          ku: '٢. پارە بنێرە بۆ یەکێک لەم ژمارانە',
                        ),
                        isDark,
                      ),
                      const SizedBox(height: 10),
                      Container(
                        decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: borderCol),
                        ),
                        child: Column(
                          children: [
                            InkWell(
                              onTap: () =>
                                  setState(() => _showAccounts = !_showAccounts),
                              borderRadius: BorderRadius.circular(18),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 13,
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(7),
                                      decoration: BoxDecoration(
                                        color: primary.withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Icon(
                                        Icons.account_balance_wallet_outlined,
                                        size: 16,
                                        color: primary,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        _l(
                                          lang,
                                          en: 'Payment Numbers (FastPay, FIB, ZainCash)',
                                          ar: 'أرقام الدفع (FastPay, FIB, ZainCash)',
                                          ku: 'ژمارەکانی پارەدان (FastPay, FIB, ZainCash)',
                                        ),
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                          color: textPrimary,
                                        ),
                                      ),
                                    ),
                                    Icon(
                                      _showAccounts
                                          ? CupertinoIcons.chevron_up
                                          : CupertinoIcons.chevron_down,
                                      size: 15,
                                      color: textSecondary,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            if (_showAccounts) ...[
                              Divider(height: 1, color: borderCol),
                              Padding(
                                padding: const EdgeInsets.all(12),
                                child: Column(
                                  children: [
                                    _buildPaymentRow(
                                      title: 'FastPay',
                                      number: _fastPayNumber,
                                      color: const Color(0xFFE11D48),
                                      icon: Icons.account_balance_wallet_rounded,
                                      isDark: isDark,
                                      copyLabel: _l(lang, en: 'Copy', ar: 'نسخ', ku: 'کۆپی'),
                                    ),
                                    const SizedBox(height: 8),
                                    _buildPaymentRow(
                                      title: 'FIB (IBAN)',
                                      number: _fibNumber,
                                      color: primary,
                                      icon: Icons.account_balance_rounded,
                                      isDark: isDark,
                                      copyLabel: _l(lang, en: 'Copy', ar: 'نسخ', ku: 'کۆپی'),
                                    ),
                                    if (_zainCashNumber.isNotEmpty) ...[
                                      const SizedBox(height: 8),
                                      _buildPaymentRow(
                                        title: 'ZainCash',
                                        number: _zainCashNumber,
                                        color: const Color(0xFF7C3AED),
                                        icon: Icons.phone_android_rounded,
                                        isDark: isDark,
                                        copyLabel: _l(lang, en: 'Copy', ar: 'نسخ', ku: 'کۆپی'),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),

                      const SizedBox(height: 20),

                      // Step 3: Send Receipt
                      _sectionLabel(
                        _l(
                          lang,
                          en: '3. Send receipt to activate',
                          ar: '٣. أرسل صورة الإيصال للتفعيل',
                          ku: '٣. وێنەی وەسڵ بنێرە بۆ چالاککردن',
                        ),
                        isDark,
                      ),
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: borderCol),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              _l(
                                lang,
                                en: 'After transferring, send your payment receipt via WhatsApp or Telegram for instant VIP activation.',
                                ar: 'بعد تحويل المبلغ، أرسل صورة الإيصال عبر واتساب أو تيليجرام لتفعيل حسابك مباشرة.',
                                ku: 'دوای ناردنی پارەکە، وێنەی وەسڵەکە بنێرە بۆ واتسئاپ یان تەلەگرام تاوەکو هەژمارەکەت ڕاستەوخۆ چالاک بکرێت.',
                              ),
                              style: TextStyle(
                                fontSize: 12,
                                height: 1.5,
                                color: textSecondary,
                              ),
                            ),
                            const SizedBox(height: 14),
                            Row(
                              children: [
                                Expanded(
                                  child: SizedBox(
                                    height: 46,
                                    child: ElevatedButton.icon(
                                      onPressed: _launchWhatsApp,
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: const Color(0xFF16A34A),
                                        foregroundColor: Colors.white,
                                        elevation: 0,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(14),
                                        ),
                                      ),
                                      icon: const Icon(
                                        CupertinoIcons.chat_bubble_fill,
                                        size: 17,
                                      ),
                                      label: Text(
                                        _l(lang, en: 'WhatsApp', ar: 'واتساب', ku: 'واتسئاپ'),
                                        style: const TextStyle(
                                          fontSize: 13,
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
                                    child: ElevatedButton.icon(
                                      onPressed: _launchTelegram,
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: primary,
                                        foregroundColor: Colors.white,
                                        elevation: 0,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(14),
                                        ),
                                      ),
                                      icon: const Icon(
                                        CupertinoIcons.paperplane_fill,
                                        size: 17,
                                      ),
                                      label: Text(
                                        _l(lang, en: 'Telegram', ar: 'تيليجرام', ku: 'تەلەگرام'),
                                        style: const TextStyle(
                                          fontSize: 13,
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

                      const SizedBox(height: 22),

                      // VIP Perks List
                      _sectionLabel(
                        _l(
                          lang,
                          en: 'VIP Features',
                          ar: 'مميزات VIP',
                          ku: 'تایبەتمەندییەکانی VIP',
                        ),
                        isDark,
                      ),
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: borderCol),
                        ),
                        child: Column(
                          children: [
                            _buildFeatureRow(
                              CupertinoIcons.doc_richtext,
                              _l(
                                lang,
                                en: 'Word & PowerPoint Seminars',
                                ar: 'تقارير وسيمينارات Word و PowerPoint',
                                ku: 'ڕاپۆرت و سێمینار بە Word و PowerPoint',
                              ),
                              _l(
                                lang,
                                en: 'Export formatted .docx & .pptx academic files',
                                ar: 'تصدير مباشر لملفات .docx و .pptx بتنسيق أكاديمي',
                                ku: 'داگرتنی ڕاستەوخۆی فایلی .docx و .pptx بە فۆرماتی ئەکادیمی',
                              ),
                              isDark,
                            ),
                            _buildFeatureRow(
                              CupertinoIcons.sparkles,
                              _l(
                                lang,
                                en: 'AI Exam Predictor',
                                ar: 'توقع أسئلة الامتحانات بالذكاء الاصطناعي',
                                ku: 'پێشبینیکەری پرسیاری تاقیکردنەوە',
                              ),
                              _l(
                                lang,
                                en: 'Predict key final exam questions with practice quizzes',
                                ar: 'توقع أهم أسئلة النهائي مع اختبارات تجريبية',
                                ku: 'پێشبینی گرنگترین پرسیارەکانی فاینەڵ لەگەڵ کویزی تاقیکاری',
                              ),
                              isDark,
                            ),
                            _buildFeatureRow(
                              CupertinoIcons.chat_bubble_2_fill,
                              _l(
                                lang,
                                en: 'Unlimited AI Tutor Chat',
                                ar: 'محادثات وأسئلة غير محدودة',
                                ku: 'گفتوگۆ و پرسیاری بێسنوور',
                              ),
                              _l(
                                lang,
                                en: 'Remove all daily message limits with AI Tutor',
                                ar: 'إزالة جميع الحدود اليومية للرسائل مع المعلم الذكي',
                                ku: 'لابردنی هەموو سنووردارکردنێکی ڕۆژانە لەگەڵ مامۆستای AI',
                              ),
                              isDark,
                            ),
                            _buildFeatureRow(
                              CupertinoIcons.camera_viewfinder,
                              _l(
                                lang,
                                en: 'Photo & Equation Solver',
                                ar: 'حل صور الملازم والمعادلات',
                                ku: 'شیکارکردنی وێنەی مەلزەمە و هاوکێشە',
                              ),
                              _l(
                                lang,
                                en: 'Step-by-step solutions for math, physics & medicine',
                                ar: 'حل خطوة بخطوة للرياضيات والفيزياء والطب',
                                ku: 'شیکاری هەنگاو بە هەنگاو بۆ بیرکاری، فیزیا و پزیشکی',
                              ),
                              isDark,
                            ),
                            _buildFeatureRow(
                              CupertinoIcons.bolt_fill,
                              _l(
                                lang,
                                en: 'Priority Speed & Accuracy',
                                ar: 'سرعة ودقة عالية',
                                ku: 'خێرایی و وردبینی بەرز',
                              ),
                              _l(
                                lang,
                                en: 'Faster responses powered by higher-accuracy AI',
                                ar: 'استجابة أسرع بنماذج ذكاء اصطناعي أكثر دقة',
                                ku: 'وەڵامدانەوەی پێشینەدار بە مۆدێلی زیرەکتر',
                              ),
                              isDark,
                              isLast: true,
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 16),

                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            CupertinoIcons.shield_lefthalf_fill,
                            size: 13,
                            color: primary,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            _l(
                              lang,
                              en: 'Verified & secured by birdev team',
                              ar: 'موثق وآمن من قبل فريق birdev',
                              ku: 'پارێزراو و پشتڕاستکراوە لەلایەن تیمی birdev',
                            ),
                            style: TextStyle(
                              fontSize: 11,
                              color: textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _pill(IconData icon, String label, bool isDark, Color primary) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: primary.withValues(alpha: isDark ? 0.14 : 0.08),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: primary),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: isDark ? Colors.white.withValues(alpha: 0.9) : primary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionLabel(String text, bool isDark) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 13.5,
        fontWeight: FontWeight.w800,
        color: isDark ? Colors.white : const Color(0xFF0F172A),
      ),
    );
  }

  Widget _buildPlanCard({
    required String id,
    required String title,
    required String subtitle,
    required String price,
    required String currency,
    required String? badge,
    Color badgeColor = const Color(0xFF0A63D8),
    String? discount,
    required bool isSelected,
    required bool isDark,
  }) {
    final primary = ZankoColors.primary;
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() => _selectedPlan = id);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? primary.withValues(alpha: isDark ? 0.18 : 0.08)
              : (isDark ? const Color(0xFF131926) : Colors.white),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected
                ? primary
                : (isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : const Color(0xFFE2E8F0)),
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Column(
          children: [
            if (badge != null) ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                decoration: BoxDecoration(
                  color: badgeColor,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  badge,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 6),
            ] else ...[
              const SizedBox(height: 21),
            ],
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                title,
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 13.5,
                  color: isSelected
                      ? primary
                      : (isDark ? Colors.white : const Color(0xFF0F172A)),
                ),
                maxLines: 1,
              ),
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                subtitle,
                style: TextStyle(
                  fontSize: 10,
                  color: isDark
                      ? const Color(0xFF94A3B8)
                      : const Color(0xFF64748B),
                ),
                maxLines: 1,
              ),
            ),
            const SizedBox(height: 8),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    price,
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w900,
                      color: isSelected
                          ? primary
                          : (isDark ? Colors.white : const Color(0xFF0F172A)),
                    ),
                  ),
                  const SizedBox(width: 2),
                  Text(
                    currency,
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w600,
                      color: isDark
                          ? const Color(0xFF94A3B8)
                          : const Color(0xFF64748B),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            if (discount != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981).withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    discount,
                    style: const TextStyle(
                      color: Color(0xFF10B981),
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                    ),
                    maxLines: 1,
                  ),
                ),
              )
            else
              const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  Widget _buildFeatureRow(
    IconData icon,
    String title,
    String subtitle,
    bool isDark, {
    bool isLast = false,
  }) {
    final primary = ZankoColors.primary;
    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: primary.withValues(alpha: isDark ? 0.18 : 0.10),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: primary, size: 16),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 11,
                    height: 1.35,
                    color: isDark
                        ? const Color(0xFF94A3B8)
                        : const Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPaymentRow({
    required String title,
    required String number,
    required Color color,
    required IconData icon,
    required bool isDark,
    required String copyLabel,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.04)
            : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.07)
              : const Color(0xFFE2E8F0),
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: color, size: 15),
          ),
          const SizedBox(width: 10),
          Text(
            title,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 12,
              color: isDark ? Colors.white : const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              number,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: ZankoColors.primary,
              ),
              overflow: TextOverflow.ellipsis,
              textDirection: TextDirection.ltr,
            ),
          ),
          GestureDetector(
            onTap: () => _copyToClipboard(number, title),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              decoration: BoxDecoration(
                color: ZankoColors.primary.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    CupertinoIcons.doc_on_doc,
                    size: 13,
                    color: ZankoColors.primary,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    copyLabel,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: ZankoColors.primary,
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
}
