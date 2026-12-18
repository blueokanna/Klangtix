import 'dart:async';

import 'package:flutter/foundation.dart';

import 'network/engine.dart';
import 'network/model.dart';

typedef RecordEntry = ({DateTime at, Reading result, RunOptions options});

class Dashboard extends ChangeNotifier {
  Dashboard({SpeedSession? session}) : _session = session ?? SpeedSession();
  final SpeedSession _session;
  StreamSubscription<Reading>? _subscription;
  Reading current = const Reading(Phase.idle);
  RunOptions options = const RunOptions();
  final List<RecordEntry> _history = [];
  List<RecordEntry> get history => List.unmodifiable(_history);
  final List<double> _down = [];
  final List<double> _up = [];
  List<double> get down => List.unmodifiable(_down);
  List<double> get up => List.unmodifiable(_up);
  
  void configure(RunOptions next) {
    if (current.running) return;
    options = next;
    _reset();
    notifyListeners();
  }

  void _reset() {
    _down.clear();
    _up.clear();
    current = const Reading(Phase.idle);
  }

  void start() {
    if (current.running) return;
    _reset();
    current = Reading(Phase.selecting, node: options.node);
    var run = options;
    if (options.node == null && options.automaticSource == Source.mainland) {
      final previous = _history
          .where((entry) => entry.result.node?.mainlandAutoEligible ?? false)
          .firstOrNull;
      run = RunOptions(
        profile: options.profile,
        parallel: options.parallel,
        automaticSource: Source.mainland,
        preferredNode: options.preferredNode ?? previous?.result.node,
      );
    }
    _subscription = _session.start(run).listen((reading) {
      if (reading.phase == Phase.selecting) {
        _down.clear();
        _up.clear();
      }
      current = reading;
      if (!reading.running && reading.download == null) _down.clear();
      if (!reading.running && reading.upload == null) _up.clear();
      if (reading.phase == Phase.download) _down.add(reading.download!.instant);
      if (reading.phase == Phase.upload) _up.add(reading.upload!.instant);
      if (reading.phase == Phase.done) {
        _history.insert(0, (
          at: DateTime.now(),
          result: reading,
          options: options,
        ));
        if (_history.length > 25) _history.removeLast();
      }
      if (!reading.running) _subscription = null;
      notifyListeners();
    });
    notifyListeners();
  }

  void stop() {
    if (!current.running) return;
    unawaited(_subscription?.cancel());
    _subscription = null;
    current = current.end(Phase.stopped);
    if (current.download == null) _down.clear();
    _up.clear();
    notifyListeners();
  }

  void clearHistory() {
    _history.clear();
    notifyListeners();
  }

  @override
  void dispose() {
    unawaited(_subscription?.cancel());
    super.dispose();
  }
}
