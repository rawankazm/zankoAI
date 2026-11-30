import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:file_picker/file_picker.dart';
import 'package:record/record.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../services/ai_service.dart';
import '../../services/language_provider.dart';

class AudioSummarizerView extends StatefulWidget {
  const AudioSummarizerView({super.key});

  @override
  State<AudioSummarizerView> createState() => _AudioSummarizerViewState();
}

class _AudioSummarizerViewState extends State<AudioSummarizerView> {
  final AudioRecorder _audioRecorder = AudioRecorder();
  final TextEditingController _transcriptController = TextEditingController();
  String? _recordedFilePath;

  static const List<String> allowedAudioExtensions = [
    'mp3',
    'm4a',
    'wav',
    'aac',
    'ogg',
    'opus',
    'flac',
    'amr',
    'wma',
    '3gp',
    'm4b',
    'alac',
    'webm',
  ];

  bool _isRecording = false;
  bool _isLoading = false;
  bool _isSummarizing = false;
  bool _isTranscriptError = false;
  String _summarizedNotes = '';
  String _audioFileName = '';
  int _recordDurationSeconds = 0;
  String _selectedLocaleId = 'ku';
  Timer? _timer;

  String _l(
    LanguageProvider lang, {
    required String en,
    required String ar,
    required String ku,
  }) => lang.isEnglish ? en : (lang.isArabic ? ar : ku);

  @override
  void dispose() {
    _timer?.cancel();
    _audioRecorder.dispose();
    _transcriptController.dispose();
    super.dispose();
  }

