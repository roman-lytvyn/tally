import 'dart:math' as math;
import 'package:flutter/cupertino.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import '../layout.dart';
import '../theme.dart';
import '../l10n.dart';
import '../models.dart';
import '../scoring.dart';
import 'deberc_dialog.dart';

/// The bottom panel for entering a new deal or correcting a recorded one.
/// It starts from [initial] when given and is reset by giving it a new key.
class EntryPanel extends StatefulWidget {
  final AppTheme theme;
  final AppStrings strings;
  final GameRules rules;
  final List<String> teamNames;
  final int dealer;
  final int firstToBid;
  final bool dealerMustPlay;
  final TieRule tieRule;
  /// The value of the deal is picked on a scroll wheel instead of counted
  /// up from its declarations.
  final bool valueWheel;
  final Round? initial;
  final int? number;
  final VoidCallback onCancel;
  final void Function(Round) onSave;
  final VoidCallback? onDelete;
  /// Sits in its own column beside the score instead of rising over it, so
  /// it has no rounded top edge.
  final bool docked;
  /// Lays the keypad and buttons beside the form instead of below it.
  final bool sideBySide;
  /// Points waiting for the winner of the next deal, to be named at the foot
  /// of the form when it sits beside the keypad.
  final int? heldPoints;

  const EntryPanel({
    super.key, required this.theme, required this.strings, required this.rules,
    required this.teamNames, required this.dealer, required this.firstToBid,
    required this.dealerMustPlay, required this.tieRule,
    this.valueWheel = false, this.initial, this.number, this.docked = false, this.sideBySide = false, this.heldPoints,
    required this.onCancel, required this.onSave, this.onDelete,
  });

  @override
  State<EntryPanel> createState() => _EntryPanelState();
}

class _EntryPanelState extends State<EntryPanel> {
  late Declarations _decl;
  /// What has been typed for each side; null for a side worked out from the rest.
  late List<String?> _raws;
  /// The sides typed in, oldest first. All sides but one are typed and the
  /// last one gets what remains of the deal.
  late List<int> _entered;
  late int _activeInput;
  late int _taker;
  /// The side holding what stays with its holder, such as the belote.
  int? _keeper;
  /// The contract of the deal, in a game that has contracts.
  String? _contract;
  /// 1, or 2 when the contract was doubled and 4 when redoubled; in Baloot
  /// also 3, or a [kGahwa].
  late int _doubling;
  /// The bid the deal is played for, in a game with bids.
  int? _bid;

  int get _sides => widget.teamNames.length;
  int get _dealer => widget.initial?.dealer ?? widget.dealer;
  Contract? get _c => Contract.of(_contract);
  int get _gv => (_c?.cardPoints ?? widget.rules.cardPoints) + _decl.value;

  /// How many of the declaration [k] the deal can have.
  int _max(DeclarationKind k) => _c?.allows(k) ?? k.max;

  /// The doublings the deal's contract can be played with.
  List<int> get _doublings => _c?.doublings ?? const [2, 4];

  /// Whether the doublings sit in the contract row, where they are too many
  /// for the column under the sides, as in Baloot.
  bool get _doublingsWithContracts => widget.rules.contracts.any((c) => c.doublings.length > 2);

  (Key, String, bool, VoidCallback) _doublingChoice(int d) => (ValueKey('doubling.$d'), s.doublingName(d),
      _doubling == d, () => setState(() => _doubling = _doubling == d ? 1 : d));

  /// Switches the deal to contract [id], dropping what it does not allow.
  void _setContract(String id) {
    _contract = id;
    if (!_doublings.contains(_doubling)) _doubling = 1;
    _decl = Declarations(widget.rules, {
      for (final k in widget.rules.declarations)
        if (_decl[k.id] > 0 && _max(k) > 0) k.id: _decl[k.id] < _max(k) ? _decl[k.id] : _max(k),
    });
  }
  Round? get _scored {
    final r = widget.initial;
    return r != null && r.isPlayed && !r.isBait ? r : null;
  }

  @override
  void initState() {
    super.initState();
    final r = widget.initial;
    _taker = r?.taker ?? widget.firstToBid;
    _decl = r?.declarationsIn(widget.rules) ?? Declarations(widget.rules);
    _keeper = r?.keeper;
    _contract = r?.contract ?? (widget.rules.hasContracts ? widget.rules.contracts.first.id : null);
    _doubling = r?.doubling ?? 1;
    _bid = r?.bid ?? (widget.rules.hasBids ? widget.rules.bids.first : null);
    _startInput(_firstCounted(_taker));
    final scored = _scored;
    if (scored != null) {
      _entered = [for (var k = 1; k < _sides; k++) (_taker + k) % _sides];
      _raws = List.generate(_sides, (i) => _entered.contains(i) ? '${scored.score[i]}' : null);
    }
  }

  /// The side whose points are typed first when [taker] took the trump: the
  /// one after it, as the taker usually wins the deal and the defenders, who
  /// took fewer cards, count theirs. The taker is the side worked out.
  int _firstCounted(int taker) => (taker + 1) % _sides;

  /// Whether the next digit replaces the number the active side shows rather
  /// than adding to it.
  bool _replaceOnType = false;

  /// Starts entering the deal again from side [i] alone.
  void _startInput(int i) {
    _raws = List.filled(_sides, null)..[i] = '';
    _entered = [i];
    _activeInput = i;
    _replaceOnType = false;
  }

  /// Moves the input to side [i], which starts from the points it shows, so
  /// the deal stays as it was. When that would leave no side to work out, a
  /// side with nothing typed, or else the one typed longest ago, becomes the
  /// worked-out one and keeps showing the same points.
  void _selectInput(int i) {
    if (!_entered.contains(i)) {
      final shown = _score[i];
      _entered.add(i);
      _raws[i] = shown == null ? '' : '$shown';
      if (_entered.length > _sides - 1) {
        final empty = _entered.where((e) => e != i && _raws[e]!.isEmpty);
        final dropped = empty.isNotEmpty ? empty.first : _entered.first;
        _entered.remove(dropped);
        _raws[dropped] = null;
      }
      _replaceOnType = _raws[i]!.isNotEmpty;
    }
    _activeInput = i;
  }

  void _tap(String k) {
    final replace = _replaceOnType;
    _replaceOnType = false;
    final raw = _raws[_activeInput] ?? '';
    if (k == '⌫') { setState(() => _raws[_activeInput] = raw.isEmpty ? '' : raw.substring(0, raw.length - 1)); return; }
    if (replace) { setState(() => _raws[_activeInput] = k); return; }
    if (raw.length >= 3) return;
    setState(() => _raws[_activeInput] = raw + k);
  }

