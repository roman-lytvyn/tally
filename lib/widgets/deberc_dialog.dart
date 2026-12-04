import 'package:flutter/material.dart';
import '../l10n.dart';
import '../theme.dart';

/// Asks which side made the hand that wins the game on its own. Gives the
/// side's number once confirmed, or null when the question is dismissed.
Future<int?> askDebercWinner(BuildContext context,
        {required AppTheme theme, required AppStrings strings, required List<String> teamNames, int? initial}) =>
    showDialog<int>(
      context: context,
      builder: (_) => _DebercDialog(theme: theme, strings: strings, teamNames: teamNames, initial: initial),
    );

class _DebercDialog extends StatefulWidget {
  final AppTheme theme;
  final AppStrings strings;
  final List<String> teamNames;
  final int? initial;

  const _DebercDialog({required this.theme, required this.strings, required this.teamNames, this.initial});

  @override
  State<_DebercDialog> createState() => _DebercDialogState();
}

class _DebercDialogState extends State<_DebercDialog> {
  late int? _winner = widget.initial;

  AppTheme get t => widget.theme;
  AppStrings get s => widget.strings;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return Dialog(
      backgroundColor: t.bg2,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TweenAnimationBuilder<double>(
                tween: Tween(begin: still ? 1 : 0, end: 1),
                duration: const Duration(milliseconds: 700),
                curve: Curves.elasticOut,
                builder: (_, v, child) => Transform.scale(
                    scale: v, child: Transform.rotate(angle: (1 - v) * 2.4, child: child)),
                child: Text('✦', textAlign: TextAlign.center, style: TextStyle(fontSize: 34, color: t.acc)),
              ),
              Text('${s.deberc}!', textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: t.tx)),
              const SizedBox(height: 4),
              Text(s.debercWho, textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: t.tx2)),
              const SizedBox(height: 14),
              Row(children: [
                for (var i = 0; i < widget.teamNames.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(child: _side(i)),
                ],
              ]),
              const SizedBox(height: 14),
              Row(children: [
                Expanded(child: _button(const ValueKey('deberc.cancel'), s.cancel,
                    color: t.surf, text: t.tx2, onTap: () => Navigator.of(context).pop())),
                const SizedBox(width: 8),
                Expanded(child: _button(const ValueKey('deberc.confirm'), s.confirm,
                    color: t.acc.withValues(alpha: 0.15),
                    gradient: _winner == null ? null : t.ctaGradient,
                    text: _winner == null ? t.tx3 : const Color(0xFF111111),
                    onTap: _winner == null ? null : () => Navigator.of(context).pop(_winner))),
              ]),
            ],
          ),
        ),
      ),
    );
  }

  Widget _side(int i) {
    final on = _winner == i;
    return Semantics(
      button: true,
      selected: on,
      child: GestureDetector(
        key: ValueKey('deberc.side.$i'),
        onTap: () => setState(() => _winner = i),
        child: Container(
          height: 48,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: on ? t.teamDim(i) : t.surf,
            border: Border.all(color: on ? t.teamColor(i) : t.bdr, width: on ? 2 : 1.5),
            borderRadius: BorderRadius.circular(12),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(widget.teamNames[i], maxLines: 1,
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: t.teamColor(i))),
          ),
        ),
      ),
    );
  }

  Widget _button(Key key, String label,
          {required Color color, Gradient? gradient, required Color text, VoidCallback? onTap}) =>
      Semantics(
        button: true,
        enabled: onTap != null,
        child: GestureDetector(
          key: key,
          onTap: onTap,
          child: Container(
            height: 48,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            decoration: BoxDecoration(
              color: gradient == null ? color : null,
              gradient: gradient,
              borderRadius: BorderRadius.circular(12),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(label, maxLines: 1,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: text)),
            ),
          ),
        ),
      );
}
