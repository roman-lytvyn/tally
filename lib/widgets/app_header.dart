import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../theme.dart';
import '../layout.dart';

/// Below this window height a landscape screen gets a slimmer top bar.
const _shortHeight = 560.0;

/// How far from the side of the screen a button clears a round corner.
const _cornerClearance = 40.0;

/// The top bar every screen with a way back shares: the same height everywhere,
/// its colour running under the status bar and to the side edges, with the
/// contents kept clear of cutouts.
class AppHeader extends StatelessWidget {
  final AppTheme theme;
  final Widget back;
  final Widget title;
  final List<Widget> actions;

  const AppHeader({super.key, required this.theme, required this.back, required this.title, this.actions = const []});

  /// The size of the round buttons on the bar.
  static double buttonSize(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    if (size.shortestSide >= 600) return 56;
    return size.height < _shortHeight && isWideLayout(size) ? 40 : 44;
  }

  @override
  Widget build(BuildContext context) {
    final button = buttonSize(context);
    // A phone on its side with cutouts has corners round enough to reach into
    // the bar, so on iOS the buttons stay further from them.
    final inset = MediaQuery.paddingOf(context);
    final rounded = isIosApp && button < 44 && inset.horizontal > 0;
    final tablet = MediaQuery.sizeOf(context).shortestSide >= 600;
    double edge(double safe) => rounded ? math.max(14, _cornerClearance - safe) : tablet ? 24 : 14;
    return DecoratedBox(
      key: const ValueKey('header'),
      decoration: BoxDecoration(color: theme.bg2, border: Border(bottom: BorderSide(color: theme.bdr))),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
              edge(inset.left), button < 44 ? 4 : 8, edge(inset.right), button < 44 ? 4 : 8),
          child: SizedBox(
            height: button,
            child: Row(children: [
              back,
              const SizedBox(width: 12),
              Expanded(child: title),
              for (final action in actions) ...[const SizedBox(width: 8), action],
            ]),
          ),
        ),
      ),
    );
  }
}

/// A round button with an icon, as big as a fingertip. [label] names it to
/// screen readers.
class HeaderButton extends StatelessWidget {
  final AppTheme theme;
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const HeaderButton({super.key, required this.theme, required this.icon, required this.label, required this.onTap});

  /// The way back, or out of a game.
  const HeaderButton.back({Key? key, required AppTheme theme, required String label, required VoidCallback onTap})
      : this(key: key ?? const ValueKey('header.back'), theme: theme, icon: Icons.arrow_back, label: label, onTap: onTap);

  @override
  Widget build(BuildContext context) {
    final size = AppHeader.buttonSize(context);
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(color: theme.surf2, shape: BoxShape.circle),
          child: Icon(icon, size: size * 0.52, color: theme.tx),
        ),
      ),
    );
  }
}

/// The name of a screen, left-aligned on the bar and shrunk if it is long.
class HeaderTitle extends StatelessWidget {
  final AppTheme theme;
  final String text;

  const HeaderTitle({super.key, required this.theme, required this.text});

  @override
  Widget build(BuildContext context) {
    final large = MediaQuery.sizeOf(context).shortestSide >= 600;
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(text, maxLines: 1,
            style: TextStyle(fontSize: large ? 26 : 20, fontWeight: FontWeight.w800, color: theme.tx)),
      ),
    );
  }
}
