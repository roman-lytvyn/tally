import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../theme.dart';
import '../l10n.dart';
import '../layout.dart';
import '../models.dart';
import '../scoring.dart';
import '../widgets/app_header.dart';
import '../widgets/entry_panel.dart';
import '../widgets/traditional_score.dart';

class GameScreen extends StatefulWidget {
  final AppTheme theme;
  final AppStrings strings;
  final GameRules rules;
  final List<String> teamNames;
  final int scoreLimit;
  final int players;
  final bool dealerMustPlay;
  final TieRule tieRule;
  /// Each side's baits so far are shown while bait can be penalised.
  final bool showBaits;
  final List<Round> rounds;
  final Tally tally;
  final String scoreStyle;
  final String valueInput;
  final void Function(Round) onAddRound;
  final void Function(int, Round) onReplaceRound;
  final void Function(int) onRemoveRound;
  final VoidCallback onUndo;
  final VoidCallback onBack;
  final VoidCallback onSettings;

  const GameScreen({
    super.key, required this.theme, required this.strings, required this.rules, required this.teamNames,
    required this.scoreLimit, this.players = 4, required this.dealerMustPlay, required this.tieRule, this.showBaits = false, required this.rounds, required this.tally,
    required this.scoreStyle, this.valueInput = 'counters', required this.onAddRound, required this.onReplaceRound,
    required this.onRemoveRound, required this.onUndo,
    required this.onBack, required this.onSettings,
  });

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  bool _entryOpen = false;
  int? _editing;
  // Renewed on every opening so the panel starts from a clean slate. Being
  // global, it carries what has been entered between the popup and the docked
  // column when the window turns.
  GlobalKey _entryKey = GlobalKey();

  AppTheme get t => widget.theme;
  AppStrings get strings => widget.strings;
  List<String> get teamNames => widget.teamNames;
  List<int> get scores => widget.tally.totals;
  int get dealer => widget.tally.dealer;
  List<Round> get rounds => widget.rounds;
  bool get isTraditional => widget.scoreStyle == 'traditional';
  int get sides => teamNames.length;

  void _openEntry([int? index]) => setState(() { _entryOpen = true; _editing = index; _entryKey = GlobalKey(); });

  void _closeEntry() => setState(() { _entryOpen = false; _editing = null; _entryKey = GlobalKey(); });

  void _saveEntry(Round r) {
    final index = _editing;
    _closeEntry();
    if (index == null) {
      widget.onAddRound(r);
    } else {
      widget.onReplaceRound(index, r);
    }
  }

  void _deleteEntry() {
    final index = _editing;
    _closeEntry();
    if (index != null) widget.onRemoveRound(index);
  }

