import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Renders an AI (or user) chat message with support for fenced markdown code
/// blocks (```lang ... ```) displayed as syntax-highlighted dark code cards,
/// while preserving RTL/LTR directionality for surrounding text.
class AiMessageContent extends StatelessWidget {
  final String content;
  final TextStyle textStyle;
  final bool isUser;

  const AiMessageContent({
    super.key,
    required this.content,
    required this.textStyle,
    this.isUser = false,
  });

  static final RegExp _rtlRegex = RegExp(r'[\u0600-\u06FF\u0750-\u077F]');
  static final RegExp _codeBlockRegex = RegExp(
    r'```([a-zA-Z0-9_+#.-]*)[ \t]*\r?\n([\s\S]*?)(?:```|$)',
  );

  static bool _isRtlText(String text) => _rtlRegex.hasMatch(text);

  @override
  Widget build(BuildContext context) {
    final matches = _codeBlockRegex.allMatches(content).toList();
    if (matches.isEmpty) {
      return _buildPlainText(content);
    }

    final children = <Widget>[];
    int lastEnd = 0;

    for (final match in matches) {
      if (match.start > lastEnd) {
        final before = content.substring(lastEnd, match.start).trim();
        if (before.isNotEmpty) {
          children.add(_buildPlainText(before));
          children.add(const SizedBox(height: 10));
        }
      }

      final language = (match.group(1) ?? '').trim();
      final code = (match.group(2) ?? '').replaceFirst(RegExp(r'\r?\n$'), '');
      children.add(AiCodeBlockCard(language: language, code: code));

      lastEnd = match.end;
      if (lastEnd < content.length) {
        final remaining = content.substring(lastEnd).trim();
        if (remaining.isNotEmpty) {
          children.add(const SizedBox(height: 10));
        }
      }
    }

    if (lastEnd < content.length) {
      final after = content.substring(lastEnd).trim();
      if (after.isNotEmpty) {
        children.add(_buildPlainText(after));
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: children,
    );
  }

  Widget _buildPlainText(String text) {
    final rtl = _isRtlText(text);
    return Text(
      text,
      textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
      textAlign: rtl ? TextAlign.right : TextAlign.left,
      style: textStyle,
    );
  }
}

/// A dark, rounded, syntax-highlighted code block card with a language header,
/// line-wrap toggle, and one-tap copy button.
class AiCodeBlockCard extends StatefulWidget {
  final String language;
  final String code;

  const AiCodeBlockCard({
    super.key,
    required this.language,
    required this.code,
  });

  @override
  State<AiCodeBlockCard> createState() => _AiCodeBlockCardState();
}

class _AiCodeBlockCardState extends State<AiCodeBlockCard> {
  bool _copied = false;
  bool _wrapLines = false;

