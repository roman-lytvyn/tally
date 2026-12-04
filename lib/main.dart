import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'theme.dart';
import 'models.dart';
import 'scoring.dart';
import 'l10n.dart';
import 'layout.dart';
import 'screens/setup_screen.dart';
import 'screens/game_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/win_screen.dart';
import 'screens/rules_screen.dart';
import 'screens/about_screen.dart';
import 'window_title.dart';

/// The widest the app grows; a wider window shows its background on both sides.
const maxAppWidth = 560.0;

const _storeKey = 'deberc_v2';
const _themeKey = 'deberc_theme';
const _styleKey = 'deberc_style';
const _langKey  = 'deberc_lang';
const _valueKey = 'deberc_value_input';
const _dealerMustPlayKey = 'deberc_dealer_must_play';
const _tieRuleKey = 'deberc_tie_rule';
const _finishRuleKey = 'deberc_finish_rule';
const _penaltiesKey = 'deberc_penalties';
const _landscapeKey = 'deberc_landscape';

/// The game this app is built for, chosen at build time with `--dart-define=GAME=<id>`.
const _game = String.fromEnvironment('GAME', defaultValue: 'deberc');

enum AppScreen { setup, game, settings, win, rules, about }

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(DebertsApp(rules: GameRules.of(_game)));
}

class DebertsApp extends StatelessWidget {
  /// The game the app keeps score for.
  final GameRules rules;
  const DebertsApp({super.key, this.rules = GameRules.deberc});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: AppStrings('en', rules).appTitle,
    debugShowCheckedModeBanner: false,
    home: AppRoot(rules: rules),
  );
}

class AppRoot extends StatefulWidget {
  final GameRules rules;
  const AppRoot({super.key, this.rules = GameRules.deberc});
  @override
  State<AppRoot> createState() => _AppRootState();
}

class _AppRootState extends State<AppRoot> {
  String _themeMode = 'system';
  bool _landscapeAllowed = true;
  String _scoreStyle = 'traditional';
  String _valueInput = 'counters';
  String _lang = 'uk';
  AppScreen _screen = AppScreen.setup;
  AppScreen _prevScreen = AppScreen.setup;

  List<String> _teamNames = ['', ''];
  late int _scoreLimit = widget.rules.defaultScoreLimit;
  int _firstDealer = 0;
  // The rules of the game being played, and those set in the settings for
  // new games; a game keeps the rules it started with.
  bool _dealerMustPlay = true;
  TieRule _tieRule = TieRule.hanging;
  FinishRule _finishRule = FinishRule.mostPoints;
  bool _newDealerMustPlay = true;
  TieRule _newTieRule = TieRule.hanging;
  FinishRule _newFinishRule = FinishRule.mostPoints;
  Penalties _penalties = const Penalties();
  Penalties _newPenalties = const Penalties();
  int _players = 4;
  List<Round> _rounds = [];
  GameState? _savedGame;

  SharedPreferences? _prefs;
  bool _ready = false;

  GameState get _game => GameState(
    rules: widget.rules,
    teamNames: AppStrings(_lang, widget.rules).namesOrDefaults(_teamNames, _players), scoreLimit: _scoreLimit,
    rounds: _rounds, firstDealer: _firstDealer,
    dealerMustPlay: _dealerMustPlay, tieRule: _tieRule, finishRule: _finishRule, players: _players,
    // Penalties apply only where the game has them.
    penalties: widget.rules.hasPenalties ? _penalties : const Penalties(),
  );

  /// Switches between team and individual play, starting from the default
  /// names whenever the number of sides changes.
  void _setPlayers(int players) {
    if (players == _players) return;
    final strings = AppStrings(_lang, widget.rules);
    setState(() {
      final wasTeams = _players == 4;
      _players = players;
      final defaults = strings.defaultNames(players);
      _teamNames = wasTeams == (players == 4)
          ? [for (var i = 0; i < defaults.length; i++) i < _teamNames.length ? _teamNames[i] : defaults[i]]
          : defaults;
      if (_firstDealer >= sidesFor(players)) _firstDealer = 0;
    });
  }

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final prefs = await SharedPreferences.getInstance();
    // Until a theme is chosen the app follows the device.
    final theme = prefs.getString(_themeKey) ?? 'system';
    final style = prefs.getString(_styleKey) ?? 'traditional';
    final landscape = prefs.getBool(_landscapeKey) ?? true;
    final valueIn = prefs.getString(_valueKey) ?? 'counters';
    final dealerMustPlay = prefs.getBool(_dealerMustPlayKey) ?? true;
    final tieRule = TieRule.values.asNameMap()[prefs.getString(_tieRuleKey)] ??
        (widget.rules.tieFallsByDefault ? TieRule.opponentsTakeAll : TieRule.hanging);
    final finishRule = FinishRule.values.asNameMap()[prefs.getString(_finishRuleKey)] ?? FinishRule.mostPoints;
    var penalties = const Penalties();
    try {
      final rawPenalties = prefs.getString(_penaltiesKey);
      if (rawPenalties != null) penalties = Penalties.fromJson(jsonDecode(rawPenalties) as Map<String, dynamic>);
    } catch (_) {}
    // Until a language is chosen the app follows the device where players of
    // the game commonly speak its language, and is in English elsewhere.
    final lang  = prefs.getString(_langKey)
        ?? defaultLanguage(widget.rules, WidgetsBinding.instance.platformDispatcher.locale.languageCode);
    final raw   = prefs.getString(_storeKey);

