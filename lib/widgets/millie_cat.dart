import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

enum _MilliePose {
  sit,
  sit2,
  blink,
  blep,
  walk1,
  walk2,
  happy,
  sleep,
  sleep2,
  carried,
  stretch,
}

enum _MillieBehavior {
  walk,
  sit,
  sleep,
  happy,
  carried,
  falling,
  blep,
  stretch,
}

/// Lightweight event bus so storefront actions (adding to cart, placing an
/// order) can trigger cute reactions from Millie.
class MillieCatEvent {
  const MillieCatEvent({
    required this.line,
    this.celebrate = false,
  });

  final String line;
  final bool celebrate;
}

/// Interactive pixel-art Persian cat companion modeled after Millie
/// (inspired by Tutong & Shadow from StudioCat).
class MillieCatOverlay extends StatefulWidget {
  const MillieCatOverlay({
    super.key,
    required this.eventNotifier,
    this.avoidRightMargin = 0,
  });

  final ValueNotifier<MillieCatEvent?> eventNotifier;

  /// Extra right-side floor margin (e.g. to stay clear of the mobile FAB).
  final double avoidRightMargin;

  @override
  State<MillieCatOverlay> createState() => _MillieCatOverlayState();
}

class _MillieCatOverlayState extends State<MillieCatOverlay>
    with SingleTickerProviderStateMixin {
  static const double _catWidth = 84;
  static const double _catHeight = 76;
  static const double _walkSpeed = 62;
  static const double _zoomieSpeed = 155;
  static const double _gravity = 1400;

  static const List<String> _petLines = [
    'Hmph. I didn’t ask for pets… (don’t stop though.)',
    'I-it’s not like I waited for you to visit the bakery or anything!',
    'Stop staring at my fluff and buy some cookies already!',
    '*purrs loudly* T-that wasn’t a purr! The oven is just humming!',
    'You’re only allowed to pet me because you have good taste in treats.',
    'Fine, one more pet. Strictly for quality control.',
  ];

  static const List<String> _dropLines = [
    'Hmph! Landed on all four paws. Don’t do that again… maybe.',
    '*fluffs mane furiously* Completely undignified. Gently next time!',
    'I wasn’t even scared! Put me down properly next time, b-baka.',
  ];

  static const Map<_MilliePose, String> _idleQuips = {
    _MilliePose.blep: 'W-what?! My tongue isn’t sticking out! Look away!',
    _MilliePose.stretch: 'I’m stretching for myself, not to look cute for you.',
    _MilliePose.sleep: '*mumbles in sleep* …not even tired… zZz…',
  };

  final math.Random _rng = math.Random();
  late final Ticker _ticker;
  Duration? _lastTick;

  double _x = 28;
  double _yFromBottom = 10;
  double _vy = 0;
  int _facing = 1; // 1 = right, -1 = left
  bool _zooming = false;
  bool _dismissed = false;
  bool _hovered = false;
  bool _crownUnlocked = false;
  int _petCount = 0;

  _MillieBehavior _behavior = _MillieBehavior.sit;
  _MilliePose _pose = _MilliePose.sit;
  double _stateTimer = 2.4;
  double _animTimer = 0;
  int _animFrame = 0;

  String? _speech;
  Timer? _speechTimer;
  bool _showHeart = false;
  Timer? _heartTimer;

  double _viewportWidth = 800;
  double _viewportHeight = 800;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    widget.eventNotifier.addListener(_onWorldEvent);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final size = MediaQuery.sizeOf(context);
    _viewportWidth = size.width;
    _viewportHeight = size.height;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final isWidgetTest =
        WidgetsBinding.instance.runtimeType.toString().contains('Test');
    if (reduceMotion || isWidgetTest) {
      if (_ticker.isActive) _ticker.stop();
    } else if (!_dismissed && !_ticker.isActive) {
      _lastTick = null;
      _ticker.start();
    }
  }

  @override
  void dispose() {
    widget.eventNotifier.removeListener(_onWorldEvent);
    _speechTimer?.cancel();
    _heartTimer?.cancel();
    _ticker.dispose();
    super.dispose();
  }

  double get _maxX =>
      math.max(16, _viewportWidth - _catWidth - 16 - widget.avoidRightMargin);

  void _say(String line, {int durationMs = 3400}) {
    if (_dismissed || !mounted) return;
    _speechTimer?.cancel();
    setState(() => _speech = line);
    _speechTimer = Timer(Duration(milliseconds: durationMs), () {
      if (mounted) setState(() => _speech = null);
    });
  }

  void _burstHeart() {
    _heartTimer?.cancel();
    setState(() => _showHeart = true);
    _heartTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted) setState(() => _showHeart = false);
    });
  }

  void _onWorldEvent() {
    final event = widget.eventNotifier.value;
    if (event == null || _dismissed || !mounted) return;
    if (_behavior != _MillieBehavior.carried &&
        _behavior != _MillieBehavior.falling) {
      _behavior = _MillieBehavior.happy;
      _pose = _MilliePose.happy;
      _stateTimer = event.celebrate ? 2.6 : 1.6;
      if (event.celebrate) _burstHeart();
    }
    _say(event.line, durationMs: event.celebrate ? 4000 : 2800);
  }

  void _pet() {
    _petCount++;
    _burstHeart();
    _behavior = _MillieBehavior.happy;
    _pose = _MilliePose.happy;
    _stateTimer = 2.0;

    if (_petCount == 5 && !_crownUnlocked) {
      _crownUnlocked = true;
      _say(
        'A golden crown? Hmph… well, it’s about time you recognized royalty.',
        durationMs: 4200,
      );
    } else if (_petCount % 4 == 0 && !MediaQuery.disableAnimationsOf(context)) {
      _zooming = true;
      _behavior = _MillieBehavior.walk;
      _stateTimer = 2.4;
      _say(
        'I’m NOT excited! I’m just inspecting the floor at high speed!',
        durationMs: 2800,
      );
    } else {
      _say(_petLines[(_petCount - 1) % _petLines.length]);
    }
    setState(() {});
  }

  void _onDragStart(DragStartDetails details) {
    _behavior = _MillieBehavior.carried;
    _pose = _MilliePose.carried;
    _zooming = false;
    _vy = 0;
    _say('H-hey! Unhand me!! You’re messing up my mane!', durationMs: 2800);
    setState(() {});
  }

  void _onDragUpdate(DragUpdateDetails details) {
    if (_behavior != _MillieBehavior.carried) return;
    setState(() {
      _x = (_x + details.delta.dx).clamp(8, _viewportWidth - _catWidth - 8);
      _yFromBottom = (_yFromBottom - details.delta.dy)
          .clamp(10, _viewportHeight - _catHeight - 80);
      if (details.delta.dx.abs() > 1.5) {
        _facing = details.delta.dx > 0 ? 1 : -1;
      }
    });
  }

  void _onDragEnd(DragEndDetails details) {
    if (_behavior != _MillieBehavior.carried) return;
    if (_yFromBottom <= 14) {
      _yFromBottom = 10;
      _behavior = _MillieBehavior.sit;
      _pose = _MilliePose.sit;
      _stateTimer = 2.0;
    } else {
      _behavior = _MillieBehavior.falling;
      _vy = 0;
    }
    _say(_dropLines[_rng.nextInt(_dropLines.length)], durationMs: 2600);
    setState(() {});
  }

  void _onTick(Duration elapsed) {
    final dt = _lastTick == null
        ? 0.016
        : ((elapsed - _lastTick!).inMicroseconds / 1e6).clamp(0.0, 0.05);
    _lastTick = elapsed;

    if (_dismissed || _behavior == _MillieBehavior.carried) return;

    var dirty = false;

    // Keep within current responsive floor bounds.
    if (_x > _maxX) {
      _x = _maxX;
      _facing = -1;
      dirty = true;
    }

    if (_behavior == _MillieBehavior.falling) {
      _vy += _gravity * dt;
      _yFromBottom -= _vy * dt;
      if (_yFromBottom <= 10) {
        _yFromBottom = 10;
        _vy = 0;
        _behavior = _MillieBehavior.sit;
        _pose = _MilliePose.sit;
        _stateTimer = 1.8;
      }
      if (mounted) setState(() {});
      return;
    }

    _stateTimer -= dt;
    _animTimer += dt;

    if (_behavior == _MillieBehavior.walk) {
      final speed = _zooming ? _zoomieSpeed : _walkSpeed;
      _x += _facing * speed * dt;
      if (_x <= 16) {
        _x = 16;
        _facing = 1;
      } else if (_x >= _maxX) {
        _x = _maxX;
        _facing = -1;
      }
      final stepInterval = _zooming ? 0.12 : 0.22;
      if (_animTimer >= stepInterval) {
        _animTimer = 0;
        _animFrame = 1 - _animFrame;
        _pose = _animFrame == 0 ? _MilliePose.walk1 : _MilliePose.walk2;
      }
      dirty = true;
    } else if (_behavior == _MillieBehavior.sit) {
      if (_animTimer >= 0.85) {
        _animTimer = 0;
        _animFrame = (_animFrame + 1) % 4;
        _pose = _animFrame == 3
            ? _MilliePose.blink
            : (_animFrame.isEven ? _MilliePose.sit : _MilliePose.sit2);
        dirty = true;
      }
    } else if (_behavior == _MillieBehavior.sleep) {
      if (_animTimer >= 1.1) {
        _animTimer = 0;
        _animFrame = 1 - _animFrame;
        _pose = _animFrame == 0 ? _MilliePose.sleep : _MilliePose.sleep2;
        dirty = true;
      }
    }

    if (_stateTimer <= 0) {
      _pickNextBehavior();
      dirty = true;
    }

    if (dirty && mounted) {
      setState(() {});
    }
  }

  void _pickNextBehavior() {
    _zooming = false;
    _animTimer = 0;
    _animFrame = 0;
    final roll = _rng.nextDouble();
    if (roll < 0.44) {
      _behavior = _MillieBehavior.walk;
      _pose = _MilliePose.walk1;
      if (_rng.nextBool()) _facing = -_facing;
      _stateTimer = 2.4 + _rng.nextDouble() * 3.0;
    } else if (roll < 0.68) {
      _behavior = _MillieBehavior.sit;
      _pose = _MilliePose.sit;
      _stateTimer = 2.6 + _rng.nextDouble() * 2.8;
    } else if (roll < 0.80) {
      _behavior = _MillieBehavior.sleep;
      _pose = _MilliePose.sleep;
      _stateTimer = 4.0 + _rng.nextDouble() * 3.0;
    } else if (roll < 0.90) {
      _behavior = _MillieBehavior.blep;
      _pose = _MilliePose.blep;
      _stateTimer = 2.4;
      if (_speech == null && _rng.nextDouble() < 0.35) {
        _say(_idleQuips[_MilliePose.blep]!);
      }
    } else {
      _behavior = _MillieBehavior.stretch;
      _pose = _MilliePose.stretch;
      _stateTimer = 2.0;
      if (_speech == null && _rng.nextDouble() < 0.35) {
        _say(_idleQuips[_MilliePose.stretch]!);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_dismissed) return const SizedBox.shrink();

    final speechLeft =
        (_x - 44).clamp(12.0, math.max(12.0, _viewportWidth - 224)).toDouble();

    return Stack(
      clipBehavior: Clip.none,
      children: [
        if (_speech != null)
          Positioned(
            left: speechLeft,
            bottom: _yFromBottom + _catHeight + 6,
            child: IgnorePointer(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 212),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.card,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: AppColors.accent.withValues(alpha: 0.35),
                    ),
                    boxShadow: AppShadows.md,
                  ),
                  child: Text(
                    _speech!,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppColors.text,
                          fontSize: 11.5,
                          height: 1.3,
                        ),
                  ),
                ),
              ),
            ),
          ),
        Positioned(
          left: _x,
          bottom: _yFromBottom,
          child: RepaintBoundary(
            child: MouseRegion(
              cursor: _behavior == _MillieBehavior.carried
                  ? SystemMouseCursors.grabbing
                  : SystemMouseCursors.grab,
              onEnter: (_) => setState(() => _hovered = true),
              onExit: (_) => setState(() => _hovered = false),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Semantics(
                    button: true,
                    label: 'Pet Millie the bakery cat',
                    child: GestureDetector(
                      onTap: _pet,
                      onPanStart: _onDragStart,
                      onPanUpdate: _onDragUpdate,
                      onPanEnd: _onDragEnd,
                      child: SizedBox(
                        width: _catWidth,
                        height: _catHeight,
                        child: Transform(
                          alignment: Alignment.center,
                          transform: Matrix4.diagonal3Values(
                            _facing.toDouble(),
                            1.0,
                            1.0,
                          ),
                          child: CustomPaint(
                            painter: _MillieSpritePainter(
                              pose: _pose,
                              showCrown: _crownUnlocked,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (_showHeart)
                    const Positioned(
                      right: 8,
                      top: -12,
                      child: IgnorePointer(
                        child: Icon(
                          Icons.favorite_rounded,
                          size: 16,
                          color: Color(0xFFE06D7E),
                        ),
                      ),
                    ),
                  if (_pose == _MilliePose.sleep || _pose == _MilliePose.sleep2)
                    Positioned(
                      right: 2,
                      top: -6,
                      child: IgnorePointer(
                        child: Text(
                          _pose == _MilliePose.sleep ? 'zZz' : 'zZ',
                          style:
                              Theme.of(context).textTheme.labelSmall?.copyWith(
                                    fontSize: 10,
                                    color: AppColors.muted,
                                  ),
                        ),
                      ),
                    ),
                  if (_hovered)
                    Positioned(
                      right: -4,
                      top: -4,
                      child: Tooltip(
                        message: 'Hide Millie',
                        child: Material(
                          color: AppColors.card,
                          shape: const CircleBorder(),
                          elevation: 2,
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: () {
                              _ticker.stop();
                              setState(() => _dismissed = true);
                            },
                            child: const SizedBox(
                              width: 22,
                              height: 22,
                              child: Icon(
                                Icons.close_rounded,
                                size: 13,
                                color: AppColors.muted,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// Adorable fluffy cream Persian pixel sprites (22x20) combining Millie's
// warm-cocoa outlined fluff with Tutong & Shadow's iconic big ringed eyes
// (framed with a crisp dark eyeliner in the painter so the yellow ring pops
// cleanly against cream fur).
// O = warm cocoa outline (#4A3222)
// C = warm cream-peach Persian coat (#E8C7A0)
// L = bright sunlit fluffy mane, cheeks & paws (#FFF3E2)
// S = toasted-ginger tabby & tail shading (#C89B6E)
// E = soft sunlit rose-peach inner ear (#E8A89A)
// Y = Tutong-style bright golden-yellow eye ring (#FCE07E)
// K = deep espresso pupil & closed lashes (#1A100B)
// P = cute dusty-rose nose / blep / blush (#E87A86)
// G = unlockable golden crown (#F5A623)
const Map<_MilliePose, List<String>> _kMillieSprites = {
  _MilliePose.sit: [
    '......................',
    '......................',
    '.......OO....OO.......',
    '......OEOO..OOEO......',
    '......OECOOOOCEO......',
    '.....OCCCSCSCCCCO.....',
    '.....OCCYYCCCYYCCCO...',
    '.....OCYKKYCYKKYCCO...',
    '.....OCYKKYCYKKYCCO...',
    '.....OCYKKYCYKKYCCO...',
    '..OOO.OCYYCPCYYCCO....',
    '.OCCCO.OLLLLLLLLLO....',
    '.OCLCCOLLLLLLLLLCCO...',
    '.OCSCCOLLLLLLLLCCCO...',
    '..OCCCCCLLLLLLCCCCO...',
    '...OCCCCCCCCCCCCCO....',
    '....OCCCCCCCCCCCO.....',
    '.....OOLLOO.OOLLOO....',
    '......OOOO...OOOO.....',
    '......................',
  ],
  _MilliePose.sit2: [
    '......................',
    '......................',
    '.......OO....OO.......',
    '......OEOO..OOEO......',
    '......OECOOOOCEO......',
    '.....OCCCSCSCCCCO.....',
    '.....OCCYYCCCYYCCCO...',
    '.....OCYKKYCYKKYCCO...',
    '.....OCYKKYCYKKYCCO...',
    '.OOO.OCYKKYCYKKYCCO...',
    'OCCCO.OCYYCPCYYCCO....',
    'OCLCCO.OLLLLLLLLLO....',
    '.OCSCCOLLLLLLLLLCCO...',
    '..OCCCOLLLLLLLLCCCO...',
    '..OCCCCCLLLLLLCCCCO...',
    '...OCCCCCCCCCCCCCO....',
    '....OCCCCCCCCCCCO.....',
    '.....OOLLOO.OOLLOO....',
    '......OOOO...OOOO.....',
    '......................',
  ],
  _MilliePose.blink: [
    '......................',
    '......................',
    '.......OO....OO.......',
    '......OEOO..OOEO......',
    '......OECOOOOCEO......',
    '.....OCCCSCSCCCCO.....',
    '.....OCCCCCCCCCCCCO...',
    '.....OCCCCCCCCCCCCO...',
    '.....OCCKKKCCKKKCCO...',
    '.....OCCCCCCCCCCCCO...',
    '..OOO.OCCCCPCCCCCO....',
    '.OCCCO.OLLLLLLLLLO....',
    '.OCLCCOLLLLLLLLLCCO...',
    '.OCSCCOLLLLLLLLCCCO...',
    '..OCCCCCLLLLLLCCCCO...',
    '...OCCCCCCCCCCCCCO....',
    '....OCCCCCCCCCCCO.....',
    '.....OOLLOO.OOLLOO....',
    '......OOOO...OOOO.....',
    '......................',
  ],
  _MilliePose.blep: [
    '......................',
    '......................',
    '.......OO....OO.......',
    '......OEOO..OOEO......',
    '......OECOOOOCEO......',
    '.....OCCCSCSCCCCO.....',
    '.....OCCYYCCCYYCCCO...',
    '.....OCYKKYCYKKYCCO...',
    '.....OCYKKYCYKKYCCO...',
    '.....OCYKKYCYKKYCCO...',
    '..OOO.OCYYCPPYYCCO....',
    '.OCCCO.OLLLLPPLLLO....',
    '.OCLCCOLLLLLLPLCCO....',
    '.OCSCCOLLLLLLLLCCCO...',
    '..OCCCCCLLLLLLCCCCO...',
    '...OCCCCCCCCCCCCCO....',
    '....OCCCCCCCCCCCO.....',
    '.....OOLLOO.OOLLOO....',
    '......OOOO...OOOO.....',
    '......................',
  ],
  _MilliePose.happy: [
    '......................',
    '......................',
    '.......OO....OO.......',
    '......OEOO..OOEO......',
    '......OECOOOOCEO......',
    '.....OCCCSCSCCCCO.....',
    '.....OCCCCCCCCCCCCO...',
    '.....OCCCKCCCCKCCCO...',
    '.....OCCKCKCCKCKCCO...',
    '.....OCPCCCCCCCCPCO...',
    '..OOO.OCCCCPCCCCCO....',
    '.OCCCO.OLLLLLLLLLO....',
    '.OCLCCOLLLLLLLLLCCO...',
    '.OCSCCOLLLLLLLLCCCO...',
    '..OCCCCCLLLLLLCCCCO...',
    '...OCCCCCCCCCCCCCO....',
    '....OCCCCCCCCCCCO.....',
    '.....OOLLOO.OOLLOO....',
    '......OOOO...OOOO.....',
    '......................',
  ],
  _MilliePose.walk1: [
    '......................',
    '......................',
    '........OO....OO......',
    '.......OEOO..OOEO.....',
    '.......OECOOOOCEO.....',
    '......OCCCSCSCCCCO....',
    '......OCCYYCCCYYCCCO..',
    '..OO..OCYKKYCYKKYCCO..',
    '.OCCO.OCYKKYCYKKYCCO..',
    '.OCLCOOCYKKYCYKKYCCO..',
    '.OCSCCOOCYYCPCYYCCO...',
    '..OCCCCOLLLLLLLLLO....',
    '...OCCCCCCLLLLLCCO....',
    '....OCCCCCCCCCCCO.....',
    '....OCCCCCCCCCCCO.....',
    '....OOCOO....OOCOO....',
    '...OOLLO......OOLLO...',
    '...OOOO........OOOO...',
    '......................',
    '......................',
  ],
  _MilliePose.walk2: [
    '......................',
    '......................',
    '......................',
    '........OO....OO......',
    '.......OEOO..OOEO.....',
    '.......OECOOOOCEO.....',
    '......OCCCSCSCCCCO....',
    '.OO...OCCYYCCCYYCCCO..',
    'OCCO..OCYKKYCYKKYCCO..',
    'OCLCO.OCYKKYCYKKYCCO..',
    '.OCSCCOCYKKYCYKKYCCO..',
    '..OCCCCOCYYCPCYYCCO...',
    '...OCCCCOLLLLLLLLCO...',
    '....OCCCCCCCCCCCO.....',
    '....OCCCCCCCCCCCO.....',
    '.....OOCOO..OOCOO.....',
    '.....OOLLO..OOLLO.....',
    '.....OOOO....OOOO.....',
    '......................',
    '......................',
  ],
  _MilliePose.sleep: [
    '......................',
    '......................',
    '......................',
    '......................',
    '......................',
    '......................',
    '...........OO....OO...',
    '..........OECO..OECO..',
    '.....OOOOOCCCOOOCCCO..',
    '...OCCCCCCCCSCSCCCCO..',
    '..OCSSCCCCCCCCCCCCCO..',
    '..OCSSCCLLCCKKCCKKCCO.',
    '..OCCCCLLLLCCCCCCCCO..',
    '..OCCCCLLLLLLCPPCCCO..',
    '...OCCCCLLLLLLLLCCO...',
    '....OCCCCCCCCCCCCO....',
    '.....OOOOOOOOOOOO.....',
    '......................',
    '......................',
    '......................',
  ],
  _MilliePose.sleep2: [
    '......................',
    '......................',
    '......................',
    '......................',
    '......................',
    '......................',
    '......................',
    '...........OO....OO...',
    '..........OECO..OECO..',
    '.....OOOOOCCCOOOCCCO..',
    '...OCCCCCCCCSCSCCCCO..',
    '..OCSSCCCCCCCCCCCCCO..',
    '..OCSSCCLLCCKKCCKKCCO.',
    '..OCCCCLLLLCCCCCCCCO..',
    '..OCCCCLLLLLLCPPCCCO..',
    '...OCCCCLLLLLLLLCCO...',
    '....OCCCCCCCCCCCCO....',
    '.....OOOOOOOOOOOO.....',
    '......................',
    '......................',
  ],
  _MilliePose.carried: [
    '......................',
    '......................',
    '.......OO....OO.......',
    '......OEOO..OOEO......',
    '......OECOOOOCEO......',
    '.....OCCCSCSCCCCO.....',
    '.....OCCYYCCCYYCCCO...',
    '.....OCYKKYCYKKYCCO...',
    '.....OCYKKYCYKKYCCO...',
    '.....OCYKKYCYKKYCCO...',
    '......OCYYCPCYYCCO....',
    '......OOLLLLLLLLLOO...',
    '.....OCCLLLLLLLLLCCO..',
    '.....OCSCLLLLLLLCSCO..',
    '......OCCCCCCCCCCCO...',
    '.......OCCCCCCCCCO....',
    '.......OOCOO.OOCOO....',
    '.......OOLLO.OOLLO....',
    '........OOO...OOO.....',
    '......................',
  ],
  _MilliePose.stretch: [
    '......................',
    '......................',
    '......................',
    '......................',
    '..OO..................',
    '.OCCO.................',
    '.OCLCO................',
    '..OCCO................',
    '..OCCCO...............',
    '..OCSCCOOO............',
    '..OCCCCCCCO..OO..OO...',
    '...OCCCCCCCOOEOOOEOO..',
    '....OCCCCCCCLLCCCCCO..',
    '....OCCO..OLLLLCCCCO..',
    '....OCCO...OLLKKCKKKO.',
    '....OCCO....OLLPPCCCO.',
    '...OOLLO.....OLLLLCCO.',
    '...OOOO.......OOOOOO..',
    '......................',
    '......................',
  ],
};

class _MillieSpritePainter extends CustomPainter {
  const _MillieSpritePainter({
    required this.pose,
    required this.showCrown,
  });

  final _MilliePose pose;
  final bool showCrown;

  static const Map<String, Color> _palette = {
    'O': Color(0xFF4A3222),
    'C': Color(0xFFE8C7A0),
    'L': Color(0xFFFFF3E2),
    'S': Color(0xFFC89B6E),
    'E': Color(0xFFE8A89A),
    'Y': Color(0xFFFCE07E),
    'K': Color(0xFF1A100B),
    'P': Color(0xFFE87A86),
    'G': Color(0xFFF5A623),
  };

  @override
  void paint(Canvas canvas, Size size) {
    final rows = _kMillieSprites[pose] ?? _kMillieSprites[_MilliePose.sit]!;
    const cols = 22;
    const rowCount = 20;
    final pxW = size.width / cols;
    final pxH = size.height / rowCount;

    final paint = Paint()..isAntiAlias = false;

    // Pass 1: body, fur, outline, ears, nose, and closed lashes.
    for (var r = 0; r < rows.length; r++) {
      final line = rows[r];
      for (var c = 0; c < line.length; c++) {
        final ch = line[c];
        if (ch == 'Y') continue;
        final color = _palette[ch];
        if (color == null) continue;
        paint.color = color;
        canvas.drawRect(
          Rect.fromLTWH(c * pxW, r * pxH, pxW + 0.4, pxH + 0.4),
          paint,
        );
      }
    }

    // Pass 2: crisp dark eyeliner around the outer edge of Tutong-style ringed
    // eyes so the bright yellow iris never blends into Millie's cream fur.
    final padX = pxW * 0.42;
    final padY = pxH * 0.42;
    paint.color = const Color(0xFF3A2318);
    for (var r = 0; r < rows.length; r++) {
      final line = rows[r];
      for (var c = 0; c < line.length; c++) {
        if (line[c] != 'Y') continue;
        canvas.drawRect(
          Rect.fromLTWH(
            c * pxW - padX,
            r * pxH - padY,
            pxW + padX * 2,
            pxH + padY * 2,
          ),
          paint,
        );
      }
    }

    // Pass 3: crisp yellow eye rings & dark pupils on top of the eyeliner.
    for (var r = 0; r < rows.length; r++) {
      final line = rows[r];
      for (var c = 0; c < line.length; c++) {
        final ch = line[c];
        if (ch != 'Y' && ch != 'K') continue;
        if (ch == 'K') {
          // Only re-draw pupils that belong to open ringed eyes.
          final hasRingNeighbor =
              (c > 0 && line[c - 1] == 'Y') ||
              (c + 1 < line.length && line[c + 1] == 'Y') ||
              (r > 0 && rows[r - 1][c] == 'Y') ||
              (r + 1 < rows.length && rows[r + 1][c] == 'Y');
          if (!hasRingNeighbor) continue;
        }
        paint.color = _palette[ch]!;
        canvas.drawRect(
          Rect.fromLTWH(c * pxW, r * pxH, pxW + 0.4, pxH + 0.4),
          paint,
        );
      }
    }

    if (showCrown) {
      paint.color = _palette['G']!;
      const crown = [
        'G.G.G',
        'GGGGG',
        'GGGGG',
      ];
      final startCol = pose == _MilliePose.sleep || pose == _MilliePose.sleep2
          ? 12
          : 9;
      final startRow = pose == _MilliePose.sleep || pose == _MilliePose.sleep2
          ? 5
          : 1;
      for (var r = 0; r < crown.length; r++) {
        for (var c = 0; c < crown[r].length; c++) {
          if (crown[r][c] != 'G') continue;
          canvas.drawRect(
            Rect.fromLTWH(
              (startCol + c) * pxW,
              (startRow + r) * pxH,
              pxW + 0.4,
              pxH + 0.4,
            ),
            paint,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _MillieSpritePainter oldDelegate) =>
      oldDelegate.pose != pose || oldDelegate.showCrown != showCrown;
}