  Future<void> _copyCode() async {
    await Clipboard.setData(ClipboardData(text: widget.code));
    HapticFeedback.lightImpact();
    if (!mounted) return;
    setState(() => _copied = true);
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  String _formatLanguageLabel(String raw) {
    final lower = raw.trim().toLowerCase();
    if (lower.isEmpty) return 'Code';
    const aliases = <String, String>{
      'js': 'JavaScript',
      'javascript': 'JavaScript',
      'ts': 'TypeScript',
      'typescript': 'TypeScript',
      'py': 'Python',
      'python': 'Python',
      'java': 'Java',
      'dart': 'Dart',
      'cpp': 'C++',
      'c++': 'C++',
      'c': 'C',
      'cs': 'C#',
      'csharp': 'C#',
      'kt': 'Kotlin',
      'kotlin': 'Kotlin',
      'swift': 'Swift',
      'go': 'Go',
      'golang': 'Go',
      'rs': 'Rust',
      'rust': 'Rust',
      'php': 'PHP',
      'rb': 'Ruby',
      'ruby': 'Ruby',
      'sql': 'SQL',
      'html': 'HTML',
      'css': 'CSS',
      'json': 'JSON',
      'xml': 'XML',
      'yaml': 'YAML',
      'yml': 'YAML',
      'sh': 'Bash',
      'bash': 'Bash',
      'shell': 'Shell',
      'powershell': 'PowerShell',
      'ps1': 'PowerShell',
    };
    if (aliases.containsKey(lower)) return aliases[lower]!;
    return lower[0].toUpperCase() + lower.substring(1);
  }

  @override
  Widget build(BuildContext context) {
    final langLabel = _formatLanguageLabel(widget.language);
    const baseCodeStyle = TextStyle(
      fontFamily: 'monospace',
      fontFamilyFallback: ['JetBrains Mono', 'Fira Code', 'Consolas', 'monospace'],
      fontSize: 12.5,
      height: 1.55,
      color: Color(0xFFE6EDF3),
    );

    final highlightedSpan = _CodeSyntaxHighlighter.highlight(
      widget.code,
      baseCodeStyle,
    );

    return Directionality(
      textDirection: TextDirection.ltr,
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: const Color(0xFF141414),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.08),
            width: 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 10, 6),
              child: Row(
                children: [
                  const Icon(
                    Icons.code_rounded,
                    size: 16,
                    color: Color(0xFF9CA3AF),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      langLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: Color(0xFFE5E7EB),
                      ),
                    ),
                  ),
                  Tooltip(
                    message: _wrapLines ? 'Scroll horizontally' : 'Wrap lines',
                    child: InkWell(
                      onTap: () => setState(() => _wrapLines = !_wrapLines),
                      borderRadius: BorderRadius.circular(6),
                      child: Padding(
                        padding: const EdgeInsets.all(6),
                        child: Icon(
                          Icons.keyboard_tab_rounded,
                          size: 16,
                          color: _wrapLines
                              ? const Color(0xFF79C0FF)
                              : const Color(0xFF9CA3AF),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Tooltip(
                    message: _copied ? 'Copied' : 'Copy code',
                    child: InkWell(
                      onTap: _copyCode,
                      borderRadius: BorderRadius.circular(6),
                      child: Padding(
                        padding: const EdgeInsets.all(6),
                        child: Icon(
                          _copied ? Icons.check_rounded : Icons.copy_rounded,
                          size: 16,
                          color: _copied
                              ? const Color(0xFF7EE787)
                              : const Color(0xFF9CA3AF),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 2, 14, 14),
              child: _wrapLines
                  ? SelectableText.rich(highlightedSpan)
                  : SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: SelectableText.rich(highlightedSpan),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Lightweight, zero-dependency syntax highlighter for common programming
/// languages (Java, Python, Dart, JS/TS, C/C++/C#, SQL, etc.).
class _CodeSyntaxHighlighter {
  static const Color _keywordColor = Color(0xFFD2A8FF);
  static const Color _typeColor = Color(0xFF79C0FF);
  static const Color _stringColor = Color(0xFF7EE787);
  static const Color _numberColor = Color(0xFFD19A66);
  static const Color _commentColor = Color(0xFF8B949E);
  static const Color _memberColor = Color(0xFFE5C07B);
  static const Color _annotationColor = Color(0xFFE5C07B);

  static const Set<String> _keywords = {
    'abstract', 'as', 'async', 'await', 'break', 'case', 'catch', 'class',
    'const', 'continue', 'default', 'def', 'del', 'delete', 'do', 'elif',
    'else', 'enum', 'except', 'export', 'extends', 'false', 'final', 'finally',
    'for', 'from', 'fun', 'function', 'global', 'if', 'implements', 'import',
    'in', 'interface', 'is', 'lambda', 'late', 'let', 'new', 'nil', 'none',
    'None', 'not', 'null', 'or', 'and', 'override', 'package', 'pass',
    'private', 'protected', 'public', 'raise', 'return', 'self', 'static',
    'struct', 'super', 'switch', 'this', 'throw', 'throws', 'true', 'True',
    'False', 'try', 'typedef', 'using', 'val', 'var', 'void', 'while',
    'with', 'yield', 'select', 'SELECT', 'FROM', 'WHERE', 'INSERT', 'INTO',
    'VALUES', 'UPDATE', 'SET', 'DELETE', 'CREATE', 'TABLE', 'JOIN', 'ON',
    'ORDER', 'BY', 'GROUP', 'AS', 'AND', 'OR', 'NOT',
  };

  static const Set<String> _primitiveTypes = {
    'int', 'double', 'float', 'bool', 'boolean', 'char', 'byte', 'short',
    'long', 'string', 'String', 'List', 'Map', 'Set', 'Future', 'Stream',
    'Widget', 'BuildContext', 'State', 'System', 'Object', 'Integer',
    'Double', 'Boolean', 'Array', 'print', 'println', 'console',
  };

  static final RegExp _tokenRegex = RegExp(
    r'('
    r'//[^\n]*' // Single-line comment //
    r'|/\*[\s\S]*?\*/' // Multi-line comment /* */
    r'|#[^\n]*' // Hash comment #
    r'|--[^\n]*' // SQL comment --
    r'|"""[\s\S]*?"""' // Triple double-quoted string
    r"|'''[\s\S]*?'''" // Triple single-quoted string
    r'|"(?:\\.|[^"\\\n])*"' // Double-quoted string
    r"|'(?:\\.|[^'\\\n])*'" // Single-quoted string
    r'|`(?:\\.|[^`\\])*`' // Backtick template string
    r'|@[a-zA-Z_][a-zA-Z0-9_]*' // Annotations / decorators
    r'|\.[a-zA-Z_][a-zA-Z0-9_]*' // Member access (.out, .println)
    r'|\b0[xX][0-9a-fA-F]+\b' // Hex number
    r'|\b\d+(?:\.\d+)?\b' // Number literal
    r'|\b[a-zA-Z_][a-zA-Z0-9_]*\b' // Identifier / keyword / type
    r')',
  );

  static TextSpan highlight(String code, TextStyle baseStyle) {
    final spans = <TextSpan>[];
    int lastEnd = 0;

    for (final match in _tokenRegex.allMatches(code)) {
      if (match.start > lastEnd) {
        spans.add(
          TextSpan(
            text: code.substring(lastEnd, match.start),
            style: baseStyle,
          ),
        );
      }

      final token = match.group(0)!;
      spans.add(_styleToken(token, code, match.end, baseStyle));
      lastEnd = match.end;
    }

    if (lastEnd < code.length) {
      spans.add(TextSpan(text: code.substring(lastEnd), style: baseStyle));
    }

    return TextSpan(style: baseStyle, children: spans);
  }

  static TextSpan _styleToken(
    String token,
    String fullCode,
    int tokenEnd,
    TextStyle baseStyle,
  ) {
    if (token.startsWith('//') ||
        token.startsWith('/*') ||
        token.startsWith('#') ||
        token.startsWith('--')) {
      return TextSpan(
        text: token,
        style: baseStyle.copyWith(
          color: _commentColor,
          fontStyle: FontStyle.italic,
        ),
      );
    }

    if (token.startsWith('"') ||
        token.startsWith("'") ||
        token.startsWith('`')) {
      return TextSpan(
        text: token,
        style: baseStyle.copyWith(color: _stringColor),
      );
    }

    if (token.startsWith('@')) {
      return TextSpan(
        text: token,
        style: baseStyle.copyWith(color: _annotationColor),
      );
    }

    if (token.startsWith('.')) {
      final isCall =
          tokenEnd < fullCode.length && fullCode[tokenEnd] == '(';
      return TextSpan(
        children: [
          TextSpan(text: '.', style: baseStyle),
          TextSpan(
            text: token.substring(1),
            style: baseStyle.copyWith(
              color: isCall ? _typeColor : _memberColor,
            ),
          ),
        ],
      );
    }

    if (RegExp(r'^\d|^0[xX]').hasMatch(token)) {
      return TextSpan(
        text: token,
        style: baseStyle.copyWith(color: _numberColor),
      );
    }

    if (_keywords.contains(token)) {
      return TextSpan(
        text: token,
        style: baseStyle.copyWith(color: _keywordColor),
      );
    }

    if (_primitiveTypes.contains(token) ||
        RegExp(r'^[A-Z][a-zA-Z0-9_]*$').hasMatch(token)) {
      return TextSpan(
        text: token,
        style: baseStyle.copyWith(color: _typeColor),
      );
    }

    if (tokenEnd < fullCode.length && fullCode[tokenEnd] == '(') {
      return TextSpan(
        text: token,
        style: baseStyle.copyWith(color: _typeColor),
      );
    }

    return TextSpan(text: token, style: baseStyle);
  }
}