  void _startRecording() async {
    final lang = Provider.of<LanguageProvider>(context, listen: false);
    try {
      if (await _audioRecorder.hasPermission()) {
        final tempDir = await getTemporaryDirectory();
        final path =
            '${tempDir.path}/rec_${DateTime.now().millisecondsSinceEpoch}.m4a';

        await _audioRecorder.start(
          const RecordConfig(
            encoder: AudioEncoder.aacLc,
            sampleRate: 44100,
            bitRate: 128000,
            numChannels: 1,
          ),
          path: path,
        );

        setState(() {
          _recordedFilePath = path;
          _isRecording = true;
          _isLoading = false;
          _isTranscriptError = false;
          _audioFileName = _l(
            lang,
            en: 'microphone_audio.m4a',
            ar: 'تسجيل_الميكروفون.m4a',
            ku: 'دەنگی مایکرۆفۆن.m4a',
          );
          _recordDurationSeconds = 0;
          _transcriptController.clear();
        });

        _timer?.cancel();
        _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
          if (mounted) {
            setState(() {
              _recordDurationSeconds++;
            });
          }
        });
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                _l(
                  lang,
                  en: 'Microphone permission denied! 🎙️',
                  ar: 'لم يتم منح إذن الميكروفون! 🎙️',
                  ku: 'ڕێگەپێدانی مایکرۆفۆن نەدراوە! 🎙️',
                ),
              ),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _l(
                lang,
                en: 'Audio recording error: $e',
                ar: 'خطأ في تسجيل الصوت: $e',
                ku: 'هەڵە لە تۆمارکردنی دەنگ: $e',
              ),
            ),
          ),
        );
      }
    }
  }

  void _stopRecording() async {
    final lang = Provider.of<LanguageProvider>(context, listen: false);
    _timer?.cancel();
    setState(() {
      _isRecording = false;
      _isLoading = true;
      _isTranscriptError = false;
      _transcriptController.clear();
    });

    try {
      final path = await _audioRecorder.stop();
      final filePathToUse = path ?? _recordedFilePath;

      Uint8List? recordedBytes;
      if (filePathToUse != null) {
        final file = File(filePathToUse);
        if (await file.exists()) {
          recordedBytes = await file.readAsBytes();
        }
      }

      if (!mounted) return;
      if (recordedBytes == null || recordedBytes.length < 300) {
        setState(() {
          _isTranscriptError = true;
          _transcriptController.text = _l(
            lang,
            en: 'Audio was too short. Please speak a bit longer and try again.',
            ar: 'كان الصوت قصيراً جداً، يرجى التحدث لفترة أطول والمحاولة مرة أخرى.',
            ku: 'دەنگەکە زۆر کورت بوو، تکایە کەمێک زیاتر قسە بکە و دووبارە تاقی بکەرەوە.',
          );
        });
        return;
      }

      final aiService = Provider.of<AiService>(context, listen: false);
      final transcript = await aiService.transcribeAudio(
        recordedBytes,
        _audioFileName,
        mimeType: 'audio/mp4',
        language: _selectedLocaleId,
      );

      setState(() {
        _isTranscriptError = transcript.isEmpty;
        _transcriptController.text = transcript.isNotEmpty
            ? transcript
            : _l(
                lang,
                en: 'Could not fully recognize the audio. Please make sure the audio is clear and try again.',
                ar: 'تعذر التعرف على الصوت بالكامل. يرجى التأكد من وضوح الصوت والمحاولة مرة أخرى.',
                ku: 'نەتوانرا دەنگەکە بە تەواوی بناسرێتەوە. تکایە دڵنیابە دەنگەکە ڕوونە و دووبارە تاقی بکەرەوە.',
              );
      });
    } catch (_) {
      setState(() {
        _isTranscriptError = true;
        _transcriptController.text = _l(
          lang,
          en: 'An error occurred while connecting to AI. Please check your internet connection.',
          ar: 'حدث خطأ أثناء الاتصال بالذكاء الاصطناعي. يرجى التحقق من اتصالك بالإنترنت.',
          ku: 'هەڵەیەک ڕوویدا لە کاتی پەیوەندی بە ژیری دەستکرد. تکایە ئینتەرنێتەکەت بپشکنە.',
        );
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _pickAudioFile() async {
    final lang = Provider.of<LanguageProvider>(context, listen: false);
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: allowedAudioExtensions,
        withData: true,
      );

      if (result != null && result.files.isNotEmpty) {
        final file = result.files.single;
        final fileName = file.name;
        final dotIndex = fileName.lastIndexOf('.');
        final ext = dotIndex != -1
            ? fileName.substring(dotIndex + 1).toLowerCase()
            : '';

        // Strict extension validation: explicitly block PDFs and any non-audio files
        if (!allowedAudioExtensions.contains(ext)) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Row(
                  children: [
                    const Icon(
                      Icons.warning_amber_rounded,
                      color: Colors.white,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _l(
                          lang,
                          en: 'Please select only an audio file (e.g., MP3, M4A, WAV, AAC, OGG...), not PDF or other files!',
                          ar: 'يرجى اختيار ملف صوتي فقط (مثل MP3, M4A, WAV, AAC, OGG...) وليس PDF أو ملفات أخرى!',
                          ku: 'تکایە تەنها فایلی تۆمارکراوی دەنگ هەڵبژێرە (وەک MP3, M4A, WAV, AAC, OGG...) نەک PDF یان فایلی تر!',
                        ),
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
                backgroundColor: Colors.red.shade700,
                behavior: SnackBarBehavior.floating,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            );
          }
          return;
        }

        Uint8List? bytes = file.bytes;
        if (bytes == null && file.path != null) {
          try {
            final localFile = File(file.path!);
            if (await localFile.exists()) {
              bytes = await localFile.readAsBytes();
            }
          } catch (_) {}
        }

        if (bytes == null || bytes.isEmpty) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  _l(
                    lang,
                    en: 'The file is empty or could not be read.',
                    ar: 'الملف فارغ أو تعذر قراءته.',
                    ku: 'فایلەکە بەتاڵە یان نەتوانرا بخوێندرێتەوە.',
                  ),
                ),
              ),
            );
          }
          return;
        }

        if (!mounted) return;
        final aiService = Provider.of<AiService>(context, listen: false);
        setState(() {
          _audioFileName = file.name;
          _isLoading = true;
          _isTranscriptError = false;
          _summarizedNotes = '';
          _transcriptController.clear();
        });

        String mime = 'audio/mp4';
        if (ext == 'wav') {
          mime = 'audio/wav';
        } else if (ext == 'mp3') {
          mime = 'audio/mpeg';
        } else if (ext == 'aac') {
          mime = 'audio/aac';
        } else if (ext == 'ogg' || ext == 'opus') {
          mime = 'audio/ogg';
        } else if (ext == 'flac') {
          mime = 'audio/flac';
        } else if (ext == 'amr') {
          mime = 'audio/amr';
        } else if (ext == '3gp') {
          mime = 'audio/3gpp';
        } else if (ext == 'webm') {
          mime = 'audio/webm';
        }

        final transcript = await aiService.transcribeAudio(
          bytes,
          file.name,
          mimeType: mime,
          language: _selectedLocaleId,
        );

        setState(() {
          _isTranscriptError = transcript.isEmpty;
          _transcriptController.text = transcript.isNotEmpty
              ? transcript
              : _l(
                  lang,
                  en: 'Could not fully recognize the audio. Please make sure the audio file contains clear speech.',
                  ar: 'تعذر التعرف على الصوت بالكامل. يرجى التأكد من أن الملف الصوتي يحتوي على كلام واضح.',
                  ku: 'نەتوانرا دەنگەکە بە تەواوی بناسرێتەوە. تکایە دڵنیابە فایلی دەنگییەکە قسەکردنی تێدایە و ڕوونە.',
                );
          _isLoading = false;
        });
      }
    } catch (e) {
      setState(() {
        _isLoading = false;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _l(
                lang,
                en: 'Error loading audio file: $e',
                ar: 'خطأ في تحميل الملف الصوتي: $e',
                ku: 'هەڵە لە بارکردنی فایلی دەنگی: $e',
              ),
            ),
          ),
        );
      }
    }
  }

  Future<void> _generateSummary() async {
    final lang = Provider.of<LanguageProvider>(context, listen: false);
    final text = _transcriptController.text.trim();
    if (text.isEmpty) return;

    setState(() {
      _isSummarizing = true;
    });

    try {
      final aiService = Provider.of<AiService>(context, listen: false);
      final summary = await aiService.summarizeAudio(
        _audioFileName.isNotEmpty
            ? _audioFileName
            : _l(
                lang,
                en: 'Audio Recording',
                ar: 'تسجيل صوتي',
                ku: 'تۆماری دەنگ',
              ),
        text,
      );
      if (mounted) {
        setState(() {
          _summarizedNotes = summary;
          _isSummarizing = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isSummarizing = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _l(
                lang,
                en: 'Error generating summary: $e',
                ar: 'خطأ في إنشاء الملخص: $e',
                ku: 'هەڵە لە دروستکردنی پوختە: $e',
              ),
            ),
          ),
        );
      }
    }
  }

  String _formatDuration(int seconds) {
    final m = (seconds ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  void _copyText([String? customText]) {
    final lang = Provider.of<LanguageProvider>(context, listen: false);
    final textToCopy = customText ?? _transcriptController.text.trim();
    if (textToCopy.isEmpty) return;
    Clipboard.setData(ClipboardData(text: textToCopy));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.check_circle, color: Colors.greenAccent),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                _l(
                  lang,
                  en: 'Text copied successfully! 📋',
                  ar: 'تم نسخ النص بنجاح! 📋',
                  ku: 'دەقەکە بە سەرکەوتوویی لەبەرگیرایەوە! 📋',
                ),
              ),
            ),
          ],
        ),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _shareText([String? customText]) {
    final lang = Provider.of<LanguageProvider>(context, listen: false);
    final textToShare = customText ?? _transcriptController.text.trim();
    if (textToShare.isEmpty) return;
    Share.share(
      textToShare,
      subject: _l(
        lang,
        en: 'Transcribed Audio Text - ZankoAI',
        ar: 'نص الصوت المفرغ - ZankoAI',
        ku: 'دەقی وەرگێڕدراوی دەنگ - ZankoAI',
      ),
    );
  }

  void _clearText() {
    setState(() {
      _transcriptController.clear();
      _isTranscriptError = false;
      _audioFileName = '';
      _recordDurationSeconds = 0;
      _summarizedNotes = '';
    });
  }

  @override
  Widget build(BuildContext context) {
    final lang = Provider.of<LanguageProvider>(context);
    String t(String key) => lang.translate(key);
    final theme = Theme.of(context);

    final String title = t('audio_summarizer_title');
    final String infoText = t('audio_summarizer_info');
    final String pickButtonText = t('audio_summarizer_upload_btn');

    final bool hasText =
        _transcriptController.text.trim().isNotEmpty && !_isTranscriptError;

    return Directionality(
      textDirection: lang.textDirection,
      child: Scaffold(
        appBar: AppBar(title: Text(title)),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Info Banner
              Card(
                elevation: 0,
                color: theme.colorScheme.primaryContainer.withValues(
                  alpha: 0.15,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(14.0),
                  child: Row(
                    children: [
                      Icon(
                        Icons.mic_none_rounded,
                        color: theme.colorScheme.primary,
                        size: 32,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text(
                          infoText,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: theme.colorScheme.onSurfaceVariant,
                            height: 1.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Language Selector Chips
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    ChoiceChip(
                      label: Text(
                        _l(
                          lang,
                          en: 'Auto',
                          ar: 'تلقائي (Auto)',
                          ku: 'خۆکار (Auto)',
                        ),
                        style: const TextStyle(fontSize: 12),
                      ),
                      selected: _selectedLocaleId == 'auto',
                      onSelected: (val) {
                        if (val) setState(() => _selectedLocaleId = 'auto');
                      },
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: Text(
                        _l(
                          lang,
                          en: 'Kurdish / Persian',
                          ar: 'كردي / فارسي',
                          ku: 'کوردی / فارسی',
                        ),
                        style: const TextStyle(fontSize: 12),
                      ),
                      selected: _selectedLocaleId == 'ku',
                      onSelected: (val) {
                        if (val) setState(() => _selectedLocaleId = 'ku');
                      },
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: const Text(
                        'العربية',
                        style: TextStyle(fontSize: 12),
                      ),
                      selected: _selectedLocaleId == 'ar',
                      onSelected: (val) {
                        if (val) setState(() => _selectedLocaleId = 'ar');
                      },
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: const Text(
                        'English',
                        style: TextStyle(fontSize: 12),
                      ),
                      selected: _selectedLocaleId == 'en',
                      onSelected: (val) {
                        if (val) setState(() => _selectedLocaleId = 'en');
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Recorder UI
              Center(
                child: Column(
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 300),
                      width: 96,
                      height: 96,
                      decoration: BoxDecoration(
                        color: _isRecording
                            ? Colors.red.withValues(alpha: 0.18)
                            : theme.colorScheme.primary.withValues(alpha: 0.08),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: _isRecording
                              ? Colors.red
                              : theme.colorScheme.primary,
                          width: _isRecording ? 3.5 : 2,
                        ),
                        boxShadow: _isRecording
                            ? [
                                BoxShadow(
                                  color: Colors.red.withValues(alpha: 0.4),
                                  blurRadius: 18,
                                  spreadRadius: 4,
                                ),
                              ]
                            : null,
                      ),
                      child: IconButton(
                        icon: Icon(
                          _isRecording ? Icons.stop_rounded : Icons.mic_rounded,
                          size: 46,
                          color: _isRecording
                              ? Colors.red
                              : theme.colorScheme.primary,
                        ),
                        onPressed: _isRecording
                            ? _stopRecording
                            : _startRecording,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      _isRecording
                          ? _l(
                              lang,
                              en: 'Recording: ${_formatDuration(_recordDurationSeconds)}',
                              ar: 'جارٍ التسجيل: ${_formatDuration(_recordDurationSeconds)}',
                              ku: 'تۆمارکردن: ${_formatDuration(_recordDurationSeconds)}',
                            )
                          : t('audio_summarizer_tap_record'),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: _isRecording ? Colors.red : Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              Center(
                child: Text(
                  _l(lang, en: 'OR', ar: 'أو', ku: 'یان'),
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: theme.colorScheme.primary.withValues(alpha: 0.6),
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // Pick Audio File
              SizedBox(
                width: double.maxFinite,
                child: OutlinedButton.icon(
                  onPressed: _isLoading ? null : _pickAudioFile,
                  icon: const Icon(Icons.audio_file_rounded),
                  label: Text(pickButtonText),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),

              if (_audioFileName.isNotEmpty) ...[
                const SizedBox(height: 12),
                Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.teal.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.music_note_rounded,
                          color: Colors.teal,
                          size: 18,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          _audioFileName,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: Colors.teal,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 24),

              // Loading Indicator
              if (_isLoading) ...[
                Card(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(24.0),
                    child: Column(
                      children: [
                        const CircularProgressIndicator(strokeWidth: 3),
                        const SizedBox(height: 16),
                        Text(
                          t('audio_summarizer_loading'),
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),
              ],

              // RESULT: Transcribed Text Box
              if (_transcriptController.text.isNotEmpty && !_isLoading) ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Icon(
                            hasText
                                ? Icons.text_snippet_rounded
                                : Icons.info_outline_rounded,
                            color: hasText
                                ? theme.colorScheme.primary
                                : Colors.amber,
                            size: 22,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              hasText
                                  ? _l(
                                      lang,
                                      en: 'Transcript:',
                                      ar: 'النص المفرغ:',
                                      ku: 'دەقی دەنگەکە:',
                                    )
                                  : _l(
                                      lang,
                                      en: 'Note:',
                                      ar: 'ملاحظة:',
                                      ku: 'تێبینی:',
                                    ),
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (hasText)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.copy_rounded, size: 20),
                            tooltip: _l(
                              lang,
                              en: 'Copy',
                              ar: 'نسخ',
                              ku: 'لەبەرگرتنەوە',
                            ),
                            onPressed: _copyText,
                          ),
                          IconButton(
                            icon: const Icon(Icons.share_rounded, size: 20),
                            tooltip: _l(
                              lang,
                              en: 'Share',
                              ar: 'مشاركة',
                              ku: 'هاوبەشکردن',
                            ),
                            onPressed: _shareText,
                          ),
                          IconButton(
                            icon: const Icon(
                              Icons.delete_outline_rounded,
                              size: 20,
                              color: Colors.redAccent,
                            ),
                            tooltip: _l(
                              lang,
                              en: 'Clear',
                              ar: 'مسح',
                              ku: 'سڕینەوە',
                            ),
                            onPressed: _clearText,
                          ),
                        ],
                      ),
                  ],
                ),
                const SizedBox(height: 10),

                Card(
                  elevation: 2,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextField(
                          controller: _transcriptController,
                          maxLines: null,
                          style: const TextStyle(fontSize: 14.5, height: 1.7),
                          decoration: InputDecoration(
                            border: InputBorder.none,
                            hintText: _l(
                              lang,
                              en: 'Transcribed text will appear here...',
                              ar: 'سيظهر النص المفرغ هنا...',
                              ku: 'دەقی دەنگەکە لێرە دەردەکەوێت...',
                            ),
                          ),
                        ),
                        if (hasText) ...[
                          const Divider(height: 24),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  _l(
                                    lang,
                                    en: '${_transcriptController.text.trim().split(RegExp(r'\s+')).length} words | ${_transcriptController.text.length} chars',
                                    ar: '${_transcriptController.text.trim().split(RegExp(r'\s+')).length} كلمة | ${_transcriptController.text.length} حرف',
                                    ku: '${_transcriptController.text.trim().split(RegExp(r'\s+')).length} وشە | ${_transcriptController.text.length} پیت',
                                  ),
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: Colors.grey.shade600,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: _copyText,
                                  icon: const Icon(
                                    Icons.copy_rounded,
                                    size: 16,
                                  ),
                                  label: Text(
                                    _l(
                                      lang,
                                      en: 'Copy',
                                      ar: 'نسخ',
                                      ku: 'لەبەرگرتنەوە',
                                    ),
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 10,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: ElevatedButton.icon(
                                  onPressed: _shareText,
                                  icon: const Icon(
                                    Icons.share_rounded,
                                    size: 16,
                                  ),
                                  label: Text(
                                    _l(
                                      lang,
                                      en: 'Share',
                                      ar: 'مشاركة',
                                      ku: 'هاوبەشکردن',
                                    ),
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                  style: ElevatedButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 10,
                                    ),
                                    backgroundColor: theme.colorScheme.primary,
                                    foregroundColor: Colors.white,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          SizedBox(
                            width: double.maxFinite,
                            child: ElevatedButton.icon(
                              onPressed: _isSummarizing
                                  ? null
                                  : _generateSummary,
                              icon: _isSummarizing
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Icon(
                                      Icons.auto_awesome_rounded,
                                      size: 18,
                                    ),
                              label: Text(
                                _isSummarizing
                                    ? _l(
                                        lang,
                                        en: 'Summarizing lecture...',
                                        ar: 'جارٍ تلخيص المحاضرة...',
                                        ku: 'خەریکی پوختەکردنی وانەکەیە...',
                                      )
                                    : lang.translate(
                                        'audio_summarizer_summary_btn',
                                      ),
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              style: ElevatedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 12,
                                ),
                                backgroundColor: const Color(0xFF7C3AED),
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                if (_summarizedNotes.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  Card(
                    elevation: 3,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                    color: theme.brightness == Brightness.dark
                        ? const Color(0xFF1E1B4B)
                        : const Color(0xFFF5F3FF),
                    child: Padding(
                      padding: const EdgeInsets.all(18.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.auto_awesome_rounded,
                                      color: Color(0xFF7C3AED),
                                      size: 22,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        _l(
                                          lang,
                                          en: 'Key Lecture Summary (AI) 🎙️',
                                          ar: 'ملخص المحاضرة الرئيسي (AI) 🎙️',
                                          ku: 'پوختەی سەرەکی وانە (AI Summary) 🎙️',
                                        ),
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 15,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    icon: const Icon(
                                      Icons.copy_rounded,
                                      size: 18,
                                    ),
                                    tooltip: _l(
                                      lang,
                                      en: 'Copy summary',
                                      ar: 'نسخ الملخص',
                                      ku: 'لەبەرگرتنەوەی پوختە',
                                    ),
                                    onPressed: () =>
                                        _copyText(_summarizedNotes),
                                  ),
                                  IconButton(
                                    icon: const Icon(
                                      Icons.share_rounded,
                                      size: 18,
                                    ),
                                    tooltip: _l(
                                      lang,
                                      en: 'Share summary',
                                      ar: 'مشاركة الملخص',
                                      ku: 'هاوبەشکردنی پوختە',
                                    ),
                                    onPressed: () =>
                                        _shareText(_summarizedNotes),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          const Divider(height: 20),
                          SelectableText(
                            _summarizedNotes,
                            style: const TextStyle(fontSize: 14, height: 1.8),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}