  /// Each side's points, or null for every side while something is missing.
  List<int?> get _score {
    final missing = List<int?>.filled(_sides, null);
    if (_entered.length != _sides - 1 || _entered.any((i) => _raws[i]!.isEmpty)) return missing;
    final typed = [for (final raw in _raws) raw == null ? null : (int.tryParse(raw) ?? 0).clamp(0, _gv)];
    final rest = _gv - typed.fold<int>(0, (sum, v) => sum + (v ?? 0));
    return [for (final v in typed) v ?? rest.clamp(0, _gv)];
  }

  bool get _complete => _score.every((v) => v != null);

  /// Whether something that stays with its holder was declared.
  bool get _hasKept => widget.rules.declarations.any((k) => k.staysWithHolder && _decl[k.id] > 0);

  int? get _keptBy => _hasKept ? _keeper ?? _taker : null;

  Round get _round => Round(gv: _gv, dealer: _dealer, taker: _taker,
      score: [for (final v in _score) v ?? 0], declarations: _decl, keeper: _keptBy,
      contract: _contract, doubling: _doubling, bid: _bid);

  bool get _yaytsia => _complete && _round.isTie;

  bool get _baited => _complete && _round.isBaited;

  /// A doubled deal the contract side won, which it takes whole.
  bool get _doubledWin => _complete && _bid == null && _doubling > 1 && _doubling != kGahwa
      && !_round.isTie && !_round.isBaited;

  /// A gahwa, whose winner wins the match.
  bool get _gahwa => _complete && _doubling == kGahwa;

  /// The points a tied deal leaves hanging.
  int get _hanging => _c != null ? contractScore(_round).held : _score[_taker] ?? 0;

  /// Records the hand that wins the game once its holder is confirmed, which
  /// leaves the entry as it was otherwise.
  Future<void> _declareDeberc() async {
    final winner = await askDebercWinner(context,
        theme: t, strings: s, teamNames: widget.teamNames, initial: widget.initial?.deberc);
    if (winner == null || !mounted) return;
    widget.onSave(Round(gv: _gv, dealer: _dealer, taker: _taker, score: List.filled(_sides, 0),
        declarations: _decl, deberc: winner));
  }

  void _save() {
    if (!_complete) return;
    widget.onSave(_round);
  }

  void _bait() {
    widget.onSave(Round(gv: _gv, dealer: _dealer, taker: _taker, score: List.filled(_sides, 0), isBait: true,
        declarations: _decl, keeper: _keptBy, contract: _contract, doubling: _doubling, bid: _bid));
  }

  /// What the opponents taking a lost deal get between them.
  int get _baitValue {
    final earned = scoreRound(_round, tieRule: widget.tieRule);
    return _round.baitTakers.fold(0, (sum, i) => sum + earned[i]);
  }

  String get _keptNames => [
    for (final k in widget.rules.declarations) if (k.staysWithHolder && _decl[k.id] > 0) s.declaration(k.id),
  ].join(', ');

  String _names(Iterable<int> sides) => sides.map((i) => widget.teamNames[i]).join(', ');

  AppTheme get t => widget.theme;
  AppStrings get s => widget.strings;

  @override
  Widget build(BuildContext context) {
    if (!_roomy) return _panel(context);
    return LayoutBuilder(builder: (context, box) {
      // The padding of the panel takes the rest.
      _roomyHeight = box.maxHeight - 16;
      return _panel(context);
    });
  }

