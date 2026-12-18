import 'dart:math' as math;

import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';

import '../network/model.dart';
import 'design.dart';

class _Track {
  _Track(this.value);
  double value;
  double velocity = 0;
  double? _goal;
  SpringSimulation? _flight;
  Duration _start = Duration.zero;

  void aim(double target, Duration now, {required bool snap}) {
    if (snap) {
      _flight = null;
      _goal = value = target;
      velocity = 0;
    } else if (_goal != target) {
      _goal = target;
      _start = now;
      _flight = SpringSimulation(gaugeSpring, value, target, velocity);
    }
  }

  bool advance(Duration now) {
    final simulation = _flight;
    if (simulation == null) return false;
    final seconds =
        (now - _start).inMicroseconds / Duration.microsecondsPerSecond;
    if (simulation.isDone(seconds)) {
      aim(_goal!, now, snap: true);
      return false;
    }
    value = simulation.x(seconds);
    velocity = simulation.dx(seconds);
    return true;
  }
}

/// Shares one vsync clock across the dial, progress arc and phase colour.
class AuroraMotion extends ChangeNotifier {
  AuroraMotion(TickerProvider provider) {
    _ticker = provider.createTicker(_frame);
  }
  late final Ticker _ticker;
  Duration _now = Duration.zero;
  final _needle = _Track(0);
  final _progress = _Track(0);
  final _mix = _Track(0);
  double get needle => _needle.value.clamp(0, 1);
  double get progress => _progress.value.clamp(0, 1);
  double get mix => _mix.value.clamp(0, 1);

  void update(Reading value, {required bool reduce}) {
    final speed = value.speed ?? 0;
    _needle.aim(
      (math.log(1 + speed) / math.log(10001)).clamp(0, 1),
      _now,
      snap: reduce,
    );
    _progress.aim(value.progress, _now, snap: reduce);
    _mix.aim(value.phase == Phase.upload ? 1 : 0, _now, snap: reduce);
    if (reduce) {
      _ticker.stop();
      _now = Duration.zero;
      notifyListeners();
    } else if (!_ticker.isActive) {
      _ticker.start();
    }
  }

  void _frame(Duration elapsed) {
    _now = elapsed;
    final moving =
        _needle.advance(elapsed) |
        _progress.advance(elapsed) |
        _mix.advance(elapsed);
    if (!moving) {
      _ticker.stop();
      _now = Duration.zero;
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }
}
