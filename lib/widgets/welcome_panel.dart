import 'package:flutter/material.dart';
import '../l10n.dart';
import '../theme.dart';

/// The presentation beside the start screen in landscape: the name of the
/// game, what the app does for the players, and the footer last.
class WelcomePanel extends StatelessWidget {
  final AppTheme theme;
  final AppStrings strings;

  /// Shown under the text, e.g. links to other screens. On a short window it
  /// stays at the bottom, in view however far the text scrolls.
  final Widget? footer;

  const WelcomePanel({super.key, required this.theme, required this.strings, this.footer});

  AppTheme get t => theme;

  /// Below this height the type shrinks, so the panel fits a phone held
  /// sideways without scrolling.
  static const double _compactHeight = 520;

  @override
  Widget build(BuildContext context) {
    return Stack(children: [
      // The lamp over the table: a soft gold glow in the top corner.
      Positioned.fill(child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0.9, -1.0),
            radius: 1.1,
            colors: [t.acc.withValues(alpha: t.isDark ? 0.16 : 0.12), t.acc.withValues(alpha: 0)],
          ),
        ),
      )),
      SafeArea(
        child: LayoutBuilder(builder: (context, box) {
          final compact = box.maxHeight < _compactHeight;
          final pinned = compact && footer != null;
          final text = LayoutBuilder(builder: (context, area) => SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: area.maxHeight),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: compact ? 20 : 36, vertical: compact ? 12 : 28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _brand(compact),
                      SizedBox(height: compact ? 10 : 18),
                      Text(strings.welcomeTagline, key: const ValueKey('welcome.tagline'),
                          style: TextStyle(fontSize: compact ? 20 : 24, fontWeight: FontWeight.w700, height: 1.2, color: t.acc)),
                      SizedBox(height: compact ? 6 : 10),
                      Text(strings.welcomeDesc,
                          style: TextStyle(fontSize: compact ? 13 : 15, height: 1.4, color: t.tx2)),
                      if (footer != null && !pinned) ...[
                        SizedBox(height: compact ? 8 : 18),
                        footer!,
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ));
          if (!pinned) return text;
          return Column(children: [
            // A phone on its side has room for the text only at a modest size.
            Expanded(child: MediaQuery.withClampedTextScaling(maxScaleFactor: 1.1, child: text)),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
              child: Align(alignment: AlignmentDirectional.centerStart, child: footer),
            ),
          ]);
        }),
      ),
    ]);
  }

  Widget _brand(bool compact) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    // The name is one word on one line, however large the system font is.
    FittedBox(fit: BoxFit.scaleDown, alignment: AlignmentDirectional.centerStart,
        child: Text(strings.appTitle, maxLines: 1, style: TextStyle(fontSize: compact ? 36 : 52,
            fontWeight: FontWeight.w800, letterSpacing: -1.5, height: 1.05, color: t.tx))),
    const SizedBox(height: 6),
    RichText(text: TextSpan(
      style: TextStyle(fontSize: 22, letterSpacing: 8, color: t.tx.withValues(alpha: 0.55)),
      children: const [
        TextSpan(text: '♠'),
        TextSpan(text: '♥', style: TextStyle(color: Color(0xFFE05252))),
        TextSpan(text: '♦', style: TextStyle(color: Color(0xFFE05252))),
        TextSpan(text: '♣'),
      ],
    )),
  ]);
}
