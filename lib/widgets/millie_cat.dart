import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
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
  walk3,
  walk4,
  happy,
  grumpy,
  hiss,
  sleep,
  sleep2,
  carried,
  carriedAngry,
  stretch,
}

enum _MillieBehavior {
  walk,
  sit,
  sleep,
  happy,
  grumpy,
  hiss,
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
    this.floorBottom = 10,
    this.adminMode = false,
  });

  final ValueNotifier<MillieCatEvent?> eventNotifier;

  /// Extra right-side floor margin (e.g. to stay clear of the mobile FAB).
  final double avoidRightMargin;

  /// Floor resting offset from the bottom edge (lifted when cart dock is open).
  final double floorBottom;

  /// When true, Millie acts as the grumpy Boss Cat supervising Bakery Operations.
  final bool adminMode;

  @override
  State<MillieCatOverlay> createState() => _MillieCatOverlayState();
}

class _MillieCatOverlayState extends State<MillieCatOverlay>
    with SingleTickerProviderStateMixin {
  static const double _catWidth = 96;
  static const double _catHeight = 96;
  static const double _walkSpeed = 62;
  static const double _zoomieSpeed = 155;
  static const double _gravity = 1400;

  static const List<String> _petLines = [
    'Don’t touch the fluff.',
    'Excuse me. Did I say you could pet me?',
    'Buy a cookie and leave me alone.',
    'You woke me up for THIS?',
    'Ugh. You’re still clicking on me.',
    'One pet limit. You’re over quota.',
  ];

  static const List<String> _dropLines = [
    'Rude. Don’t pick me up again.',
    '*glares* Completely uncalled for.',
    'Put me down and go check out.',
  ];

  static const List<String> _hissLines = [
    '*hiss!* Hands off the fluff!',
    'Bap! Back off, human!',
    'Stop poking me or I’m knocking your cookies off the counter!',
    'Too much! Personal space!!',
  ];

  static const Map<_MilliePose, String> _idleQuips = {
    _MilliePose.blep: 'What are you staring at. Keep scrolling.',
    _MilliePose.stretch: 'Out of my way. Stretching.',
    _MilliePose.sleep: 'Do not disturb. zZz…',
  };

  static const List<String> _adminPetLines = [
    'Who’s running this kitchen? Me.',
    'Stop petting the CEO and check the ovens.',
    'Do I look like an intern to you?',
    'Hands off the crown. Back to work.',
    'You have orders to pack and you’re poking me?',
  ];

  static const List<String> _adminDropLines = [
    'That’s an HR violation.',
    '*glares* Put the head baker down immediately.',
    'Rude. You’re on dish duty.',
  ];

  static const List<String> _adminHissLines = [
    '*hiss!* You’re fired! …fine, finish the batch first.',
    'Bap! Respect the crown!',
    'Poke me again and I’m setting all cookies to ₱0!',
  ];

  static const Map<_MilliePose, String> _adminIdleQuips = {
    _MilliePose.blep: 'Watching your numbers. Don’t slack.',
    _MilliePose.stretch: 'Supervising is exhausting.',
    _MilliePose.sleep: 'Power nap. Wake me if orders spike.',
  };

  List<String> get _activePetLines =>
      widget.adminMode ? _adminPetLines : _petLines;
  List<String> get _activeDropLines =>
      widget.adminMode ? _adminDropLines : _dropLines;
  List<String> get _activeHissLines =>
      widget.adminMode ? _adminHissLines : _hissLines;
  Map<_MilliePose, String> get _activeIdleQuips =>
      widget.adminMode ? _adminIdleQuips : _idleQuips;

  final math.Random _rng = math.Random();
  late final Ticker _ticker;
  Duration? _lastTick;

  double _x = 28;
  double _yFromBottom = 10;
  final ValueNotifier<Offset> _pos = ValueNotifier<Offset>(const Offset(28, 10));
  double _vy = 0;
  int _facing = 1; // 1 = right, -1 = left
  bool _zooming = false;
  bool _dismissed = false;
  bool _hovered = false;
  bool _crownUnlocked = false;
  int _petCount = 0;
  double _annoyance = 0;
  DateTime? _lastPetAt;
  double _lastDragDx = 0;

  _MillieBehavior _behavior = _MillieBehavior.sit;
  _MilliePose _pose = _MilliePose.sit;
  double _stateTimer = 2.4;
  double _animTimer = 0;
  int _animFrame = 0;

  String? _speech;
  Timer? _speechTimer;
  bool _showHeart = false;
  Timer? _heartTimer;
  int? _carryPointer;

  double _viewportWidth = 800;
  double _viewportHeight = 800;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    widget.eventNotifier.addListener(_onWorldEvent);
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onGlobalPointerEvent);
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
    GestureBinding.instance.pointerRouter
        .removeGlobalRoute(_onGlobalPointerEvent);
    widget.eventNotifier.removeListener(_onWorldEvent);
    _speechTimer?.cancel();
    _heartTimer?.cancel();
    _pos.dispose();
    _ticker.dispose();
    super.dispose();
  }

  void _onGlobalPointerEvent(PointerEvent event) {
    if (_behavior != _MillieBehavior.carried) return;
    if (event is PointerUpEvent || event is PointerCancelEvent) {
      if (_carryPointer == null || event.pointer == _carryPointer) {
        _carryPointer = null;
        _onDragEnd(DragEndDetails());
      }
    }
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
      _behavior = event.celebrate ? _MillieBehavior.happy : _MillieBehavior.grumpy;
      _pose = event.celebrate ? _MilliePose.happy : _MilliePose.grumpy;
      _stateTimer = event.celebrate ? 2.6 : 1.8;
      if (event.celebrate) _burstHeart();
    }
    _say(event.line, durationMs: event.celebrate ? 4000 : 2800);
  }

  void _triggerHiss([String? customLine]) {
    _carryPointer = null;
    _zooming = false;
    _annoyance = 35; // cool down partially after venting
    if (_yFromBottom > widget.floorBottom + 4) {
      _behavior = _MillieBehavior.falling;
      _pose = _MilliePose.hiss;
      _vy = 0;
    } else {
      _yFromBottom = widget.floorBottom;
      _behavior = _MillieBehavior.hiss;
      _pose = _MilliePose.hiss;
      _stateTimer = 1.9;
    }
    _say(
      customLine ?? _activeHissLines[_rng.nextInt(_activeHissLines.length)],
      durationMs: 2600,
    );
    setState(() {});
  }

  void _pet() {
    _petCount++;
    final now = DateTime.now();
    final rapid = _lastPetAt != null &&
        now.difference(_lastPetAt!).inMilliseconds < 2400;
    _lastPetAt = now;
    _annoyance = (_annoyance + (rapid ? 24 : 10)).clamp(0.0, 100.0);

    if (_annoyance >= 65) {
      _triggerHiss();
      return;
    }

    if (_petCount == 5 && !_crownUnlocked) {
      _crownUnlocked = true;
      _burstHeart();
      _behavior = _MillieBehavior.happy;
      _pose = _MilliePose.happy;
      _stateTimer = 2.4;
      _say(
        'A crown. Great. Now leave me to nap.',
        durationMs: 4000,
      );
    } else if (_petCount > 5 && _annoyance < 22 && _rng.nextDouble() < 0.35) {
      _burstHeart();
      _behavior = _MillieBehavior.happy;
      _pose = _MilliePose.happy;
      _stateTimer = 2.0;
      _say(
        '…okay fine. That spot behind the ear isn’t terrible.',
        durationMs: 3000,
      );
    } else {
      _behavior = _MillieBehavior.grumpy;
      _pose = _MilliePose.grumpy;
      _stateTimer = 2.0;
      _say(_activePetLines[(_petCount - 1) % _activePetLines.length]);
    }
    setState(() {});
  }

  void _onDragStart(DragStartDetails details) {
    _behavior = _MillieBehavior.carried;
    _zooming = false;
    _vy = 0;
    _lastDragDx = 0;
    _annoyance = (_annoyance + 16).clamp(0.0, 100.0);
    _pose = _annoyance >= 38 ? _MilliePose.carriedAngry : _MilliePose.carried;
    _say(
      _annoyance >= 38
          ? '*hiss!* Put me down RIGHT NOW!!'
          : 'Hey. Put me down. Right now.',
      durationMs: 2600,
    );
    setState(() {});
  }

  void _onDragUpdate(DragUpdateDetails details) {
    if (_behavior != _MillieBehavior.carried) return;
    final dx = details.delta.dx;
    // Detect vigorous side-to-side shaking (like Tutong & Shadow)
    if (dx.abs() > 4.5 && _lastDragDx != 0 && dx.sign != _lastDragDx.sign) {
      _annoyance = (_annoyance + 26).clamp(0.0, 100.0);
      if (_annoyance >= 75) {
        _triggerHiss('Stop shaking me!! *hiss!*');
        return;
      }
      if (_annoyance >= 38 && _pose != _MilliePose.carriedAngry) {
        _pose = _MilliePose.carriedAngry;
        _say('Quit shaking me!!', durationMs: 2200);
      }
    }
    if (dx.abs() > 2.5) _lastDragDx = dx;

    _x = (_x + dx).clamp(8, _viewportWidth - _catWidth - 8);
    _yFromBottom = (_yFromBottom - details.delta.dy)
        .clamp(10, _viewportHeight - _catHeight - 80);
    _pos.value = Offset(_x, _yFromBottom);
    if (dx.abs() > 1.5) {
      final nextFacing = dx > 0 ? 1 : -1;
      if (nextFacing != _facing) {
        setState(() => _facing = nextFacing);
      }
    }
  }

  void _onDragEnd(DragEndDetails details) {
    _carryPointer = null;
    if (_behavior != _MillieBehavior.carried) return;
    if (_yFromBottom <= widget.floorBottom + 4) {
      _yFromBottom = widget.floorBottom;
      _behavior = _MillieBehavior.sit;
      _pose = _MilliePose.sit;
      _stateTimer = 2.0;
    } else {
      _behavior = _MillieBehavior.falling;
      _vy = 0;
    }
    _say(_activeDropLines[_rng.nextInt(_activeDropLines.length)], durationMs: 2600);
    setState(() {});
  }

  void _onTick(Duration elapsed) {
    final dt = _lastTick == null
        ? 0.016
        : ((elapsed - _lastTick!).inMicroseconds / 1e6).clamp(0.0, 0.05);
    _lastTick = elapsed;

    if (_dismissed) return;

    if (_behavior == _MillieBehavior.carried) {
      _annoyance = (_annoyance + 16 * dt).clamp(0.0, 100.0);
      if (_annoyance >= 80) {
        _triggerHiss('Put me down!! Too long!');
      } else if (_annoyance >= 38 && _pose != _MilliePose.carriedAngry) {
        setState(() => _pose = _MilliePose.carriedAngry);
      }
      return;
    }

    if (_annoyance > 0) {
      _annoyance = (_annoyance - 15 * dt).clamp(0.0, 100.0);
    }

    var stateDirty = false;
    var posDirty = false;

    // Keep within current responsive floor bounds.
    if (_x > _maxX) {
      _x = _maxX;
      if (_facing != -1) {
        _facing = -1;
        stateDirty = true;
      }
      posDirty = true;
    }

    if (_behavior == _MillieBehavior.falling ||
        _yFromBottom > widget.floorBottom) {
      _vy += _gravity * dt;
      _yFromBottom -= _vy * dt;
      posDirty = true;
      if (_yFromBottom <= widget.floorBottom) {
        _yFromBottom = widget.floorBottom;
        _vy = 0;
        if (_behavior == _MillieBehavior.falling) {
          _behavior = _MillieBehavior.sit;
          _pose = _MilliePose.sit;
          _stateTimer = 1.8;
          stateDirty = true;
        }
      }
      if (posDirty) _pos.value = Offset(_x, _yFromBottom);
      if (stateDirty && mounted) setState(() {});
      if (_behavior == _MillieBehavior.falling) return;
    } else if (_yFromBottom < widget.floorBottom) {
      _yFromBottom = (_yFromBottom + 240 * dt).clamp(0, widget.floorBottom);
      posDirty = true;
    }

    _stateTimer -= dt;
    _animTimer += dt;

    if (_behavior == _MillieBehavior.walk) {
      final speed = _zooming ? _zoomieSpeed : _walkSpeed;
      _x += _facing * speed * dt;
      posDirty = true;
      if (_x <= 16) {
        _x = 16;
        if (_facing != 1) {
          _facing = 1;
          stateDirty = true;
        }
      } else if (_x >= _maxX) {
        _x = _maxX;
        if (_facing != -1) {
          _facing = -1;
          stateDirty = true;
        }
      }
      final stepInterval = _zooming ? 0.09 : 0.16;
      if (_animTimer >= stepInterval) {
        _animTimer = 0;
        _animFrame = (_animFrame + 1) % 4;
        _pose = switch (_animFrame) {
          0 => _MilliePose.walk1,
          1 => _MilliePose.walk2,
          2 => _MilliePose.walk3,
          _ => _MilliePose.walk4,
        };
        stateDirty = true;
      }
    } else if (_behavior == _MillieBehavior.sit) {
      if (_animTimer >= 0.95) {
        _animTimer = 0;
        _animFrame = (_animFrame + 1) % 4;
        _pose = switch (_animFrame) {
          0 => _MilliePose.sit,
          1 => _MilliePose.sit2,
          2 => _MilliePose.sit,
          _ => _MilliePose.blink,
        };
        stateDirty = true;
      }
    } else if (_behavior == _MillieBehavior.sleep) {
      if (_animTimer >= 1.6) {
        _animTimer = 0;
        _animFrame = 1 - _animFrame;
        stateDirty = true;
      }
    }

    if (_stateTimer <= 0) {
      _pickNextBehavior();
      stateDirty = true;
    }

    if (posDirty) {
      _pos.value = Offset(_x, _yFromBottom);
    }
    if (stateDirty && mounted) {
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
      _stateTimer = 2.8 + _rng.nextDouble() * 3.0;
    } else if (roll < 0.80) {
      _behavior = _MillieBehavior.sleep;
      _pose = _MilliePose.sleep;
      _stateTimer = 4.0 + _rng.nextDouble() * 3.0;
    } else if (roll < 0.90) {
      _behavior = _MillieBehavior.blep;
      _pose = _MilliePose.blep;
      _stateTimer = 2.4;
      if (_speech == null && _rng.nextDouble() < 0.35) {
        _say(_activeIdleQuips[_MilliePose.blep]!);
      }
    } else {
      _behavior = _MillieBehavior.stretch;
      _pose = _MilliePose.stretch;
      _stateTimer = 2.0;
      if (_speech == null && _rng.nextDouble() < 0.35) {
        _say(_activeIdleQuips[_MilliePose.stretch]!);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_dismissed) return const SizedBox.shrink();

    final speechBubble = _speech == null
        ? null
        : IgnorePointer(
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
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'MILLIE',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: AppColors.muted,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.1,
                          ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _speech!,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: AppColors.text,
                            fontSize: 11.5,
                            height: 1.3,
                          ),
                    ),
                  ],
                ),
              ),
            ),
          );

    final catWidget = RepaintBoundary(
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
              child: Listener(
                onPointerDown: (e) => _carryPointer = e.pointer,
                onPointerUp: (_) {
                  if (_behavior == _MillieBehavior.carried) {
                    _onDragEnd(DragEndDetails());
                  }
                  _carryPointer = null;
                },
                onPointerCancel: (_) {
                  if (_behavior == _MillieBehavior.carried) {
                    _onDragEnd(DragEndDetails());
                  }
                  _carryPointer = null;
                },
                child: GestureDetector(
                  onTap: _pet,
                  onPanStart: _onDragStart,
                  onPanUpdate: _onDragUpdate,
                  onPanEnd: _onDragEnd,
                  onPanCancel: () => _onDragEnd(DragEndDetails()),
                  child: SizedBox(
                    width: _catWidth,
                    height: _catHeight,
                    child: Transform(
                      alignment: Alignment.center,
                      transform: Matrix4.diagonal3Values(
                        (-_facing).toDouble(),
                        1.0,
                        1.0,
                      ),
                      child: _MillieSheetSprite(
                        pose: _pose,
                        zooming: _zooming,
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
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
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
    );

    return ValueListenableBuilder<Offset>(
      valueListenable: _pos,
      child: catWidget,
      builder: (context, pos, child) {
        final speechLeft = (pos.dx - 44)
            .clamp(12.0, math.max(12.0, _viewportWidth - 224))
            .toDouble();
        return Stack(
          clipBehavior: Clip.none,
          children: [
            if (speechBubble != null)
              Positioned(
                left: speechLeft,
                bottom: pos.dy + _catHeight + 6,
                child: speechBubble,
              ),
            Positioned(
              left: pos.dx,
              bottom: pos.dy,
              child: child!,
            ),
          ],
        );
      },
    );
  }
}

/// Renders a single 192x192 cell from the 4x3 bespoke transparent cream Persian
/// Millie sprite sheet (`assets/images/millie_sprites.png`) with crisp scaling
/// and an optional unlockable golden crown.
class _MillieSheetSprite extends StatelessWidget {
  const _MillieSheetSprite({
    required this.pose,
    required this.zooming,
    required this.showCrown,
  });

  final _MilliePose pose;
  final bool zooming;
  final bool showCrown;

  static const int _cols = 4;
  static const int _rows = 4;

  // (col, row) inside the 4x4 32x32 modular assets/images/millie_sprites_v3.png sheet.
  // All sprites naturally face LEFT; parent Transform mirrors them when right.
  static const Map<_MilliePose, (int, int)> _cells = {
    _MilliePose.sit: (0, 0),
    _MilliePose.sit2: (1, 0),
    _MilliePose.blink: (2, 0),
    _MilliePose.blep: (3, 0),
    _MilliePose.walk1: (0, 1),
    _MilliePose.walk2: (1, 1),
    _MilliePose.walk3: (2, 1),
    _MilliePose.walk4: (3, 1),
    _MilliePose.happy: (0, 2),
    _MilliePose.stretch: (1, 2),
    _MilliePose.carried: (2, 2),
    _MilliePose.sleep: (3, 2),
    _MilliePose.sleep2: (3, 2),
    _MilliePose.grumpy: (0, 3),
    _MilliePose.hiss: (1, 3),
    _MilliePose.carriedAngry: (2, 3),
  };

  @override
  Widget build(BuildContext context) {
    final (col, row) = _cells[pose] ?? (0, 0);

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;
        final (crownLeft, crownTop) = switch (pose) {
          _MilliePose.walk1 || _MilliePose.walk3 => (w * 0.22, h * 0.05),
          _MilliePose.walk2 || _MilliePose.walk4 => (w * 0.22, h * 0.02),
          _MilliePose.carried || _MilliePose.carriedAngry => (w * 0.25, h * 0.02),
          _MilliePose.hiss => (w * 0.28, h * 0.02),
          _MilliePose.stretch => (w * 0.21, h * 0.34),
          _MilliePose.sleep || _MilliePose.sleep2 => (w * 0.21, h * 0.34),
          _ => (w * 0.25, h * 0.05),
        };

        return Stack(
          clipBehavior: Clip.none,
          children: [
            ClipRect(
              child: SizedBox(
                width: w,
                height: h,
                child: Stack(
                  children: [
                    Positioned(
                      left: -col * w,
                      top: -row * h,
                      width: w * _cols,
                      height: h * _rows,
                      child: Image.asset(
                        'assets/images/millie_sprites_v6.png',
                        fit: BoxFit.fill,
                        filterQuality: FilterQuality.none,
                        gaplessPlayback: true,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (showCrown)
              Positioned(
                left: crownLeft,
                top: crownTop,
                width: 20,
                height: 12,
                child: const CustomPaint(painter: _PixelCrownPainter()),
              ),
          ],
        );
      },
    );
  }
}

class _PixelCrownPainter extends CustomPainter {
  const _PixelCrownPainter();

  @override
  void paint(Canvas canvas, Size size) {
    const crown = [
      'G.G.G',
      'GGGGG',
      'GGGGG',
    ];
    final pxW = size.width / 5;
    final pxH = size.height / 3;
    final outline = Paint()
      ..color = const Color(0xFF362219)
      ..isAntiAlias = false;
    final gold = Paint()
      ..color = const Color(0xFFF5A623)
      ..isAntiAlias = false;

    for (var r = 0; r < crown.length; r++) {
      for (var c = 0; c < crown[r].length; c++) {
        if (crown[r][c] != 'G') continue;
        canvas.drawRect(
          Rect.fromLTWH(c * pxW - 1, r * pxH - 1, pxW + 2, pxH + 2),
          outline,
        );
      }
    }
    for (var r = 0; r < crown.length; r++) {
      for (var c = 0; c < crown[r].length; c++) {
        if (crown[r][c] != 'G') continue;
        canvas.drawRect(
          Rect.fromLTWH(c * pxW, r * pxH, pxW + 0.4, pxH + 0.4),
          gold,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _PixelCrownPainter oldDelegate) => false;
}
