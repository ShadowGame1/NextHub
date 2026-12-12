import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../theme/app_palette.dart';

class ExtLinkText extends StatelessWidget {
  const ExtLinkText(
    this.label,
    this.href, {
    super.key,
    this.fontSize = 11,
    this.baseColor,
    this.linkColor,
  });

  final String label;
  final String href;
  final double fontSize;
  final Color? baseColor;
  final Color? linkColor;

  Future<void> _open() async {
    try {
      await launchUrl(Uri.parse(href), mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: _open,
    child: Text(
      label,
      style: TextStyle(
        fontSize: fontSize,
        height: 1.4,
        fontWeight: FontWeight.w600,
        color: linkColor ?? appPaletteNotifier.value.accent,
        decoration: TextDecoration.underline,
        decorationColor: (linkColor ?? appPaletteNotifier.value.accent)
            .withValues(alpha: .6),
      ),
    ),
  );
}

/// InlineSpan flavor of ExtLinkText: flows inside Text.rich and wraps like
/// ordinary text (Harbor's ExtLink inside help paragraphs).
TextSpan extLinkSpan(
  String label,
  String href, {
  double? fontSize,
  Color? color,
}) {
  Color effective =
      color ?? appPaletteNotifier.value.accent;
  return TextSpan(
    text: label,
    recognizer: TapGestureRecognizer()
      ..onTap = () {
        try {
          launchUrl(Uri.parse(href), mode: LaunchMode.externalApplication);
        } catch (_) {}
      },
    style: TextStyle(
      fontSize: fontSize ?? 11,
      height: 1.4,
      fontWeight: FontWeight.w600,
      color: effective,
      decoration: TextDecoration.underline,
      decorationColor: effective.withValues(alpha: .6),
    ),
  );
}

/// A help line made of plain text and inline links (Harbor's
/// `{t("Free at")} <ExtLink …/>` pattern).
class HelpLine extends StatelessWidget {
  const HelpLine(this.spans, {super.key, this.fontSize = 11});
  final List<InlineSpan> spans;
  final double fontSize;

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      style: TextStyle(
        fontSize: fontSize,
        height: 1.4,
        color: Colors.white.withValues(alpha: .45),
      ),
      children: spans,
    ),
  );
}