    GameState? saved;
    if (raw != null) {
      try {
        final data = jsonDecode(raw) as Map<String, dynamic>;
        if (data['screen'] == 'game') saved = GameState.fromJson(data, rules: widget.rules);
      } catch (_) {}
    }

    final rules = widget.rules;
    final fixed = rules.hasFixedTableRules;
    final resolvedLang = kLanguages.contains(lang) ? lang : 'en';
    final defaultNames = AppStrings(resolvedLang, widget.rules).defaultNames(4);

    if (!mounted) return;
    setState(() {
      _prefs       = prefs;
      _landscapeAllowed = landscape;
      _themeMode   = ['dark', 'light', 'system'].contains(theme) ? theme : 'system';
      _scoreStyle  = style == 'normal' || !rules.hasCirclesAndSticks ? 'normal' : 'traditional';
      _valueInput  = valueIn == 'wheel' && !rules.hasContracts ? 'wheel' : 'counters';
      // Where the game sets the table rules, they are not taken from settings.
      _newDealerMustPlay = fixed ? false : dealerMustPlay;
      _newTieRule  = fixed ? TieRule.hanging : tieRule;
      _newFinishRule = fixed ? FinishRule.mostPoints : finishRule;
      _dealerMustPlay = _newDealerMustPlay;
      _tieRule = _newTieRule;
      _finishRule = _newFinishRule;
      _newPenalties = penalties;
      _lang      = resolvedLang;
      _teamNames   = saved?.teamNames ?? defaultNames;
      _players     = saved?.players ??
          (rules.playerCounts.contains(4) ? 4 : rules.playerCounts.last);
      _savedGame   = saved;
      _ready       = true;
    });
  }

  void _persist() {
    if (tally(_game).winner != null) {
      _prefs?.remove(_storeKey);
    } else {
      _prefs?.setString(_storeKey, jsonEncode(_game.toJson()));
    }
  }

  /// Switches the language; names still at their defaults follow it.
  void _setLang(String lang) {
    final before = AppStrings(_lang, widget.rules).defaultNames(_players);
    final after = AppStrings(lang, widget.rules).defaultNames(_players);
    setState(() {
      _lang = lang;
      _teamNames = [for (var i = 0; i < _teamNames.length; i++) _teamNames[i] == before[i] ? after[i] : _teamNames[i]];
    });
    _prefs?.setString(_langKey, lang);
    if (_rounds.isNotEmpty) _persist();
  }

  void _goTo(AppScreen s) => setState(() { _prevScreen = _screen; _screen = s; });

  void _startNew() {
    setState(() {
      _teamNames = _game.teamNames; _rounds = []; _savedGame = null;
      _dealerMustPlay = _newDealerMustPlay; _tieRule = _newTieRule; _finishRule = _newFinishRule;
      _penalties = _newPenalties;
    });
    _prefs?.remove(_storeKey);
    _goTo(AppScreen.game);
    WidgetsBinding.instance.addPostFrameCallback((_) => _persist());
  }

  void _continueSaved() {
    final g = _savedGame;
    if (g == null) return;
    setState(() {
      _teamNames = g.teamNames; _scoreLimit = g.scoreLimit;
      _rounds = g.rounds; _firstDealer = g.firstDealer;
      _dealerMustPlay = g.dealerMustPlay; _tieRule = g.tieRule; _finishRule = g.finishRule;
      _penalties = g.penalties;
      _players = g.players;
      _savedGame = null;
    });
    _goTo(AppScreen.game);
  }

  /// Replaces the list of deals and moves to whichever screen the new score
  /// calls for, so adding, correcting and removing a deal all end the same way.
  void _setRounds(List<Round> rounds) {
    setState(() => _rounds = rounds);
    _persist();
    final over = tally(_game).winner != null;
    if (over && _screen != AppScreen.win) _goTo(AppScreen.win);
    if (!over && _screen == AppScreen.win) _goTo(AppScreen.game);
  }

  void _addRound(Round rd) => _setRounds([..._rounds, rd]);

  void _replaceRound(int index, Round rd) => _setRounds([..._rounds]..[index] = rd);

  void _removeRound(int index) => _setRounds([..._rounds]..removeAt(index));

  void _undoLast() {
    if (_rounds.isNotEmpty) _removeRound(_rounds.length - 1);
  }

  /// Whether the screen is held in portrait only, as last requested.
  bool? _portraitOnly;

  /// The size in logical pixels of the screen the app runs on, never smaller
  /// than the app's own window.
  Size _screenSize(BuildContext context) {
    final window = MediaQuery.sizeOf(context);
    final view = View.maybeOf(context);
    final display = view?.display;
    if (display == null || display.devicePixelRatio <= 0) return window;
    final screen = display.size / display.devicePixelRatio;
    return Size(math.max(screen.width, window.width), math.max(screen.height, window.height));
  }

  /// Keeps a small phone in portrait. A screen whose longer side is large
  /// enough for two columns (a big phone, a tablet, an unfolded phone) turns
  /// freely unless the user switched landscape off in the settings.
  void _fitOrientation(BuildContext context) {
    // The device screen decides, not the window: a tablet may show the app in
    // a narrow window in the middle of its landscape screen, and holding that
    // window in portrait would keep it there.
    final size = _screenSize(context);
    final portraitOnly = size.shortestSide < 600 && !(_landscapeAllowed && canTurnToLandscape(size));
    if (portraitOnly == _portraitOnly) return;
    _portraitOnly = portraitOnly;
    SystemChrome.setPreferredOrientations(portraitOnly ? [DeviceOrientation.portraitUp] : []);
  }

  @override
  Widget build(BuildContext context) {
    _fitOrientation(context);
    if (!_ready) return Container(color: const Color(0xFF111118));

    final isDark = switch (_themeMode) {
      'dark'  => true,
      'light' => false,
      _       => MediaQuery.platformBrightnessOf(context) == Brightness.dark,
    };
    final theme   = AppTheme(isDark);
    final strings = AppStrings(_lang, widget.rules);

    SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
      // iOS goes by the brightness of the bar itself rather than of its icons.
      statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
      systemNavigationBarColor: theme.bg,
      systemNavigationBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
    ));

    // The system Back button goes where the screen's own back arrow goes; only
    // the start screen leaves the app. The game screen handles it itself.
    return PopScope(
      canPop: _screen == AppScreen.setup,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        switch (_screen) {
          case AppScreen.rules || AppScreen.win: _goTo(AppScreen.setup);
          case AppScreen.settings: _goTo(_prevScreen);
          case AppScreen.about: setState(() => _screen = AppScreen.settings);
          case AppScreen.setup || AppScreen.game: break;
        }
      },
      child: _framed(theme, strings),
    );
  }

  Widget _framed(AppTheme theme, AppStrings strings) {
    // The name the system shows for the app, and the title of its desktop
    // window, follow the chosen language.
    return WindowTitle(
      title: strings.appTitle,
      child: Title(
        title: strings.appTitle,
        color: theme.acc,
        // Arabic reads right to left, whatever the device language is.
        child: Directionality(
          textDirection: strings.isRtl ? TextDirection.rtl : TextDirection.ltr,
          // On a wide screen the app keeps the width of a large phone, centred
          // on its own background and edged like its cards.
          child: DecoratedBox(
            decoration: BoxDecoration(color: theme.bg, gradient: theme.setupGradient),
            child: LayoutBuilder(builder: (context, box) {
              // The start, game, settings and rules screens use two columns when the
              // window is wide and short; the others stay phone-sized.
              final split = isWideLayout(Size(box.maxWidth, box.maxHeight)) &&
                  (_screen == AppScreen.setup || _screen == AppScreen.game || _screen == AppScreen.settings ||
                      _screen == AppScreen.rules || _screen == AppScreen.about || _screen == AppScreen.win);
              final limit = split ? maxWideAppWidth : maxAppWidth;
              // On a very large screen everything is drawn bigger instead of
              // leaving the space empty: the layout runs at a smaller virtual
              // size and is scaled up to fill the window.
              final scale = bigScreenScale(Size(box.maxWidth, box.maxHeight));
              final virtual = Size(box.maxWidth / scale, box.maxHeight / scale);
              final edge = virtual.width > limit ? BorderSide(color: theme.bdr) : BorderSide.none;
              final media = MediaQuery.of(context);
              final content = MediaQuery(
                data: media.copyWith(
                  size: virtual,
                  padding: media.padding / scale,
                  viewPadding: media.viewPadding / scale,
                  viewInsets: media.viewInsets / scale,
                ),
                child: Center(
                  child: Container(
                    constraints: BoxConstraints(maxWidth: limit),
                    decoration: BoxDecoration(border: Border(left: edge, right: edge)),
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 250),
                      child: _buildScreen(theme, strings),
                    ),
                  ),
                ),
              );
              if (scale == 1) return content;
              return FittedBox(
                fit: BoxFit.fill,
                child: SizedBox(width: virtual.width, height: virtual.height, child: content),
              );
            }),
          ),
        ),
      ),
    );
  }

  Widget _buildScreen(AppTheme theme, AppStrings strings) {
    switch (_screen) {
      case AppScreen.setup:
        return SetupScreen(
          key: const ValueKey('setup'),
          theme: theme, strings: strings, rules: widget.rules,
          teamNames: _teamNames,
          players: _players, onPlayersChanged: _setPlayers,
          scoreLimit: _scoreLimit, firstDealer: _firstDealer, hasSavedGame: _savedGame != null,
          onTeamNamesChanged: (v) => setState(() => _teamNames = v),
          onScoreLimitChanged: (v) => setState(() => _scoreLimit = v),
          onFirstDealerChanged: (v) => setState(() => _firstDealer = v),
          onNewGame: _startNew, onContinue: _continueSaved,
          onSettings: () => _goTo(AppScreen.settings),
          onRules: () => _goTo(AppScreen.rules),
        );
      case AppScreen.rules:
        return RulesScreen(
          key: const ValueKey('rules'),
          theme: theme, strings: strings,
          onBack: () => _goTo(AppScreen.setup),
        );
      case AppScreen.game:
        return GameScreen(
          key: const ValueKey('game'),
          theme: theme, strings: strings, rules: widget.rules,
          teamNames: _game.teamNames, scoreLimit: _scoreLimit, players: _players,
          dealerMustPlay: _dealerMustPlay, tieRule: _tieRule,
          showBaits: _game.penalties.bait != BaitPenalty.none,
          rounds: _rounds, tally: tally(_game),
          scoreStyle: _scoreStyle, valueInput: _valueInput,
          onAddRound: _addRound, onReplaceRound: _replaceRound, onRemoveRound: _removeRound,
          onUndo: _undoLast,
          onBack: () {
            if (_rounds.isNotEmpty) setState(() => _savedGame = _game);
            _goTo(AppScreen.setup);
          },
          onSettings: () => _goTo(AppScreen.settings),
        );
      case AppScreen.settings:
        return SettingsScreen(
          key: const ValueKey('settings'),
          theme: theme, strings: strings, rules: widget.rules,
          scoreStyle: _scoreStyle, valueInput: _valueInput, lang: _lang,
          themeMode: _themeMode,
          landscapeAllowed: _landscapeAllowed,
          onLandscapeChanged: (v) {
            setState(() => _landscapeAllowed = v);
            _prefs?.setBool(_landscapeKey, v);
          },
          dealerMustPlay: _newDealerMustPlay, tieRule: _newTieRule, finishRule: _newFinishRule,
          penalties: _newPenalties,
          onPenaltiesChanged: (v) {
            setState(() => _newPenalties = v);
            _prefs?.setString(_penaltiesKey, jsonEncode(v.toJson()));
          },
          onDealerMustPlayChanged: (v) {
            setState(() => _newDealerMustPlay = v);
            _prefs?.setBool(_dealerMustPlayKey, v);
          },
          onTieRuleChanged: (v) {
            setState(() => _newTieRule = v);
            _prefs?.setString(_tieRuleKey, v.name);
          },
          onFinishRuleChanged: (v) {
            setState(() => _newFinishRule = v);
            _prefs?.setString(_finishRuleKey, v.name);
          },
          onThemeModeChanged: (v) {
            setState(() => _themeMode = v);
            _prefs?.setString(_themeKey, v);
          },
          onScoreStyleChanged: (v) {
            setState(() => _scoreStyle = v);
            _prefs?.setString(_styleKey, v);
          },
          onValueInputChanged: (v) {
            setState(() => _valueInput = v);
            _prefs?.setString(_valueKey, v);
          },
          onLangChanged: _setLang,
          onAbout: () => setState(() => _screen = AppScreen.about),
          onBack: () => _goTo(_prevScreen),
        );
      case AppScreen.about:
        return AboutScreen(
          key: const ValueKey('about'),
          theme: theme, strings: strings,
          onBack: () => setState(() => _screen = AppScreen.settings),
        );
      case AppScreen.win:
        final t = tally(_game);
        return WinScreen(
          key: const ValueKey('win'),
          theme: theme, strings: strings,
          teamNames: _game.teamNames, scores: t.totals, players: _players,
          winner: t.winner ?? 0,
          fireworks: _game.rounds.any((r) => r.deberc != null),
          onUndo: _undoLast,
          onNewGame: () => _goTo(AppScreen.setup),
        );
    }
  }
}