  @override
  Widget build(BuildContext context) {
    final editing = _editing;
    // In landscape the entry panel is a permanent column on the right.
    final wide = isWideLayout(MediaQuery.sizeOf(context));
    // The system Back button closes an open deal first, then leaves the game
    // the way the exit button does.
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (wide ? editing != null : _entryOpen) {
          _closeEntry();
        } else {
          widget.onBack();
        }
      },
      child: Scaffold(
      backgroundColor: t.bg,
      body: SafeArea(
        // The top bar's colour runs under the status bar and, in two panes, to
        // the side edges, so the bar and the panes keep clear of cutouts and
        // buttons themselves.
        top: false,
        left: !wide,
        right: !wide,
        // The popup lies over the game, which stays in place underneath.
        child: wide
            ? Column(children: [
                // The top bar spans both columns.
                _buildHeader(),
                Expanded(child: Padding(padding: EdgeInsets.only(left: MediaQuery.paddingOf(context).left, right: MediaQuery.paddingOf(context).right), child: Row(children: [
                  Expanded(child: _buildScoreColumn(newRoundButton: false)),
                  Container(width: 1, color: t.bdr),
                  _buildDockedEntry(editing),
                ]))),
              ])
            : Stack(children: [
                _buildScoreColumn(newRoundButton: true),
                if (_entryOpen) Positioned.fill(child: _buildEntryPopup(editing)),
              ]),
      ),
      ),
    );
  }

  Widget _buildScoreColumn({required bool newRoundButton}) => LayoutBuilder(builder: (context, box) {
    // On a tall landscape window the score block is drawn slightly larger, but
    // never so much that its type outgrows the entry panel beside it.
    final grow = newRoundButton ? 1.0 : ((box.maxHeight + 64 - 430) / 370 * 0.8 + 1).clamp(1.0, 1.15);
    final column = Column(
      children: [
        if (newRoundButton) _buildHeader(),
        _enlarged(grow, Column(children: [
          _buildScoreSection(),
          if (!isTraditional) _buildProgressBars(),
          // On a short window the entry panel names them instead.
          if (widget.tally.held > 0 && !_shortWindow) _buildHeld(),
        ])),
        Expanded(child: _buildRoundsList(newRoundButton: newRoundButton)),
        if (newRoundButton) _buildNewRound(),
      ],
    );
    // A phone on its side has little height: the type is set a step smaller
    // and a large system font is held back, so the history stays in view.
    if (!_shortWindow) return column;
    final media = MediaQuery.of(context);
    final scale = (media.textScaler.scale(14) / 14).clamp(0.0, 1.1) * 0.9;
    return MediaQuery(data: media.copyWith(textScaler: TextScaler.linear(scale)), child: column);
  });

  /// [child] drawn [factor] times larger across the full width.
  Widget _enlarged(double factor, Widget child) {
    if (factor <= 1.01) return child;
    return LayoutBuilder(builder: (context, box) => SizedBox(
      width: box.maxWidth,
      child: FittedBox(
        fit: BoxFit.fitWidth,
        alignment: Alignment.topCenter,
        child: SizedBox(width: box.maxWidth / factor, child: child),
      ),
    ));
  }

  /// The permanent entry column of the landscape layout. Like the popup it
  /// shrinks whole on a short screen rather than scrolling.
  Widget _buildDockedEntry(int? editing) {
    // On a short window the panel is laid out in two panes and gets more width,
    // still leaving the score and the history a good part of the screen.
    final short = MediaQuery.sizeOf(context).height < _shortHeight;
    final screenWidth = math.min(MediaQuery.sizeOf(context).width, maxWideAppWidth);
    final usable = screenWidth - MediaQuery.paddingOf(context).horizontal;
    var width = short
        ? (usable * 0.58).clamp(_entryTwoPaneWidth, 680.0)
        : (screenWidth * 0.44).clamp(_entryMinWidth, 560.0);
    // The roomier form takes a larger share, as long as the score beside it
    // keeps its room.
    if (short && isMobileApp) {
      width = math.max(width, math.min(usable * 0.7, math.min(usable - _scoreMinWidth, 680.0)));
    }
    return SizedBox(
      width: width,
      // A deal begun here stays open as the popup once the window turns.
      child: Listener(
      onPointerDown: (_) => _entryOpen = true,
      child: ColoredBox(
        color: t.bg,
        child: Padding(
          // A tablet's screen corners are round, so the last row and the
          // right-hand keys stay clear of them.
          padding: MediaQuery.sizeOf(context).shortestSide >= 600
              ? const EdgeInsets.only(right: 12, bottom: 8)
              : EdgeInsets.zero,
          child: SizedBox.expand(
          // The panel is laid out at the column width, so it fills the column
          // at its natural type size, and shrinks whole only on a short screen.
          child: LayoutBuilder(builder: (context, area) => FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.topCenter,
            child: SizedBox(
              width: math.max(area.maxWidth, short ? _entryTwoPaneWidth : _entryMinWidth),
              // A short window gets the panel's full height at any scale: it is
              // laid out as tall as the column is after scaling to fit.
              height: short
                  ? area.maxHeight * math.max(area.maxWidth, _entryTwoPaneWidth) / area.maxWidth
                  : math.max(area.maxHeight * math.max(area.maxWidth, _entryMinWidth) / area.maxWidth,
                      _entryMinHeight),
              child: EntryPanel(
                key: _entryKey,
                docked: true,
                sideBySide: short,
                heldPoints: short && widget.tally.held > 0 ? widget.tally.held : null,
                theme: t, strings: strings, rules: widget.rules, teamNames: teamNames, dealer: dealer,
                firstToBid: (dealer + 1) % sides, dealerMustPlay: widget.dealerMustPlay, tieRule: widget.tieRule,
                valueWheel: widget.valueInput == 'wheel',
                initial: editing != null ? rounds[editing] : null,
                number: editing != null ? editing + 1 : null,
                onCancel: _closeEntry,
                onSave: _saveEntry,
                onDelete: editing != null ? _deleteEntry : null,
              ),
            ),
          )),
        )),
      )),
    );
  }

  Widget _buildNewRound() => Container(
    decoration: BoxDecoration(border: Border(top: BorderSide(color: t.bdr))),
    padding: const EdgeInsets.fromLTRB(18, 11, 18, 18),
    child: GestureDetector(
      onTap: _openEntry,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(gradient: t.ctaGradient, borderRadius: BorderRadius.circular(14)),
        alignment: Alignment.center,
        child: Text(strings.newRound,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Color(0xFF111111))),
      ),
    ),
  );

  /// The narrowest the entry panel is laid out; its rows need this much.
  static const double _entryMinWidth = 360;

  /// The least height the docked panel is laid out at before it shrinks whole.
  static const double _entryMinHeight = 600;

  /// The narrowest the two-pane entry panel is laid out: the form and the keypad.
  static const double _entryTwoPaneWidth = 440;

  /// The room the score and the history keep beside a widened entry panel.
  static const double _scoreMinWidth = 250;

  /// Below this window height the docked entry panel is laid out in two panes.
  static const double _shortHeight = 560;

  /// The panel for entering a deal, at the bottom over a dimmed game. It takes
  /// the height it needs, and on a screen too small for that it shrinks whole,
  /// so it never scrolls.
  Widget _buildEntryPopup(int? editing) => ColoredBox(
    color: Colors.black54,
    child: SafeArea(
      bottom: false,
      child: LayoutBuilder(builder: (context, area) => FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.bottomCenter,
      child: SizedBox(
        width: math.max(area.maxWidth, _entryMinWidth),
        child: EntryPanel(
          key: _entryKey,
          theme: t, strings: strings, rules: widget.rules, teamNames: teamNames, dealer: dealer,
          firstToBid: (dealer + 1) % sides, dealerMustPlay: widget.dealerMustPlay, tieRule: widget.tieRule,
          valueWheel: widget.valueInput == 'wheel',
          initial: editing != null ? rounds[editing] : null,
          number: editing != null ? editing + 1 : null,
          onCancel: _closeEntry,
          onSave: _saveEntry,
          onDelete: editing != null ? _deleteEntry : null,
        ),
      ),
    ))),
  );

  Widget _buildHeader() {
    final size = AppHeader.buttonSize(context);
    return AppHeader(
      theme: t,
      back: HeaderButton.back(theme: t, label: strings.exitBtn, onTap: widget.onBack),
      title: Center(child: Text(strings.appTitle.toUpperCase(),
          maxLines: 1, overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: t.tx2, letterSpacing: 0.5))),
      actions: [
        if (rounds.isNotEmpty)
          HeaderButton(key: const ValueKey('header.undo'), theme: t, icon: Icons.undo_rounded,
              label: strings.undoBtn, onTap: () { _closeEntry(); widget.onUndo(); }),
        Container(
          height: size,
          constraints: BoxConstraints(minWidth: size),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          alignment: Alignment.center,
          decoration: BoxDecoration(border: Border.all(color: t.bdr, width: 1.5),
              borderRadius: BorderRadius.circular(size / 2)),
          child: Text('#${rounds.length + 1}',
              style: TextStyle(fontSize: size > 44 ? 18 : 15, fontWeight: FontWeight.w700, color: t.tx2)),
        ),
        HeaderButton(key: const ValueKey('header.settings'), theme: t, icon: Icons.settings_outlined,
            label: strings.settingsBtn, onTap: widget.onSettings),
      ],
    );
  }

  /// A short landscape window, such as a phone on its side.
  bool get _shortWindow => MediaQuery.sizeOf(context).height < _shortHeight && isWideLayout(MediaQuery.sizeOf(context));

  /// The score in the way picked in the settings.
  Widget _buildScoreSection() => !isTraditional
      ? _buildNumericScores()
      : _shortWindow ? _buildCompactTraditionalScores() : _buildTraditionalScores();

  /// The score sheet on a short window: for each side its name with what is
  /// left at the far edge, and its marks under them.
  Widget _buildCompactTraditionalScores() => Padding(
    padding: const EdgeInsets.fromLTRB(12, 2, 12, 0),
    child: Column(children: List.generate(sides, (i) => Padding(
      key: ValueKey('sheet.$i'),
      padding: const EdgeInsets.only(bottom: 2),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Row(children: [
            Flexible(child: Text(teamNames[i], maxLines: 1, overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: t.teamColor(i)))),
            if (dealer == i) ...[const SizedBox(width: 6), _dealsBadge(i)],
          ])),
          if (_baitsShown(i)) ...[_baitCount(i), const SizedBox(width: 4)],
          _toGo(i),
        ]),
        const SizedBox(height: 2),
        TraditionalScore(changes: [for (final c in widget.tally.changes) c[i]],
            u: 24, noteSize: 12, color: t.teamColor(i)),
        const SizedBox(height: 4),
        _progressBar(i),
      ]),
    ))),
  );

  Widget _dealsBadge(int i) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
    decoration: BoxDecoration(color: t.teamDim(i), borderRadius: BorderRadius.circular(20)),
    child: Text(strings.deals, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: t.teamColor(i))),
  );

  Widget _buildTraditionalScores() => Padding(
    padding: const EdgeInsets.fromLTRB(18, 6, 18, 0),
    child: Column(
      children: List.generate(sides, (i) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Row(children: [
              // A long name gives way to the badges beside it.
              Flexible(child: Text(teamNames[i], maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700,
                      letterSpacing: 0.4, color: t.teamColor(i)))),
              const SizedBox(width: 6),
              AnimatedOpacity(
                duration: const Duration(milliseconds: 200),
                opacity: dealer == i ? 1.0 : 0.0,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 1),
                  decoration: BoxDecoration(color: t.teamDim(i), borderRadius: BorderRadius.circular(20)),
                  child: Text(strings.deals, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800,
                      color: t.teamColor(i), letterSpacing: 0.5)),
                ),
              ),
              if (_baitsShown(i)) ...[const SizedBox(width: 6), _baitCount(i)],
            ])),
            _toGo(i),
          ]),
          const SizedBox(height: 4),
          SizedBox(
            height: 4,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: LinearProgressIndicator(
                value: (scores[i] / widget.scoreLimit).clamp(0.0, 1.0),
                backgroundColor: t.surf2,
                valueColor: AlwaysStoppedAnimation(t.teamColor(i)),
              ),
            ),
          ),
          const SizedBox(height: 4),
          TraditionalScore(changes: [for (final c in widget.tally.changes) c[i]],
              u: sides > 2 ? 22 : 30, color: t.teamColor(i)),
        ]),
      )),
    ),
  );

  Widget _buildNumericScores() => Padding(
    padding: const EdgeInsets.fromLTRB(18, 6, 18, 0),
    child: Column(children: [
      // Every side gets an equal share of the row; a long name shrinks into it.
      Row(children: List.generate(sides, (i) => Expanded(child: Column(children: [
        FittedBox(fit: BoxFit.scaleDown, child: Text(teamNames[i], maxLines: 1,
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700,
                letterSpacing: 0.4, color: t.teamColor(i)))),
        const SizedBox(height: 2),
        FittedBox(fit: BoxFit.scaleDown, child: Row(mainAxisSize: MainAxisSize.min, children: [
          AnimatedOpacity(
            duration: const Duration(milliseconds: 200),
            opacity: dealer == i ? 1.0 : 0.0,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 1),
              decoration: BoxDecoration(color: t.teamDim(i), borderRadius: BorderRadius.circular(20)),
              child: Text(strings.deals, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: t.teamColor(i))),
            ),
          ),
          if (_baitsShown(i)) ...[const SizedBox(width: 4), _baitCount(i)],
        ])),
      ])))),
      const SizedBox(height: 2),
      FittedBox(fit: BoxFit.scaleDown, child: Row(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 0; i < sides; i++) ...[
          if (i > 0) Padding(padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(':', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: t.tx3))),
          Text('${scores[i]}', style: TextStyle(fontSize: sides > 2 ? 40 : _shortWindow ? 42 : 56,
              fontWeight: FontWeight.w800,
              height: 1, letterSpacing: -2, color: _leads(i) ? t.teamColor(i) : t.tx)),
        ],
      ])),
    ]),
  );

  bool _baitsShown(int i) => widget.showBaits && widget.tally.baits.length > i && widget.tally.baits[i] > 0;

  /// How many baits side [i] has towards the penalty.
  Widget _baitCount(int i) => _badge(strings.baitsSoFar(widget.tally.baits[i]), t.danger, t.dangerDim,
      key: ValueKey('baits.$i'));

  /// Whether side [i] is ahead of every other side.
  bool _leads(int i) => [for (var j = 0; j < sides; j++) if (j != i) scores[j]].every((s) => scores[i] > s);

  Widget _buildProgressBars() => Padding(
    padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
    child: Column(children: [
      Row(children: [
        for (var i = 0; i < sides; i++) ...[
          if (i > 0) Container(width: 1, height: 10, color: t.bdr, margin: const EdgeInsets.symmetric(horizontal: 4)),
          Expanded(child: _progressBar(i)),
        ],
      ]),
      const SizedBox(height: 4),
      // Each label has an equal share of the line and shrinks within it.
      Row(children: [
        for (var i = 0; i < sides; i++) ...[
          if (i > 0) const SizedBox(width: 4),
          Expanded(child: Align(
            alignment: i == 0
                ? AlignmentDirectional.centerStart
                : i == sides - 1 ? AlignmentDirectional.centerEnd : AlignmentDirectional.center,
            child: FittedBox(fit: BoxFit.scaleDown, child: _toGo(i)),
          )),
        ],
      ]),
    ]),
  );

  /// A small label with the points side [i] still needs to reach the target;
  /// nothing once it has.
  Widget _toGo(int i) {
    final left = widget.scoreLimit - scores[i];
    if (left <= 0) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: t.teamDim(i), borderRadius: BorderRadius.circular(20)),
      child: Text(strings.toGo(left), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: t.teamColor(i))),
    );
  }

  Widget _progressBar(int i) => ClipRRect(
    borderRadius: BorderRadius.circular(3),
    child: SizedBox(
      height: 5,
      child: LinearProgressIndicator(
        value: (scores[i] / widget.scoreLimit).clamp(0.0, 1.0),
        backgroundColor: t.surf2,
        valueColor: AlwaysStoppedAnimation(t.teamColor(i)),
      ),
    ),
  );

  Widget _buildHeld() => Padding(
    padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(color: t.eggDim, borderRadius: BorderRadius.circular(10)),
      child: Text(strings.heldMsg(widget.tally.held), textAlign: TextAlign.center,
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: t.egg)),
    ),
  );

  Widget _buildRoundsList({required bool newRoundButton}) {
    if (rounds.isEmpty) {
      // Shrinks rather than overflows while the entry panel takes up the space.
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: FittedBox(fit: BoxFit.scaleDown, child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('🃏', style: TextStyle(fontSize: 88)),
            const SizedBox(height: 14),
            Text(strings.noRoundsYet, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: t.tx3)),
            // Only the layout with that button points to it.
            if (newRoundButton) ...[
              const SizedBox(height: 4),
              Text(strings.tapNewRound, style: TextStyle(fontSize: 15, color: t.tx3)),
            ],
          ])),
        ),
      );
    }

    return ListView.builder(
      padding: EdgeInsets.symmetric(horizontal: _shortWindow ? 12 : 18, vertical: 8),
      itemCount: rounds.length,
      itemBuilder: (_, idx) {
        final index = rounds.length - 1 - idx;
        final r = rounds[index];
        final earned = widget.tally.earned[index];
        final selected = _editing == index;
        return GestureDetector(
          onTap: () => _openEntry(index),
          child: Container(
            margin: EdgeInsets.only(bottom: _shortWindow ? 4 : 6),
            padding: EdgeInsets.symmetric(horizontal: _shortWindow ? 8 : 10, vertical: _shortWindow ? 4 : 10),
            decoration: BoxDecoration(
              color: selected ? t.accDim : t.surf,
              border: Border.all(color: selected ? t.accBdr : t.bdr),
              borderRadius: BorderRadius.circular(10),
            ),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Keeps every row the same height whatever its marks are.
                  const SizedBox(height: 30),
                  // With two sides the round number and the deal value get slots of the
                  // same width, so the columns stay centred in the row.
                  SizedBox(width: _numberWidth,
                      child: Align(alignment: AlignmentDirectional.centerStart, child: Text('#${index + 1}',
                          style: TextStyle(fontSize: 14, color: t.tx3, fontWeight: FontWeight.w700)))),
                  for (var i = 0; i < sides; i++) ...[
                    if (i > 0) Container(
                        key: ValueKey('divider.$index.$i'),
                        width: 1, color: t.bdr,
                        margin: EdgeInsets.symmetric(horizontal: _shortWindow ? 3 : 5, vertical: 1)),
                    Expanded(child: _roundScore(r, earned, i, index)),
                  ],
                  SizedBox(
                    width: _metaWidth,
                    child: Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: FittedBox(fit: BoxFit.scaleDown, child: _roundMeta(r)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  // With three sides the round number and the deal value get only what they need,
  // so the sides' columns take the rest of the row.
  double get _numberWidth => _shortWindow ? 26 : sides > 2 ? 34 : 54;
  double get _metaWidth => _shortWindow ? 40 : 54;

  Widget _roundMeta(Round r) => Row(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.center,
    children: [
      if (r.isRedeal) _badge(strings.badgeRedeal, t.tx3, t.surf2),
      if (r.isDeberc) _badge(strings.badgeDeberc, t.acc, t.accDim),
      if (r.isDeberc) const SizedBox(width: 3),
      if (!r.isRedeal && r.contract != null)
        Text('${strings.contractShort(r.contract!)}${r.doubling > 1 ? ' ${strings.doublingMark(r.doubling)}' : ''}',
            style: TextStyle(fontSize: 12, color: t.tx3)),
      if (!r.isRedeal && r.bid != null)
        Text('${strings.bidName(r.bid!)}${r.doubling > 1 ? ' ${strings.doublingMark(r.doubling)}' : ''}',
            style: TextStyle(fontSize: 12, color: t.tx3)),
      if (!r.isRedeal && r.contract == null && r.bid == null)
        Text('${r.gv}${strings.pts}', style: TextStyle(fontSize: 12, color: t.tx3)),
    ],
  );

  Widget _roundScore(Round r, List<int> earned, int i, int index) {
    final baitPenalty = widget.tally.baitPenalties[index][i];
    final noTricksPenalty = widget.tally.noTricksPenalties[index][i];
    // On a tie the trump-taker's own points, when not scored, show crossed out.
    // A deal played in a contract is scored in game points, so what it left
    // hanging stands for its own points.
    final held = r.contract != null ? widget.tally.heldIn[index] : r.score[i];
    final lost = r.isTie && r.taker == i &&
        (r.contract != null ? held > 0 : earned[i] < r.score[i]);
    final value = r.isRedeal ? '—' : '${lost ? held : earned[i]}';
    final taker = r.taker == i && !r.isRedeal;
    // Bait and eggs belong to the side that took the trump, so their marks sit
    // in its column: bait in place of its zero, eggs beside the points.
    final baited = taker && r.isBaited;
    final eggs = taker && r.isTie;
    final style = TextStyle(
      fontSize: 18, fontWeight: FontWeight.w700,
      color: lost ? t.danger : t.teamColor(i),
      decoration: lost ? TextDecoration.lineThrough : null,
    );
    final points = baited
        ? _badge(strings.badgeBait, t.danger, t.dangerDim, key: ValueKey('bait.$i'),
            fontSize: 14, hPad: 4)
        : Text(value, style: style);
    final spade = Text('♠', style: style.copyWith(decoration: TextDecoration.none, fontSize: 11, height: 1));
    const gap = SizedBox(width: 4);
    // The points are centred in their column so they line up from row to row, and a
    // small ♠ sits at their top corner without taking width. A bait badge already
    // marks the taker, so it needs no ♠.
    final marked = taker && !baited
        ? Stack(
            clipBehavior: Clip.none,
            children: [
              points,
              PositionedDirectional(start: null, end: -14, top: 1, child: spade),
            ],
          )
        : points;
    // Badges stand beside the points, so every row is one line high. In a narrow
    // column the two shrink together.
    final extras = <Widget>[
      if (eggs) _badge(strings.badgeEggs, t.egg, t.eggDim, key: ValueKey('eggs.$i'),
          fontSize: 10, hPad: 5),
      if (baitPenalty > 0)
        _badge('−$baitPenalty', t.danger, t.dangerDim, key: ValueKey('baitPenalty.$index.$i'),
            hPad: 5),
      if (noTricksPenalty > 0)
        _badge(strings.badgeNoTricks(noTricksPenalty), t.danger, t.dangerDim, key: ValueKey('noTricks.$index.$i'),
            hPad: 5),
    ];
    final badges = Row(
      mainAxisSize: MainAxisSize.min,
      children: [for (var k = 0; k < extras.length; k++) ...[if (k > 0) gap, extras[k]]],
    );
    return Align(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          marked,
          // The ♠ hangs outside the points, so the badge starts past it.
          if (extras.isNotEmpty) ...[SizedBox(width: taker && !baited ? 17 : 4), badges],
        ]),
      ),
    );
  }

  Widget _badge(String text, Color color, Color bg, {Key? key, double fontSize = 11, double hPad = 8}) => Container(
    key: key,
    padding: EdgeInsets.symmetric(horizontal: hPad, vertical: 2),
    decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
    child: Text(text, style: TextStyle(fontSize: fontSize, fontWeight: FontWeight.w800, color: color, letterSpacing: 0.4)),
  );
}
