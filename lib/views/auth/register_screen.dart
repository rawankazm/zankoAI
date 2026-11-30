import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../services/auth_service.dart';
import '../../services/language_provider.dart';
import '../navigation_shell.dart';
import '../../models/user_model.dart';
import '../../widgets/university_department_picker.dart';
import '../../core/auth/auth_state.dart';
import 'login_screen.dart';
import 'email_verification_screen.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _universityController = TextEditingController();
  final _departmentController = TextEditingController();
  String _selectedCityKey = 'city_slemani';

  final List<String> _kurdishCities = const [
    'city_erbil',
    'city_slemani',
    'city_duhok',
    'city_karkuk',
    'city_halabja',
  ];

  File? _profileImage;
  bool _agreedToTerms = false;
  bool _isLoading = false;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  String? _errorMessage;

  late AnimationController _animController;
  late Animation<double> _fadeAnim;
  late Animation<Offset> _slideAnim;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _fadeAnim = CurvedAnimation(parent: _animController, curve: Curves.easeOut);
    _slideAnim = Tween<Offset>(
      begin: const Offset(0, 0.1),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _animController, curve: Curves.easeOut));

    _animController.forward();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _universityController.dispose();
    _departmentController.dispose();
    _animController.dispose();
    super.dispose();
  }

  String _l(
    LanguageProvider lang, {
    required String en,
    required String ar,
    required String ku,
  }) => lang.isEnglish ? en : (lang.isArabic ? ar : ku);

  Future<void> _pickImage() async {
    try {
      final picker = ImagePicker();
      final pickedFile = await picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
        maxWidth: 1024,
        maxHeight: 1024,
      );

      if (pickedFile != null) {
        setState(() {
          _profileImage = File(pickedFile.path);
        });
      }
    } catch (e) {
      if (mounted) {
        final lang = Provider.of<LanguageProvider>(context, listen: false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _l(
                lang,
                en: 'Could not select image.',
                ar: 'تعذر اختيار الصورة.',
                ku: 'نەتوانرا وێنەکە دیاریبکرێت.',
              ),
            ),
          ),
        );
      }
    }
  }

  Future<void> _selectUniversity() async {
    final result = await UniversityDepartmentPicker.showUniversityPicker(
      context,
      selectedUniversityName: _universityController.text.trim(),
      preferredCityKey: _selectedCityKey,
    );
    if (result != null) {
      setState(() {
        _universityController.text = result.nameKu;
        if (_kurdishCities.contains(result.cityKey)) {
          _selectedCityKey = result.cityKey;
        }
        _departmentController.clear();
      });

      // Seamless cascading flow: Automatically open department picker
      if (mounted) {
        Future.delayed(const Duration(milliseconds: 250), () {
          if (mounted) _selectDepartment();
        });
      }
    }
  }

  Future<void> _selectDepartment() async {
    final currentUni = _universityController.text.trim().isNotEmpty
        ? _universityController.text.trim()
        : 'گشت زانکۆکان';

    final result = await UniversityDepartmentPicker.showDepartmentPicker(
      context,
      universityName: currentUni,
      selectedDepartmentName: _departmentController.text.trim(),
    );
    if (result != null) {
      setState(() {
        _departmentController.text = result;
      });
    }
  }

  Future<void> _submitRegister() async {
    if (!_formKey.currentState!.validate()) return;

    final langProvider = Provider.of<LanguageProvider>(context, listen: false);

    if (!_agreedToTerms) {
      setState(() {
        _errorMessage = _l(
          langProvider,
          en: 'Please agree to the terms and conditions first.',
          ar: 'يرجى الموافقة على الشروط والأحكام أولاً.',
          ku: 'تکایە سەرەتا ڕەزامەند بە لەسەر مەرج و ڕێنماییەکان.',
        );
      });
      return;
    }

    if (_passwordController.text != _confirmPasswordController.text) {
      setState(() {
        _errorMessage = _l(
          langProvider,
          en: 'Passwords do not match.',
          ar: 'كلمتا المرور غير متطابقتين.',
          ku: 'وشەی نهێنی و دووبارەکردنەوەی یەکناگرنەوە.',
        );
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final authService = Provider.of<AuthService>(context, listen: false);
    bool success = false;

    try {
      success = await authService
          .register(
            _nameController.text.trim(),
            _emailController.text.trim(),
            _passwordController.text.trim(),
            UserRole.student,
            universityName: _universityController.text.trim(),
            departmentName: _departmentController.text.trim(),
            cityName: langProvider.translate(_selectedCityKey),
          )
          .timeout(const Duration(seconds: 15));
    } on TimeoutException {
      success = false;
      _errorMessage = _l(
        langProvider,
        en: 'The request timed out. Please check your internet connection.',
        ar: 'انتهت مهلة الطلب. يرجى التحقق من اتصالك بالإنترنت.',
        ku: 'پڕۆسەکە کاتی بەسەرچوو. تکایە هێڵی ئینتەرنێتەکەت بپشکنە.',
      );
    } catch (e) {
      success = false;
      final errStr = e.toString().toLowerCase();
      if (errStr.contains('ip-limit-exceeded') ||
          errStr.contains('٣ ناونیشانی ip') ||
          errStr.contains('ip limit')) {
        _errorMessage = _l(
          langProvider,
          en: '⛔ You cannot create or use an account from more than 3 different IP addresses.',
          ar: '⛔ لا يمكنك إنشاء أو استخدام حساب من أكثر من 3 عناوين IP مختلفة.',
          ku: '⛔ ناتوانیت لە زیاتر لە ٣ ناونیشانی IP جیاواز ئەکاونت دروست بکەیت یان بەکاربهێنیت.',
        );
      } else if (errStr.contains('already registered') ||
          errStr.contains('user already exists') ||
          errStr.contains('email-already-in-use')) {
        _errorMessage = _l(
          langProvider,
          en: 'This email is already registered. Please sign in.',
          ar: 'هذا البريد الإلكتروني مسجل بالفعل. يرجى تسجيل الدخول.',
          ku: 'ئەم ئیمەیڵە پێشتر تۆمار کراوە. تکایە چوونەژوورەوە بکە.',
        );
      } else if (errStr.contains('weak-password') ||
          errStr.contains('password should be at least')) {
        _errorMessage = _l(
          langProvider,
          en: 'Password is too weak (at least 6 characters).',
          ar: 'كلمة المرور ضعيفة جداً (6 أحرف على الأقل).',
          ku: 'وشەی نهێنی زۆر لاوازە (لانی کەم ٦ پیت).',
        );
      } else if (errStr.contains('invalid-email') ||
          errStr.contains('invalid email')) {
        _errorMessage = _l(
          langProvider,
          en: 'Invalid email format.',
          ar: 'تنسيق البريد الإلكتروني غير صالح.',
          ku: 'ئیمەیڵەکە شێوازێکی دروستی نییە.',
        );
      } else if (errStr.contains('email not confirmed')) {
        _errorMessage = _l(
          langProvider,
          en: 'Your account was created! Please sign in on the Login screen.',
          ar: 'تم إنشاء حسابك! يرجى تسجيل الدخول من شاشة تسجيل الدخول.',
          ku: 'ئیمەیڵەکەت دروست بوو! تکایە لە شاشەی Login بچۆ ژوورەوە.',
        );
      } else if (errStr.contains('email_provider_disabled') ||
          errStr.contains('signups are disabled') ||
          errStr.contains('logins are disabled')) {
        _errorMessage = _l(
          langProvider,
          en: 'Email sign-up is currently disabled on the server.',
          ar: 'التسجيل بالبريد الإلكتروني معطل حالياً على الخادم.',
          ku: 'بژاردەی ئیمەیڵ لە سێرڤەر (Supabase) ناچالاکە. تکایە لە Authentication > Providers بەشی Email چالاک بکە.',
        );
      } else {
        final cleanErr = e
            .toString()
            .replaceAll('Exception: ', '')
            .replaceAll('AuthException: ', '')
            .replaceAll('AuthApiException: ', '');
        _errorMessage = _l(
          langProvider,
          en: 'An error occurred: $cleanErr',
          ar: 'حدث خطأ: $cleanErr',
          ku: 'هەڵەیەک ڕوویدا: $cleanErr',
        );
      }
    } finally {
      if (mounted && !success) {
        setState(() {
          _isLoading = false;
          _errorMessage ??= _l(
            langProvider,
            en: 'Registration failed.',
            ar: 'فشل التسجيل.',
            ku: 'تۆمارکردن سەرکەوتوو نەبوو.',
          );
        });
      }
    }

    if (!mounted) return;

    if (success) {
      if (_profileImage != null) {
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('local_avatar_path', _profileImage!.path);
        } catch (_) {}
      }
      if (!mounted) return;

      if (authService.authState is EmailUnconfirmedState) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (context) =>
                EmailVerificationScreen(email: _emailController.text.trim()),
          ),
        );
      } else {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (context) => const NavigationShell()),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final langProvider = Provider.of<LanguageProvider>(context);
    String t(String key) => langProvider.translate(key);

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24.0),
            child: Directionality(
              textDirection: langProvider.textDirection,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Title & Subtitle
                  Text(
                    _l(
                      langProvider,
                      en: 'Create New Account',
                      ar: 'إنشاء حساب جديد',
                      ku: 'دروستکردنی هەژماری نوێ',
                    ),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _l(
                      langProvider,
                      en: 'Welcome to ZankoAI - Fill in the registration form',
                      ar: 'مرحباً بك في ZankoAI - املأ نموذج التسجيل',
                      ku: 'بەخێر بێیت بۆ ZankoAI - فۆڕمی تۆمارکردن پڕ بکەرەوە',
                    ),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14,
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                    ),
                  ),
                  const SizedBox(height: 24),

                  // ─── Profile Image Picker Avatar (Aqarat Style) ───
                  Center(
                    child: Stack(
                      children: [
                        GestureDetector(
                          onTap: _pickImage,
                          child: CircleAvatar(
                            radius: 50,
                            backgroundColor: theme.colorScheme.primary
                                .withValues(alpha: 0.1),
                            backgroundImage: _profileImage != null
                                ? FileImage(_profileImage!)
                                : const AssetImage(
                                        'assets/images/student_avatar_3d.png',
                                      )
                                      as ImageProvider,
                            child: _profileImage == null
                                ? Align(
                                    alignment: Alignment.center,
                                    child: Icon(
                                      Icons.person_rounded,
                                      size: 52,
                                      color: theme.colorScheme.primary
                                          .withValues(alpha: 0.6),
                                    ),
                                  )
                                : null,
                          ),
                        ),
                        Positioned(
                          bottom: 0,
                          right: 0,
                          child: GestureDetector(
                            onTap: _pickImage,
                            child: Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.primary,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: theme.colorScheme.surface,
                                  width: 2.5,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.2),
                                    blurRadius: 6,
                                    offset: const Offset(0, 3),
                                  ),
                                ],
                              ),
                              child: const Icon(
                                Icons.camera_alt_rounded,
                                size: 18,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    t('select_profile_image'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Error Banner
                  if (_errorMessage != null) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.errorContainer,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.error_outline_rounded,
                            color: theme.colorScheme.error,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              _errorMessage!,
                              style: TextStyle(
                                color: theme.colorScheme.onErrorContainer,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],

                  // Registration Form
                  FadeTransition(
                    opacity: _fadeAnim,
                    child: SlideTransition(
                      position: _slideAnim,
                      child: Form(
                        key: _formKey,
                        child: Column(
                          children: [
                            // Full Name Input
                            TextFormField(
                              controller: _nameController,
                              textInputAction: TextInputAction.next,
                              decoration: InputDecoration(
                                labelText: t('full_name'),
                                hintText: t('full_name_hint'),
                                prefixIcon: const Icon(
                                  Icons.person_outline_rounded,
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              validator: (val) {
                                if (val == null || val.trim().isEmpty) {
                                  return _l(
                                    langProvider,
                                    en: 'Please enter your full name',
                                    ar: 'يرجى إدخال اسمك الكامل',
                                    ku: 'تکایە ناوی تەواوت بنووسە',
                                  );
                                }
                                if (val.trim().length < 2) {
                                  return _l(
                                    langProvider,
                                    en: 'Name must be at least 2 characters',
                                    ar: 'يجب أن يتكون الاسم من حرفين على الأقل',
                                    ku: 'ناو پێویستە لانی کەم ٢ پیت بێت',
                                  );
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 14),

                            // University / College Selector
                            TextFormField(
                              controller: _universityController,
                              readOnly: true,
                              onTap: _selectUniversity,
                              decoration: InputDecoration(
                                labelText: t('select_university'),
                                hintText: _l(
                                  langProvider,
                                  en: 'Tap to select university...',
                                  ar: 'انقر لاختيار الجامعة...',
                                  ku: 'کلیک بکە بۆ هەڵبژاردنی زانکۆ...',
                                ),
                                prefixIcon: const Icon(Icons.school_outlined),
                                suffixIcon: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (_universityController.text.isNotEmpty)
                                      IconButton(
                                        icon: const Icon(Icons.clear, size: 18),
                                        onPressed: () {
                                          setState(() {
                                            _universityController.clear();
                                            _departmentController.clear();
                                          });
                                        },
                                      ),
                                    const Icon(
                                      Icons.arrow_drop_down_rounded,
                                      size: 28,
                                    ),
                                    const SizedBox(width: 8),
                                  ],
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              validator: (val) {
                                if (val == null || val.trim().isEmpty) {
                                  return _l(
                                    langProvider,
                                    en: 'Please select your university or institute',
                                    ar: 'يرجى اختيار الجامعة أو المعهد',
                                    ku: 'تکایە زانکۆ یان پەیمانگە دیاریبکە',
                                  );
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 14),

                            // Department / Major Selector
                            TextFormField(
                              controller: _departmentController,
                              readOnly: true,
                              onTap: _selectDepartment,
                              decoration: InputDecoration(
                                labelText: t('select_department'),
                                hintText: _universityController.text.isEmpty
                                    ? _l(
                                        langProvider,
                                        en: 'Select university first or tap...',
                                        ar: 'اختر الجامعة أولاً أو انقر...',
                                        ku: 'سەرەتا زانکۆ دیاریبکە یان کلیک بکە...',
                                      )
                                    : _l(
                                        langProvider,
                                        en: 'Tap to select department...',
                                        ar: 'انقر لاختيار القسم العلمي...',
                                        ku: 'کلیک بکە بۆ دیاریکردنی بەشی زانستی...',
                                      ),
                                prefixIcon: const Icon(
                                  Icons.account_tree_outlined,
                                ),
                                suffixIcon: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (_departmentController.text.isNotEmpty)
                                      IconButton(
                                        icon: const Icon(Icons.clear, size: 18),
                                        onPressed: () {
                                          setState(
                                            () => _departmentController.clear(),
                                          );
                                        },
                                      ),
                                    const Icon(
                                      Icons.arrow_drop_down_rounded,
                                      size: 28,
                                    ),
                                    const SizedBox(width: 8),
                                  ],
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              validator: (val) {
                                if (val == null || val.trim().isEmpty) {
                                  return _l(
                                    langProvider,
                                    en: 'Please select your department or major',
                                    ar: 'يرجى اختيار القسم أو التخصص',
                                    ku: 'تکایە بەش یان پسپۆڕی دیاریبکە',
                                  );
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 14),

                            // City Dropdown Select (5 Kurdish Cities)
                            DropdownButtonFormField<String>(
                              initialValue: _selectedCityKey,
                              decoration: InputDecoration(
                                labelText: t('select_city'),
                                prefixIcon: const Icon(
                                  Icons.location_city_outlined,
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              items: _kurdishCities.map((cityKey) {
                                return DropdownMenuItem<String>(
                                  value: cityKey,
                                  child: Text(t(cityKey)),
                                );
                              }).toList(),
                              onChanged: (val) {
                                if (val != null) {
                                  setState(() => _selectedCityKey = val);
                                }
                              },
                            ),
                            const SizedBox(height: 14),

                            // Email Input
                            TextFormField(
                              controller: _emailController,
                              keyboardType: TextInputType.emailAddress,
                              textInputAction: TextInputAction.next,
                              decoration: InputDecoration(
                                labelText: t('email'),
                                hintText: 'student@zanko.edu',
                                prefixIcon: const Icon(Icons.email_outlined),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              validator: (val) {
                                if (val == null || val.trim().isEmpty) {
                                  return _l(
                                    langProvider,
                                    en: 'Please enter your email',
                                    ar: 'يرجى إدخال بريدك الإلكتروني',
                                    ku: 'تکایە ئیمەیڵ بنووسە',
                                  );
                                }
                                final emailRegex = RegExp(
                                  r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$',
                                );
                                if (!emailRegex.hasMatch(val.trim())) {
                                  return _l(
                                    langProvider,
                                    en: 'Please enter a valid email (e.g. student@zanko.edu)',
                                    ar: 'يرجى إدخال بريد إلكتروني صالح (مثال: student@zanko.edu)',
                                    ku: 'تکایە ئیمەیڵێکی دروست بنووسە (نموونە: student@zanko.edu)',
                                  );
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 14),

                            // Password Input
                            TextFormField(
                              controller: _passwordController,
                              obscureText: _obscurePassword,
                              textInputAction: TextInputAction.next,
                              decoration: InputDecoration(
                                labelText: t('password'),
                                prefixIcon: const Icon(Icons.lock_outline),
                                suffixIcon: IconButton(
                                  icon: Icon(
                                    _obscurePassword
                                        ? Icons.visibility_off
                                        : Icons.visibility,
                                  ),
                                  onPressed: () => setState(
                                    () => _obscurePassword = !_obscurePassword,
                                  ),
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              validator: (val) {
                                if (val == null || val.isEmpty) {
                                  return _l(
                                    langProvider,
                                    en: 'Please enter your password',
                                    ar: 'يرجى إدخال كلمة المرور',
                                    ku: 'تکایە وشەی نهێنی بنووسە',
                                  );
                                }
                                if (val.length < 6) {
                                  return _l(
                                    langProvider,
                                    en: 'Password must be at least 6 characters',
                                    ar: 'يجب أن تتكون كلمة المرور من 6 أحرف على الأقل',
                                    ku: 'وشەی نهێنی پێویستە لانی کەم ٦ پیت بێت',
                                  );
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 14),

                            // Confirm Password Input
                            TextFormField(
                              controller: _confirmPasswordController,
                              obscureText: _obscureConfirmPassword,
                              textInputAction: TextInputAction.done,
                              decoration: InputDecoration(
                                labelText: t('confirm_password'),
                                prefixIcon: const Icon(
                                  Icons.lock_reset_rounded,
                                ),
                                suffixIcon: IconButton(
                                  icon: Icon(
                                    _obscureConfirmPassword
                                        ? Icons.visibility_off
                                        : Icons.visibility,
                                  ),
                                  onPressed: () => setState(
                                    () => _obscureConfirmPassword =
                                        !_obscureConfirmPassword,
                                  ),
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              validator: (val) {
                                if (val == null || val.isEmpty) {
                                  return _l(
                                    langProvider,
                                    en: 'Please confirm your password',
                                    ar: 'يرجى تأكيد كلمة المرور',
                                    ku: 'تکایە وشەی نهێنی دووبارە بکەرەوە',
                                  );
                                }
                                if (val != _passwordController.text) {
                                  return _l(
                                    langProvider,
                                    en: 'Passwords do not match',
                                    ar: 'كلمة المرور غير متطابقة',
                                    ku: 'وشەی نهێنی یەکناگرێتەوە',
                                  );
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 12),

                            // Terms & Conditions Checkbox (Aqarat Style)
                            Row(
                              children: [
                                Checkbox(
                                  value: _agreedToTerms,
                                  onChanged: (val) => setState(
                                    () => _agreedToTerms = val ?? false,
                                  ),
                                  activeColor: theme.colorScheme.primary,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                ),
                                Expanded(
                                  child: GestureDetector(
                                    onTap: () => setState(
                                      () => _agreedToTerms = !_agreedToTerms,
                                    ),
                                    child: Text(
                                      t('terms_agree'),
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: theme.colorScheme.onSurface
                                            .withValues(alpha: 0.8),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),

                            // Submit Button
                            SizedBox(
                              width: double.infinity,
                              height: 52,
                              child: ElevatedButton(
                                onPressed: _isLoading ? null : _submitRegister,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: theme.colorScheme.primary,
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  elevation: 2,
                                ),
                                child: _isLoading
                                    ? const SizedBox(
                                        width: 24,
                                        height: 24,
                                        child: CircularProgressIndicator(
                                          color: Colors.white,
                                          strokeWidth: 2.5,
                                        ),
                                      )
                                    : Text(
                                        _l(
                                          langProvider,
                                          en: 'Register',
                                          ar: 'تسجيل',
                                          ku: 'تۆمارکردن',
                                        ),
                                        style: const TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                              ),
                            ),
                            const SizedBox(height: 16),

                            // Footer link to Login Screen
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  _l(
                                    langProvider,
                                    en: 'Already have an account? ',
                                    ar: 'لديك حساب بالفعل؟ ',
                                    ku: 'هەژمارت هەیە؟ ',
                                  ),
                                  style: TextStyle(
                                    color: theme.colorScheme.onSurface
                                        .withValues(alpha: 0.7),
                                  ),
                                ),
                                TextButton(
                                  onPressed: () {
                                    Navigator.pushReplacement(
                                      context,
                                      MaterialPageRoute(
                                        builder: (context) =>
                                            const LoginScreen(),
                                      ),
                                    );
                                  },
                                  child: Text(
                                    _l(
                                      langProvider,
                                      en: 'Sign In',
                                      ar: 'تسجيل الدخول',
                                      ku: 'چوونەژوورەوە',
                                    ),
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: theme.colorScheme.primary,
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
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