  Widget _panel(BuildContext context) {
    final score = _score;
    final side = widget.sideBySide;
    // The points of each side; beside the form they sit over the keypad.
    final scoreRow = Container(
      decoration: BoxDecoration(color: t.surf, borderRadius: BorderRadius.circular(13)),
      padding: EdgeInsets.all(side ? 4 : 9),
      child: Row(
        crossAxisAlignment: side ? CrossAxisAlignment.stretch : CrossAxisAlignment.center,
        children: [
          for (var i = 0; i < _sides; i++) ...[
            // The colon keeps the highlighted side as far away as the row's edges do.
            if (i > 0) Padding(
              padding: EdgeInsets.symmetric(horizontal: side ? 4 : 9),
              child: Center(child: Text(':', style: TextStyle(fontSize: 18, color: t.tx3, fontWeight: FontWeight.w700))),
            ),
            Expanded(child: _teamInput(i, score[i])),
          ],
        ],
      ),
    );

    // What the entry as it stands would mean.
    final messages = <Widget>[
      if (_yaytsia)
        _hint('🥚', s.eggsMsg(widget.tieRule, _hanging, _names(_round.opponents)), t.egg, t.eggDim),
      if (_baited)
        _hint('⚠', s.baitMsg(_names(_round.baitTakers), _baitValue), t.danger, t.dangerDim),
      if (_doubledWin)
        _hint(s.doublingMark(_doubling), s.takesAllMsg(widget.teamNames[_taker], scoreRound(_round)[_taker]),
            t.acc, t.accDim),
      if (_gahwa)
        _hint(s.doublingMark(_doubling), s.gahwaWins(widget.teamNames[_round.countedWinner]), t.acc, t.accDim),
      // Card points are entered, so a deal scored in game points, or
      // with its bid added, shows what it adds to the score.
      if ((_c != null || _bid != null) && _complete && !_yaytsia && !_baited && !_doubledWin && !_gahwa)
        _hint('=', s.recordedMsg(scoreRound(_round)), t.acc, t.accDim),
      // Beside the keypad the points left over from earlier deals are
      // named here rather than over the history.
      if (side && widget.heldPoints != null)
        KeyedSubtree(key: const ValueKey('held'),
            child: _hint('', s.heldMsg(widget.heldPoints!), t.egg, t.eggDim)),
    ];

    final upper = <Widget>[
          // An earlier round names itself and who dealt in it; for a new one the
          // badge above the score already shows who deals.
          // The roomier form names them in place of the caption of the sides.
          if (widget.number != null && !_roomy) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(s.editingRound(widget.number!),
                    style: TextStyle(fontSize: 14, color: t.tx2, fontWeight: FontWeight.w600)),
                Text(widget.teamNames[_dealer],
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: t.teamColor(_dealer))),
              ],
            ),
            const SizedBox(height: 8),
          ],
          if (_wheel && !side) _takerAndWheel() else _takerRow(),
          if (widget.rules.hasContracts) ...[
            SizedBox(height: _g),
            _choiceRows([
              for (final c in widget.rules.contracts)
                (ValueKey('contract.${c.id}'), s.contractName(c.id), _contract == c.id,
                    () => setState(() => _setContract(c.id))),
              if (widget.rules.hasDoubling && _doublingsWithContracts)
                for (final d in _doublings) _doublingChoice(d),
            ]),
          ],
          // A contra and a re-contra are said about the contract the taker set.
          if (widget.rules.hasDoubling && !_doublingsWithContracts) ...[
            SizedBox(height: _g),
            _choiceRows([for (final d in _doublings) _doublingChoice(d)]),
          ],
          if (_wheel && _bid != null) ...[
            SizedBox(height: _g),
            _bidRow(),
          ] else if (!_wheel && (_hasValue || _bid != null)) ...[
            SizedBox(height: _g),
            _valueSection(),
          ],
          if (_keptBy != null) ...[
            SizedBox(height: _roomy ? _g : 6),
            _sideRow(s.heldBy(_keptNames), _keptBy!, '✓', (i) => setState(() => _keeper = i)),
          ],
          if (!side) ...[
            const SizedBox(height: 8),
            scoreRow,
          ],
          if (!side) for (final message in messages) ...[const SizedBox(height: 6), message],
    ];
    final numpad = _fillNumpad ? Expanded(child: _buildNumpad()) : _buildNumpad();
    // With three players it is the points that tell which opponent takes the
    // deal, so bait cannot be recorded without them.
    final extras = <Widget>[
      if (widget.onDelete != null) _deleteBtn(),
      if (_sides == 2) _baitBtn(),
    ];
    // A long word shrinks within its share of the row, so Save always keeps
    // the rest of it.
    final actions = LayoutBuilder(builder: (context, box) {
      Widget capped(Widget button) => ConstrainedBox(
          constraints: BoxConstraints(maxWidth: box.maxWidth * _wordShare), child: button);
      return Row(crossAxisAlignment: widget.docked ? CrossAxisAlignment.stretch : CrossAxisAlignment.center, children: [
        // Delete and Bait together leave a narrow row no room for the word.
        if (extras.length > 1 && box.maxWidth < _wordyRow)
          SizedBox(width: _iconKeyWidth, child: _cancelIconBtn())
        else
          capped(_ghostBtn(s.cancel, widget.onCancel)),
        for (final extra in extras) ...[SizedBox(width: _g), capped(extra)],
        SizedBox(width: _g),
        Expanded(child: _saveBtn()),
      ]);
    });
    return Container(
      decoration: BoxDecoration(
        color: t.bg,
        border: widget.docked ? null : Border(top: BorderSide(color: t.bdr)),
        borderRadius: widget.docked ? null : const BorderRadius.vertical(top: Radius.circular(18)),
      ),
      padding: side
          ? const EdgeInsets.fromLTRB(12, 8, 12, 8)
          : EdgeInsets.fromLTRB(18, widget.docked ? 12 : 10, 18, widget.docked ? 12 : 18),
      // On a short wide window the points, a compact keypad and the buttons
      // sit beside the form, like a calculator, so the form gets the full height.
      child: side
          ? LayoutBuilder(builder: (context, box) => Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: _smallerType(context, _formPane(upper, messages))),
                const SizedBox(width: 10),
                SizedBox(
                  width: _roomy
                      ? (box.maxWidth * 0.45).clamp(200.0, 300.0)
                      : (box.maxWidth * 0.52).clamp(200.0, 300.0),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    SizedBox(height: _scoreRowHeight, child: scoreRow),
                    SizedBox(height: _g),
                    Expanded(child: _keypadAndActions(extras)),
                  ]),
                ),
              ],
            ))
          : Column(
              mainAxisSize: widget.docked ? MainAxisSize.max : MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ...upper,
                const SizedBox(height: 8),
                if (widget.docked)
                  // The keys stretch to the column, so the buttons under them
                  // take the height of a key row rather than stay a thin strip.
                  Expanded(child: LayoutBuilder(builder: (context, box) {
                    final keyHeight = math.max(_rowHeight, (box.maxHeight - 8 - 3 * _gap) / 5);
                    return Column(children: [
                      Expanded(child: _buildNumpad()),
                      const SizedBox(height: 8),
                      SizedBox(height: keyHeight, child: actions),
                    ]);
                  }))
                else ...[numpad, const SizedBox(height: 8), actions],
              ],
            ),
    );
  }

  /// The keypad with the buttons as its last row: every button is as high as
  /// a key, Cancel as wide as one, and the rest share the other two columns.
  Widget _keypadAndActions(List<Widget> extras) => LayoutBuilder(builder: (context, box) {
    final keyWidth = (box.maxWidth - 2 * _gap) / 3;
    final keyHeight = (box.maxHeight - 4 * _gap) / 5;
    // An edited round can be both deleted and baited: the roomier form then
    // splits the row so that both words stay readable.
    final crowded = _roomy && extras.length > 1;
    return Column(children: [
      Expanded(child: _buildNumpad()),
      const SizedBox(height: _gap),
      SizedBox(
        height: keyHeight,
        child: crowded ? Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(flex: 6, child: SizedBox(key: const ValueKey('cancel'), child: _cancelIconBtn())),
          const SizedBox(width: 4),
          Expanded(flex: 6, child: extras[0]),
          const SizedBox(width: 4),
          Expanded(flex: 10, child: extras[1]),
          const SizedBox(width: 4),
          Expanded(flex: 10, child: _saveBtn()),
        ]) : Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SizedBox(key: const ValueKey('cancel'), width: keyWidth, child: _ghostBtn(s.cancel, widget.onCancel)),
          const SizedBox(width: _gap),
          if (extras.isNotEmpty) ...[
            SizedBox(width: keyWidth, child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final (i, extra) in extras.indexed) ...[
                if (i > 0) const SizedBox(width: 4),
                Expanded(child: extra),
              ],
            ])),
            const SizedBox(width: _gap),
          ],
          Expanded(child: _saveBtn()),
        ]),
      ),
    ]);
  });

  /// The form beside the keypad with the messages at its foot. A value wheel
  /// takes the room left between them. The form
  /// scrolls only if it does not fit the height left to it.
  Widget _formPane(List<Widget> form, List<Widget> messages) => LayoutBuilder(builder: (context, pane) {
    // The room the sides, the redeal, the value and the smallest wheel need,
    // and about as much again for each message.
    final rowsOverWheel = _roomy ? _roomyRows : _sides + 1;
    final needed = _takerHeaderHeight + rowsOverWheel * (_rowH + _g) + 22 + 2 * _g + _minWheel;
    final fills = _wheel && pane.maxHeight >= needed + messages.length * (_roomy ? _messageHeight : 48);
    final rows = [
      ...form,
      if (_wheel) ...[
        SizedBox(height: _g),
        SizedBox(height: 22, child: Center(child: _wheelValue())),
        SizedBox(height: _g),
      ],
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (fills) ...[
          ...rows,
          if (_roomy)
            Expanded(child: LayoutBuilder(builder: (context, room) => Align(
              alignment: Alignment.topCenter,
              child: SizedBox(
                width: double.infinity,
                child: _valueWheelBox(math.min(room.maxHeight, _maxRoomyWheel)),
              ),
            )))
          else
            Expanded(child: _valueWheelBox(null)),
        ] else
          Expanded(child: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [...rows, if (_wheel) _valueWheelBox(_minWheel)]),
          )),
        if (messages.isNotEmpty)
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: pane.maxHeight * 0.55),
            child: SingleChildScrollView(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [for (final message in messages) ...[const SizedBox(height: 4), message]]),
            ),
          ),
      ],
    );
  });

  static const double _minWheel = 72;

  /// [child] with type a step smaller than the system asks for, for a short
  /// window.
  Widget _smallerType(BuildContext context, Widget child) {
    final media = MediaQuery.of(context);
    final scale = (media.textScaler.scale(14) / 14).clamp(0.0, 1.1) * 0.9;
    return MediaQuery(data: media.copyWith(textScaler: TextScaler.linear(scale)), child: child);
  }

  Widget _hint(String icon, String text, Color color, Color bg) {
    // Beside the keypad the window is short, so the note is set tighter.
    final tight = widget.sideBySide;
    return Container(
      decoration: BoxDecoration(color: bg,
          border: Border.all(color: color.withValues(alpha: 0.25)),
          borderRadius: BorderRadius.circular(10)),
      padding: EdgeInsets.symmetric(horizontal: tight ? 10 : 12, vertical: _roomy ? 3 : tight ? 5 : 9),
      child: Row(children: [
        if (icon.isNotEmpty) ...[
          Text(icon, style: TextStyle(fontSize: tight ? 13 : 15, color: color)),
          SizedBox(width: tight ? 6 : 8),
        ],
        Expanded(child: Text(text, style: TextStyle(fontSize: tight ? 12 : 14, height: _roomy ? 1.15 : null,
            fontWeight: FontWeight.w700, color: color))),
      ]),
    );
  }

  /// What the sides below are picked for, and the way to record a redeal
  /// when the rules allow one.
  double get _takerHeaderHeight => widget.dealerMustPlay || widget.sideBySide ? 20 : _headerHeight;

  /// Beside the keypad the form is too narrow to hold the redeal button next
  /// to the caption, so it takes a line under the sides.
  bool get _redealBelow => widget.sideBySide && !widget.dealerMustPlay && !_redealOnKeypad;

  /// The roomier form hands the redeal the key a game without an instant win
  /// leaves empty.
  bool get _redealOnKeypad => _roomy && !widget.dealerMustPlay && !widget.rules.hasDebercWin;

  /// The roomier form names the value of a deal made of declarations beside
  /// the caption of the sides.
  bool get _valueInHeader => _roomy && !_wheel && _hasValue;

  // Without the redeal button the label alone sets the height, so it sits at the top edge.
  Widget _takerHeader() {
    final redeal = !widget.dealerMustPlay && !widget.sideBySide;
    final caption = FittedBox(fit: BoxFit.scaleDown, child: _roomy && widget.number != null
        ? Text.rich(TextSpan(text: '${s.editingRound(widget.number!)} · ', children: [
            TextSpan(text: widget.teamNames[_dealer],
                style: TextStyle(fontWeight: FontWeight.w800, color: t.teamColor(_dealer))),
          ]), maxLines: 1, style: TextStyle(fontSize: 14, color: t.tx2, fontWeight: FontWeight.w600))
        : Text(s.trumpTakenBy, maxLines: 1,
            style: TextStyle(fontSize: 14, color: t.tx2, fontWeight: FontWeight.w600)));
    return SizedBox(
      height: _takerHeaderHeight,
      // The caption takes no more than it needs, up to half the line, and what
      // stands beside it gets all the rest.
      child: LayoutBuilder(builder: (context, box) => Row(children: [
        ConstrainedBox(
            constraints: BoxConstraints(
                maxWidth: redeal || _valueInHeader ? box.maxWidth / 2 : box.maxWidth),
            child: caption),
        const SizedBox(width: 10),
        if (redeal)
          Expanded(child: Align(
            alignment: AlignmentDirectional.centerEnd,
            child: _redealBtn(),
          )),
        if (_valueInHeader)
          Expanded(child: Align(
            alignment: AlignmentDirectional.centerEnd,
            child: _wheelValue(),
          )),
      ])),
    );
  }

  Widget _redealBtn() => GestureDetector(
    key: const ValueKey('redeal'),
    onTap: () => widget.onSave(Round.redeal(dealer: _dealer, sides: _sides, gv: widget.rules.cardPoints)),
    child: Container(
      height: _roomy ? math.max(32, _rowH - 8) : widget.sideBySide ? 32 : 36,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: t.surf,
        border: Border.all(color: t.bdr, width: 1.5),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(Icons.refresh, size: 16, color: t.tx2),
        const SizedBox(width: 4),
        // Beside the wheel the line is short, so the phrase breaks at the dash.
        Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Text(
            _wheel && !widget.sideBySide ? s.allPassed.replaceFirst(' — ', '\n') : s.allPassed,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, height: 1.15, fontWeight: FontWeight.w700, color: t.tx)))),
      ]),
    ),
  );

  /// The redeal as a key of the keypad, its text broken at the dash.
  Widget _redealKey() => GestureDetector(
    key: const ValueKey('redeal'),
    onTap: () => widget.onSave(Round.redeal(dealer: _dealer, sides: _sides, gv: widget.rules.cardPoints)),
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
      decoration: BoxDecoration(
        color: t.surf,
        border: Border.all(color: t.bdr, width: 1.5),
        borderRadius: BorderRadius.circular(12),
      ),
      alignment: Alignment.center,
      child: FittedBox(fit: BoxFit.scaleDown, child: Text(s.allPassed.split(' — ').map(_halved).join('\n'),
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13, height: 1.15, fontWeight: FontWeight.w700, color: t.tx2))),
    ),
  );

  /// [phrase] on two lines of about equal length when it is too long for one
  /// line of a key.
  static String _halved(String phrase) {
    if (phrase.length <= 14) return phrase;
    var at = -1;
    for (var i = phrase.indexOf(' '); i >= 0; i = phrase.indexOf(' ', i + 1)) {
      if (at < 0 || (2 * i - phrase.length).abs() < (2 * at - phrase.length).abs()) at = i;
    }
    return at < 0 ? phrase : phrase.replaceRange(at, at + 1, '\n');
  }

  /// Whether no points have been typed for any side yet.
  bool get _nothingTyped => _entered.every((i) => (_raws[i] ?? '').isEmpty);

  /// Marks side [i] as the one that took the trump. Points already typed stay,
  /// since what each side took does not depend on who played; before anything
  /// is typed, entry moves to the side that counts first for the new taker.
  void _pickTaker(int i) => setState(() {
    _taker = i;
    if (_nothingTyped) _startInput(_firstCounted(i));
  });

  /// Who took the trump: the sides next to each other, or in the narrow
  /// form beside the keypad each on a line of its own.
  Widget _takerRow() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _takerHeader(),
      const SizedBox(height: 4),
      if (widget.sideBySide && !_roomy)
        for (var i = 0; i < _sides; i++) ...[
          if (i > 0) SizedBox(height: _g),
          SizedBox(key: ValueKey('taker.$i'), height: _rowH, child: _takerChip(i)),
        ]
      else
        SizedBox(
          height: _rowH,
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (var i = 0; i < _sides; i++) ...[
              if (i > 0) const SizedBox(width: _gap),
              Expanded(key: ValueKey('taker.$i'), child: _takerChip(i)),
            ],
          ]),
        ),
      if (_redealBelow) ...[SizedBox(height: _g), _redealBtn()],
    ],
  );

  Widget _takerChip(int i) => _sideChip(i, _taker == i, '♠', () => _pickTaker(i));

  /// Who took the trump, the sides one under another in a column wide enough
  /// for long names, beside the wheel the value of the deal is picked on.
  Widget _takerAndWheel() => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Expanded(flex: 3, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _takerHeader(),
      for (var i = 0; i < _sides; i++) ...[
        SizedBox(height: i == 0 ? 4 : _g),
        SizedBox(key: ValueKey('taker.$i'), height: _rowH,
            child: _sideChip(i, _taker == i, '♠', () => _pickTaker(i))),
      ],
    ])),
    const SizedBox(width: _gap),
    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(height: _takerHeaderHeight, child: Center(child: _wheelValue())),
      const SizedBox(height: 4),
      _valueWheelBox(_sides * _rowH + (_sides - 1) * _g),
    ])),
  ]);

  /// The value of the deal picked on the wheel.
  Widget _wheelValue() => FittedBox(fit: BoxFit.scaleDown, child: Text(s.dealValue(_gv),
      key: const ValueKey('dealValue'), maxLines: 1,
      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: t.acc)));

  Widget _valueWheelBox(double? height) => Container(
    key: const ValueKey('valueWheel'),
    height: height,
    decoration: BoxDecoration(color: t.nk, borderRadius: BorderRadius.circular(12)),
    clipBehavior: Clip.antiAlias,
    child: _ValueWheel(
      theme: t, values: widget.rules.dealValues, value: _gv,
      onChanged: (gv) => setState(() => _decl = Declarations.fromGv(gv, widget.rules)),
    ),
  );

  /// The value is picked on a wheel instead of counted up from declarations.
  bool get _wheel => widget.valueWheel && !widget.rules.hasContracts;

  /// Whether the deal has a value of its own to set: declarations, or the wheel.
  bool get _hasValue => _wheel || widget.rules.declarations.isNotEmpty;

  /// The declarations the deal's contract allows, in the order the rules give them.
  List<DeclarationKind> get _allowed => [for (final k in widget.rules.declarations) if (_max(k) > 0) k];

  /// The value of the deal with the bid it is played for, then the
  /// declarations that make the value up.
  Widget _valueSection() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      // The roomier form has the value in the header, so the bid gets a row
      // and the declarations follow without a caption.
      if (_roomy) ...[
        if (_bid != null) _bidRow(),
      ] else if (_bid != null)
        SizedBox(
          height: _rowH,
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (_hasValue) ...[
              Expanded(child: _valueLabel()),
              const SizedBox(width: _gap),
            ],
            Expanded(child: _bidRow()),
          ]),
        )
      else
        SizedBox(height: widget.sideBySide ? 22 : 30, child: _valueLabel()),
      if (_allowed.isNotEmpty) ...[
        if (!_roomy || _bid != null) SizedBox(height: _g),
        _declarationGrid(),
      ],
    ],
  );

  /// The declarations caption, and the value of the deal. Sharing a narrow
  /// pane with the bid, the value goes under the caption.
  Widget _valueLabel() {
    final caption = Text(s.declarations, maxLines: 1,
        style: TextStyle(fontSize: 14, color: t.tx2, fontWeight: FontWeight.w600));
    final value = Text(s.dealValue(_gv), key: const ValueKey('dealValue'), maxLines: 1,
        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: t.acc));
    if (widget.sideBySide && _bid != null) {
      return FittedBox(
        fit: BoxFit.scaleDown,
        alignment: AlignmentDirectional.centerStart,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [caption, value]),
      );
    }
    return Row(children: [
      Expanded(child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: AlignmentDirectional.centerStart,
        child: caption,
      )),
      const SizedBox(width: 8),
      value,
    ]);
  }

  /// The declarations the deal can have, two to a row, or three when there are
  /// so many that two would push the keypad off a phone. The roomier form has
  /// two, wide enough for a finger and the name, while the height allows.
  Widget _declarationGrid() {
    final kinds = _allowed;
    final perRow = _roomy ? _roomyKindsPerRow : kinds.length > 4 ? 3 : 2;
    // With three to a row, each cell is as wide as its name and its minus
    // need, whether or not it is picked yet.
    final weighted = perRow == 3;
    int weight(DeclarationKind k) =>
        weighted ? s.declaration(k.id).length * 8 + 8 + (_max(k) > 1 ? _narrowMinus.round() : 0) : 1;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (var i = 0; i < kinds.length; i += perRow) ...[
        if (i > 0) SizedBox(height: _g),
        SizedBox(
          // The border is drawn inside, so the cell is taller by its width.
          height: _roomy ? _rowH : _rowH + 3,
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (var j = i; j < i + perRow; j++) ...[
              if (j > i) const SizedBox(width: _gap),
              Expanded(
                flex: j < kinds.length ? weight(kinds[j]) : weighted ? 70 : 1,
                child: j < kinds.length ? _declaration(kinds[j]) : const SizedBox(),
              ),
            ],
          ]),
        ),
      ],
    ]);
  }

  /// A declaration: a tap adds one more, up to as many as the deal can have.
  /// One that can be declared only once is taken back with another tap, the
  /// others with the minus beside the count.
  Widget _declaration(DeclarationKind k) {
    final count = _decl[k.id];
    final on = count > 0;
    final once = _max(k) == 1;
    final color = on ? t.acc : t.tx2;
    // A third of a row leaves the cell to the name until it is picked.
    final narrow = (_roomy ? _roomyKindsPerRow : _allowed.length > 4 ? 3 : 2) == 3;
    void set(int to) => setState(() => _decl = _decl.withCount(k.id, to));
    final cell = Container(
      decoration: BoxDecoration(
        color: on ? t.accDim : Colors.transparent,
        border: Border.all(color: on ? t.accBdr : t.bdr, width: 1.5),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(child: GestureDetector(
          key: ValueKey(once ? k.id : '${k.id}.+'),
          behavior: HitTestBehavior.opaque,
          onTap: once ? () => set(on ? 0 : 1) : count < _max(k) ? () => set(count + 1) : null,
          child: Padding(
            padding: EdgeInsetsDirectional.only(
                start: narrow ? 2 : _roomy ? 6 : 12, end: narrow ? 2 : _roomy ? 4 : 10),
            child: Row(children: [
              Expanded(child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: narrow ? Alignment.center : AlignmentDirectional.centerStart,
                child: Text(s.declaration(k.id), maxLines: 1,
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: color)),
              )),
              // A narrow cell is all name: its colors show that it is picked.
              if (!narrow) ...[
                SizedBox(width: _roomy ? 4 : 6),
                if (once)
                  Icon(on ? Icons.check_circle : Icons.circle_outlined, size: _roomy ? 20 : 22,
                      color: on ? t.acc : t.tx3)
                else if (on)
                  Text('$count', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: color))
                else
                  Icon(Icons.add, size: _roomy ? 20 : 22, color: t.tx3),
              ],
            ]),
          ),
        )),
        if (!once && on)
          GestureDetector(
            key: ValueKey('${k.id}.−'),
            behavior: HitTestBehavior.opaque,
            onTap: () => set(count - 1),
            child: Container(
              width: narrow ? _narrowMinus : _roomy ? 30 : 44,
              decoration: BoxDecoration(border: BorderDirectional(start: BorderSide(color: t.accBdr))),
              alignment: Alignment.center,
              child: Text('−', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: t.tx)),
            ),
          ),
      ]),
    );
    // A narrow cell has the count on its corner, from the second one on.
    if (!narrow || count < 2) return cell;
    return Stack(clipBehavior: Clip.none, fit: StackFit.passthrough, children: [
      cell,
      PositionedDirectional(
        top: -5,
        end: -3,
        child: IgnorePointer(child: Container(
          width: 17,
          height: 17,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: t.acc, shape: BoxShape.circle),
          child: Text('$count', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: t.bg)),
        )),
      ),
    ]);
  }

  /// The width of the minus in a narrow declaration cell.
  static const double _narrowMinus = 26;

  /// The bid of the deal, stepped through the bids the game allows.
  Widget _bidRow() {
    final bids = widget.rules.bids;
    final at = bids.indexOf(_bid!);
    Widget step(String sign, int to) {
      final enabled = to >= 0 && to < bids.length;
      return GestureDetector(
        key: ValueKey('bid.$sign'),
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? () => setState(() => _bid = bids[to]) : null,
        child: SizedBox(width: 44, child: Center(child: Text(sign,
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: enabled ? t.tx2 : t.tx3)))),
      );
    }
    return Container(
      height: _rowH,
      decoration: BoxDecoration(
        color: t.accDim,
        border: Border.all(color: t.accBdr, width: 1.5),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        step('−', at - 1),
        Expanded(child: Center(child: FittedBox(fit: BoxFit.scaleDown, child: Text('${s.bid}: ${s.bidName(_bid!)}',
            key: const ValueKey('bid'), maxLines: 1,
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: t.acc))))),
        step('+', at + 1),
      ]),
    );
  }

  /// Options side by side, the selected ones marked. The roomier form puts at
  /// most three in a row.
  Widget _choiceRows(List<(Key, String, bool, VoidCallback)> options) {
    if (!_roomy || options.length <= _maxChoices) return _choiceRow(options, options.length);
    final perRow = (options.length / (options.length / _maxChoices).ceil()).ceil();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (var i = 0; i < options.length; i += perRow) ...[
        if (i > 0) SizedBox(height: _g),
        _choiceRow(options.sublist(i, math.min(i + perRow, options.length)), perRow),
      ],
    ]);
  }

  static const int _maxChoices = 3;

  /// One row of [options] in [columns] of equal width.
  Widget _choiceRow(List<(Key, String, bool, VoidCallback)> options, int columns) => SizedBox(
    height: _rowH,
    child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final (i, (key, label, on, onTap)) in options.indexed) ...[
        if (i > 0) const SizedBox(width: _gap),
        Expanded(child: GestureDetector(
          key: key,
          onTap: onTap,
          child: Container(
            decoration: BoxDecoration(
              color: on ? t.accDim : Colors.transparent,
              border: Border.all(color: on ? t.accBdr : t.bdr, width: 1.5),
              borderRadius: BorderRadius.circular(12),
            ),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: FittedBox(fit: BoxFit.scaleDown, child: Text(label, maxLines: 1,
                style: TextStyle(fontSize: _roomy ? 16 : 15, fontWeight: FontWeight.w700,
                    color: on ? t.acc : t.tx2))),
          ),
        )),
      ],
      for (var i = options.length; i < columns; i++) ...[const SizedBox(width: _gap), const Spacer()],
    ]),
  );

  static const double _rowHeight = 46;
  /// The height of the points over the keypad in the two-pane layout.
  static const double _scoreRowHeight = 52;
  static const double _headerHeight = 40;
  static const double _gap = 6;

  // Beside the keypad the window is short, so the rows are lower and closer.
  double get _rowH => _roomy ? _roomyMetrics.row : widget.sideBySide ? 32 : _rowHeight;
  double get _g => _roomy ? _roomyMetrics.gap : widget.sideBySide ? 4 : _gap;

  /// Beside the keypad of a phone on its side the form fills the height with
  /// rows a finger can hit.
  bool get _roomy => widget.sideBySide && isMobileApp;

  /// The height the roomier form is laid out in.
  double _roomyHeight = 0;

  /// The height of a two-line message with the space over it.
  static const double _messageHeight = 36;

  /// The rows of the roomier form, counted for the contract that has the most
  /// of them, so that picking another one does not move the rest.
  int get _roomyRows => _roomyRowsWith(_roomyKindsPerRow);

  /// Two declarations to a row, or three where the window is too low for two
  /// even in the lowest rows.
  int get _roomyKindsPerRow => _wheel || _rowFor(_roomyRowsWith(2), 4) >= _minRoomyRow ? 2 : 3;

  int _roomyRowsWith(int kindsPerRow) {
    final rules = widget.rules;
    var choices = 0;
    var kinds = 0;
    for (final c in rules.contracts) {
      final chips = rules.contracts.length + (_doublingsWithContracts ? c.doublings.length : 0);
      choices = math.max(choices, (chips / _maxChoices).ceil());
      kinds = math.max(kinds, rules.declarations.where((k) => c.allows(k) > 0).length);
    }
    if (!rules.hasContracts) kinds = _allowed.length;
    return 1 + // the sides
        (_redealBelow ? 1 : 0) +
        choices +
        (rules.hasDoubling && !_doublingsWithContracts ? 1 : 0) +
        (_bid != null ? 1 : 0) +
        (_wheel ? 0 : (kinds / kindsPerRow).ceil()) +
        (_keptBy != null ? 1 : 0);
  }

  /// The lowest row of the roomier form.
  static const double _minRoomyRow = 28;

  /// The height each of [rows] gets with [gap] between them.
  double _rowFor(int rows, double gap) {
    // Room for the note on a deal is kept before there is anything to say, so
    // that the rows stay put when one appears, and for the points left over
    // from earlier deals under it.
    final messages = 1 + (widget.heldPoints != null ? 1 : 0);
    final taken = 20 + 4 + // the caption of the sides
        (_wheel ? 22 + _minWheel : 0) +
        messages * _messageHeight;
    return (_roomyHeight - taken - (rows + (_wheel ? 1 : 0)) * gap) / rows;
  }

  /// The rows share the height left by the captions and the messages, so that
  /// every game fits without scrolling in rows as tall as it allows.
  ({double row, double gap}) get _roomyMetrics {
    final rows = _roomyRows;
    double rowFor(double gap) => _rowFor(rows, gap);
    // A game with few rows spreads them out; a wheel takes the room itself.
    final tallest = _wheel ? 52.0 : 64.0;
    final gap = !_wheel && rowFor(12) >= tallest ? 12.0 : rowFor(8) >= 40 ? 8.0 : rowFor(6) >= 34 ? 6.0 : 4.0;
    return (row: rowFor(gap).clamp(_minRoomyRow, tallest).floorToDouble(), gap: gap);
  }

  /// The tallest the wheel of the roomier form grows.
  static const double _maxRoomyWheel = 156;

  /// A label followed by one chip per side, the [selected] one marked. In
  /// the narrow form beside the keypad the label goes over the chips.
  Widget _sideRow(String label, int selected, String mark, void Function(int) onSelect) {
    final caption = Text(label, style: TextStyle(fontSize: 14, color: t.tx2, fontWeight: FontWeight.w600));
    final chips = Row(children: [
      for (var i = 0; i < widget.teamNames.length; i++) ...[
        if (i > 0) const SizedBox(width: _gap),
        Expanded(child: SizedBox(
            height: widget.sideBySide ? _rowH : 40, child: _sideChip(i, selected == i, mark, () => onSelect(i)))),
      ],
    ]);
    if (_roomy) {
      return Row(children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 84),
          child: FittedBox(fit: BoxFit.scaleDown, child: caption),
        ),
        const SizedBox(width: _gap),
        Expanded(child: chips),
      ]);
    }
    return widget.sideBySide
        ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [caption, const SizedBox(height: 2), chips])
        : Row(children: [caption, const SizedBox(width: 8), Expanded(child: chips)]);
  }

  Widget _debercKey() => GestureDetector(
        key: const ValueKey('deberc'),
        onTap: _declareDeberc,
        child: Container(
          decoration: BoxDecoration(color: t.nk, borderRadius: BorderRadius.circular(12)),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text('✦ ${s.deberc}', maxLines: 1,
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: t.tx2)),
          ),
        ),
      );

  Widget _sideChip(int i, bool on, String mark, VoidCallback onTap) {
    final name = Text('${on ? '$mark ' : ''}${widget.teamNames[i]}', maxLines: 1,
        style: TextStyle(fontSize: _roomy ? 17 : 15, fontWeight: FontWeight.w700, color: on ? t.teamColor(i) : t.tx2));
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: EdgeInsets.symmetric(horizontal: widget.sideBySide ? 4 : 8, vertical: widget.sideBySide ? 2 : 6),
        decoration: BoxDecoration(
          color: on ? t.teamDim(i) : Colors.transparent,
          border: Border.all(color: on ? t.teamColor(i) : t.bdr, width: 1.5),
          borderRadius: BorderRadius.circular(12),
        ),
        alignment: Alignment.center,
        // A name shrinks rather than being cut off.
        child: FittedBox(fit: BoxFit.scaleDown, child: name),
      ),
    );
  }

  Widget _teamInput(int idx, int? val) {
    final active = _activeInput == idx;
    final raw = _raws[idx];
    final typed = raw != null;
    // A typed side shows what was typed even before the deal adds up.
    final shown = !typed ? val : raw.isEmpty ? null : (int.tryParse(raw) ?? 0).clamp(0, _gv);
    return GestureDetector(
      key: ValueKey('score.$idx'),
      onTap: () { if (!active) setState(() => _selectInput(idx)); },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        decoration: BoxDecoration(
          color: active ? t.surf2 : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
        ),
        child: _shrunkBesideForm(Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(widget.teamNames[idx],
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, letterSpacing: 0.4,
                    color: t.teamColor(idx))),
            const SizedBox(height: 2),
            Text(
              shown != null ? '$shown' : '—',
              style: TextStyle(fontSize: widget.sideBySide ? 24 : 30, fontWeight: FontWeight.w800, height: 1.1,
                  color: shown != null ? t.tx : t.tx3),
            ),
          ],
        )),
      ),
    );
  }

  /// Over the keypad the score box has a fixed height, so [child] shrinks into
  /// it under a large system font.
  Widget _shrunkBesideForm(Widget child) =>
      widget.sideBySide ? Center(child: FittedBox(fit: BoxFit.scaleDown, child: child)) : child;

  /// The docked panel gives its keypad the height the column leaves free.
  bool get _fillNumpad => widget.sideBySide || widget.docked;

  /// Digits keep the order of a keypad in a right-to-left language too.
  Widget _buildNumpad() => Directionality(textDirection: TextDirection.ltr, child: _numpadKeys());

  Widget _numpadKeys() {
    const keys = ['1','2','3','4','5','6','7','8','9','','0','⌫'];
    Widget key(String k) {
      if (k.isEmpty) {
        if (widget.rules.hasDebercWin) return _debercKey();
        return _redealOnKeypad ? _redealKey() : const SizedBox();
      }
      final isDel = k == '⌫';
      return GestureDetector(
        onTap: () => _tap(k),
        child: Container(
          decoration: BoxDecoration(
            color: isDel ? t.nkDel : t.nk,
            borderRadius: BorderRadius.circular(12),
          ),
          alignment: Alignment.center,
          child: Text(k, style: TextStyle(fontSize: 21, fontWeight: FontWeight.w600,
              color: isDel ? t.danger : t.tx)),
        ),
      );
    }
    if (_fillNumpad) {
      return Column(children: [
        for (var r = 0; r < 4; r++) ...[
          if (r > 0) const SizedBox(height: _gap),
          Expanded(child: Row(children: [
            for (var c = 0; c < 3; c++) ...[
              if (c > 0) const SizedBox(width: _gap),
              Expanded(child: key(keys[r * 3 + c])),
            ],
          ])),
        ],
      ]);
    }
    return GridView(
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3, mainAxisSpacing: _gap, crossAxisSpacing: _gap, mainAxisExtent: _rowHeight),
      shrinkWrap: true,
      padding: EdgeInsets.zero,
      physics: const NeverScrollableScrollPhysics(),
      children: keys.map(key).toList(),
    );
  }

  Widget _ghostText(String label) =>
      Text(label, maxLines: 1, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: t.tx2));

  /// The most of the buttons' row that Cancel or Bait takes under the form.
  static const double _wordShare = 0.3;

  /// The narrowest row that holds Cancel as a word beside two more buttons.
  static const double _wordyRow = 360;
  static const double _iconKeyWidth = 48;

  Widget _ghostBtn(String label, VoidCallback onTap) => GestureDetector(
    onTap: onTap,
    child: Container(
      height: _rowHeight,
      padding: EdgeInsets.symmetric(horizontal: widget.sideBySide ? 6 : 14),
      decoration: BoxDecoration(color: t.surf, borderRadius: BorderRadius.circular(12)),
      child: Center(widthFactor: 1, child: FittedBox(fit: BoxFit.scaleDown, child: _ghostText(label))),
    ),
  );

  /// A cross rather than a word, where the word would not be readable.
  Widget _cancelIconBtn() => Tooltip(
    message: s.cancel,
    child: GestureDetector(
      onTap: widget.onCancel,
      child: Container(
        height: _rowHeight,
        decoration: BoxDecoration(color: t.surf, borderRadius: BorderRadius.circular(12)),
        child: Icon(Icons.close, size: 23, color: t.tx2),
      ),
    ),
  );

  /// Deletes the round only once the player confirms, since its points leave the score.
  Future<void> _confirmDelete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: t.bg2,
        title: Text(s.deleteRoundTitle(widget.number ?? 0),
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: t.tx)),
        content: Text(s.deleteRoundDesc, style: TextStyle(fontSize: 14, color: t.tx2)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(s.cancel, style: TextStyle(fontWeight: FontWeight.w600, color: t.tx2)),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(s.delete, style: TextStyle(fontWeight: FontWeight.w800, color: t.danger)),
          ),
        ],
      ),
    );
    if (confirmed == true) widget.onDelete?.call();
  }

  /// A trash can rather than a word, so an edited round's buttons fit a narrow phone.
  Widget _deleteBtn() => Tooltip(
    message: s.delete,
    child: GestureDetector(
      key: const ValueKey('delete'),
      onTap: _confirmDelete,
      child: Container(
        height: _rowHeight,
        padding: EdgeInsets.symmetric(horizontal: widget.sideBySide ? 2 : 12),
        decoration: BoxDecoration(color: t.dangerDim, borderRadius: BorderRadius.circular(12)),
        child: Icon(Icons.delete_outline, size: 23, color: t.danger),
      ),
    ),
  );

  Widget _baitText() =>
      Text(s.bait, maxLines: 1, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: t.danger));

  Widget _baitBtn() => GestureDetector(
    onTap: _bait,
    child: Container(
      height: _rowHeight,
      padding: EdgeInsets.symmetric(horizontal: widget.sideBySide ? 6 : 14),
      decoration: BoxDecoration(
        color: t.dangerDim,
        border: Border.all(color: t.danger.withValues(alpha: 0.3), width: 1.5),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Center(widthFactor: 1, child: FittedBox(fit: BoxFit.scaleDown, child: _baitText())),
    ),
  );

  Widget _saveBtn() {
    final enabled = _complete;
    return GestureDetector(
      key: const ValueKey('save'),
      onTap: enabled ? _save : null,
      child: Container(
        height: _rowHeight,
        padding: EdgeInsets.symmetric(horizontal: widget.sideBySide ? 7 : 4),
        decoration: BoxDecoration(
          gradient: enabled ? t.ctaGradient : null,
          color: enabled ? null : t.acc.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(12),
        ),
        alignment: Alignment.center,
        child: FittedBox(fit: BoxFit.scaleDown, child: Text(s.save, maxLines: 1,
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700,
                color: enabled ? const Color(0xFF111111) : t.tx3))),
      ),
    );
  }
}

