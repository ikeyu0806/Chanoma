import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

enum TestRunStatus { idle, running, passed, failed, stopped }

final RegExp _ansi = RegExp(r'\x1B\[[0-9;?]*[ -/]*[@-~]');
const int _maxOutput = 200000;

class TestRunner extends ChangeNotifier {
  TestRunStatus status = TestRunStatus.idle;
  String? command;
  String output = '';
  int? exitCode;
  Duration? elapsed;
  DateTime? startedAt;

  Process? _process;
  int _gen = 0;
  Timer? _notifyTimer;
  bool _notifyPending = false;
  Timer? _killTimer;
  bool _disposed = false;

  Future<void> run(String root, String command) async {
    if (status == TestRunStatus.running) stop();
    final gen = ++_gen;
    this.command = command;
    output = '';
    exitCode = null;
    elapsed = null;
    startedAt = DateTime.now();
    status = TestRunStatus.running;
    notifyListeners();

    final Process process;
    try {
      process = await Process.start(
        '/bin/zsh',
        ['-lc', command],
        workingDirectory: root,
        environment: {'CI': '1', 'NO_COLOR': '1', 'TERM': 'dumb'},
      );
    } catch (e) {
      if (gen != _gen) return;
      output = 'Couldn\'t run: $e';
      status = TestRunStatus.failed;
      elapsed = DateTime.now().difference(startedAt!);
      notifyListeners();
      return;
    }
    if (gen != _gen) {
      process.kill();
      return;
    }
    _process = process;
    void append(String chunk) {
      if (gen != _gen) return;
      output += chunk.replaceAll(_ansi, '');
      if (output.length > _maxOutput) {
        output = output.substring(output.length - _maxOutput);
      }
      _scheduleNotify();
    }

    final out = process.stdout
        .transform(const Utf8Decoder(allowMalformed: true))
        .listen(append);
    final err = process.stderr
        .transform(const Utf8Decoder(allowMalformed: true))
        .listen(append);
    final drained = Future.wait([out.asFuture<void>(), err.asFuture<void>()])
        .then((_) {}, onError: (_) {});
    final code = await process.exitCode;
    await drained;
    if (gen != _gen) return;
    _process = null;
    _killTimer?.cancel();
    _notifyTimer?.cancel();
    _notifyTimer = null;
    exitCode = code;
    elapsed = DateTime.now().difference(startedAt!);
    status = code == 0 ? TestRunStatus.passed : TestRunStatus.failed;
    if (!_disposed) notifyListeners();
  }

  void _scheduleNotify() {
    if (_disposed) return;
    if (_notifyTimer != null) {
      _notifyPending = true;
      return;
    }
    notifyListeners();
    _notifyTimer = Timer(const Duration(milliseconds: 100), () {
      _notifyTimer = null;
      if (_notifyPending) {
        _notifyPending = false;
        _scheduleNotify();
      }
    });
  }

  void stop() {
    if (status != TestRunStatus.running) return;
    _gen++;
    final process = _process;
    _process = null;
    _notifyTimer?.cancel();
    _notifyTimer = null;
    if (process != null) {
      process.kill(ProcessSignal.sigterm);
      _killTimer?.cancel();
      _killTimer = Timer(const Duration(seconds: 2), () {
        process.kill(ProcessSignal.sigkill);
      });
      unawaited(process.exitCode.then((_) => _killTimer?.cancel()));
    }
    elapsed = DateTime.now().difference(startedAt!);
    status = TestRunStatus.stopped;
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    stop();
    _notifyTimer?.cancel();
    super.dispose();
  }
}
