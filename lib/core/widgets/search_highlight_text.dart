import 'package:flutter/material.dart';

/// ويدجت لإبراز وتظليل كلمات البحث في النصوص العربية بدقة ومراعاة التشكيل
/// دون استخدام WidgetSpan لحماية تدفق النص العربي (RTL) من الانعكاس أو التشتت.
class SearchHighlightText extends StatelessWidget {
  const SearchHighlightText({
    super.key,
    required this.text,
    required this.query,
    this.style,
    this.fontFamily,
    this.fontSize = 15,
    this.height = 1.8,
    this.textColor,
    this.highlightColor,
    this.maxLines,
    this.overflow = TextOverflow.ellipsis,
    this.textAlign = TextAlign.start,
  });

  final String text;
  final String query;
  final TextStyle? style;
  final String? fontFamily;
  final double fontSize;
  final double height;
  final Color? textColor;
  final Color? highlightColor;
  final int? maxLines;
  final TextOverflow overflow;
  final TextAlign textAlign;

  static String _arabicWordRegex(String word) {
    final clean = word.replaceAll(RegExp(r'[\u064B-\u065F\u0670]'), '');
    final buffer = StringBuffer();
    for (int i = 0; i < clean.length; i++) {
      final char = clean[i];
      if (char == 'ا' || char == 'أ' || char == 'إ' || char == 'آ') {
        buffer.write('[اأإآ]');
      } else if (char == 'ه' || char == 'ة') {
        buffer.write('[هة]');
      } else if (char == 'ي' || char == 'ى') {
        buffer.write('[يى]');
      } else {
        buffer.write(RegExp.escape(char));
      }
      buffer.write(r'[\u064B-\u065F\u0670]*');
    }
    return buffer.toString();
  }

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final effectiveStyle = style ??
        TextStyle(
          fontFamily: fontFamily,
          fontSize: fontSize,
          height: height,
          color: textColor ?? onSurface,
        );

    final hlColor = highlightColor ??
        (isDark ? const Color(0xFFD4AF67) : const Color(0xFFB8860B));

    final trimmedQuery = query.trim();
    if (trimmedQuery.isEmpty) {
      return Text(
        text,
        textDirection: TextDirection.rtl,
        textAlign: textAlign,
        maxLines: maxLines,
        overflow: overflow,
        style: effectiveStyle,
      );
    }

    final queryWords = trimmedQuery
        .split(RegExp(r'\s+'))
        .map((w) => w.replaceAll(RegExp(r'[\u064B-\u065F\u0670]'), '').trim())
        .where((w) => w.length >= 2)
        .toList();

    if (queryWords.isEmpty) {
      return Text(
        text,
        textDirection: TextDirection.rtl,
        textAlign: textAlign,
        maxLines: maxLines,
        overflow: overflow,
        style: effectiveStyle,
      );
    }

    final patternStr = queryWords.map(_arabicWordRegex).join('|');
    final regExp = RegExp(patternStr, caseSensitive: false);

    final matches = regExp.allMatches(text);
    if (matches.isEmpty) {
      return Text(
        text,
        textDirection: TextDirection.rtl,
        textAlign: textAlign,
        maxLines: maxLines,
        overflow: overflow,
        style: effectiveStyle,
      );
    }

    final spans = <TextSpan>[];
    int lastIndex = 0;
    final hlBg = hlColor.withValues(alpha: isDark ? 0.32 : 0.18);

    for (final match in matches) {
      if (match.start > lastIndex) {
        spans.add(
          TextSpan(
            text: text.substring(lastIndex, match.start),
            style: effectiveStyle,
          ),
        );
      }
      spans.add(
        TextSpan(
          text: text.substring(match.start, match.end),
          style: effectiveStyle.copyWith(
            backgroundColor: hlBg,
            color: hlColor,
            fontWeight: FontWeight.w800,
          ),
        ),
      );
      lastIndex = match.end;
    }

    if (lastIndex < text.length) {
      spans.add(
        TextSpan(
          text: text.substring(lastIndex),
          style: effectiveStyle,
        ),
      );
    }

    return Text.rich(
      TextSpan(children: spans),
      textDirection: TextDirection.rtl,
      textAlign: textAlign,
      maxLines: maxLines,
      overflow: overflow,
    );
  }
}