/// A scroll wheel of the values a deal can have. Spinning it up raises the
/// value.
class _ValueWheel extends StatefulWidget {
  final AppTheme theme;
  /// The values to pick from, lowest first.
  final List<int> values;
  final int value;
  final void Function(int) onChanged;

  const _ValueWheel({required this.theme, required this.values, required this.value, required this.onChanged});

  @override
  State<_ValueWheel> createState() => _ValueWheelState();
}

class _ValueWheelState extends State<_ValueWheel> {
  late final FixedExtentScrollController _controller;

  @override
  void initState() {
    super.initState();
    _controller = FixedExtentScrollController(
        initialItem: widget.values.indexOf(widget.value).clamp(0, widget.values.length - 1));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.theme;
    return ScrollConfiguration(
      // A mouse drags the wheel as a finger does.
      behavior: ScrollConfiguration.of(context).copyWith(dragDevices: PointerDeviceKind.values.toSet()),
      child: CupertinoPicker.builder(
        scrollController: _controller,
        itemExtent: 44,
        childCount: widget.values.length,
        selectionOverlay: Container(
          margin: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: t.accDim,
            border: Border.all(color: t.accBdr, width: 1.5),
            borderRadius: BorderRadius.circular(9),
          ),
        ),
        onSelectedItemChanged: (i) => widget.onChanged(widget.values[i]),
        itemBuilder: (context, i) => Center(
          child: Text('${widget.values[i]}',
              style: TextStyle(fontSize: 21, fontWeight: FontWeight.w700, color: t.tx)),
        ),
      ),
    );
  }
}
