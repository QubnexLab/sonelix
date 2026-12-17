import 'dart:async';
import 'dart:convert';
import 'dart:isolate';

import 'package:flutter/foundation.dart';

import '../native/native_bindings.dart';

/// The ytm-rs engine behind the Flutter client, reached through the Rust cdylib.
///
/// Rust answers on a single long-lived worker isolate so a slow YouTube Music
/// request never blocks the UI thread. Exactly one worker exists per app process;
/// if it dies, pending calls fail loudly instead of leaking completers.
class EngineClient {
  /// Singleton instance — there must be exactly one worker isolate.
  static EngineClient? _singleton;

  EngineClient._(this._receivePort)
      : _readyCompleter = Completer<void>(),
        _exitPort = ReceivePort(),
        _errorPort = ReceivePort();

  SendPort? _sendPort;
  Isolate? _worker;
  final ReceivePort _receivePort;
  final ReceivePort _exitPort;
  final ReceivePort _errorPort;
  final Completer<void> _readyCompleter;
  final Map<int, Completer<Map<String, dynamic>>> _pending = {};
  int _nextId = 0;
  StreamSubscription? _subscription;
  StreamSubscription? _exitSubscription;
  StreamSubscription? _errorSubscription;
  bool _dead = false;

  factory EngineClient.start() {
    final existing = _singleton;
    if (existing != null && !existing._dead) {
      return existing;
    }

    final inbox = ReceivePort();
    final client = EngineClient._(inbox);
    _singleton = client; // Set before async work so re-entrant callers share it.

    client._subscription = inbox.listen(client._handleMessage);
    client._exitSubscription = client._exitPort.listen(client._onWorkerExit);
    client._errorSubscription = client._errorPort.listen(client._onWorkerError);
    client._spawnWorker(inbox.sendPort);
    return client;
  }

  void _spawnWorker(SendPort parent) {
    unawaited(
      Isolate.spawn(
        _engineWorkerEntry,
        parent,
        onExit: _exitPort.sendPort,
        onError: _errorPort.sendPort,
        errorsAreFatal: true,
        debugName: 'ytm-engine-worker',
      ).then<void>(
        (worker) {
          if (_dead) {
            worker.kill(priority: Isolate.immediate);
            return;
          }
          _worker = worker;
          debugPrint('ytm_engine ${DateTime.now().toUtc().toIso8601String()} '
              'worker_started client=${identityHashCode(this)}');
        },
        onError: (Object error, StackTrace _) {
          _terminate(EngineException('failed to start engine worker: $error'));
        },
      ),
    );
  }

  Future<void> get ready => _readyCompleter.future;

  Future<Map<String, dynamic>> invoke(
    String method,
    Map<String, dynamic> params,
  ) async {
    if (_dead) {
      throw const EngineException('engine worker is not running');
    }
    await ready;
    if (_dead) {
      throw const EngineException('engine worker is not running');
    }

    final id = _nextId;
    _nextId += 1;
    final completer = Completer<Map<String, dynamic>>();
    _pending[id] = completer;
    if (kDebugMode) debugPrint('EngineClient: request $method (id=$id)');

    try {
      _sendPort!.send(<String, dynamic>{
        'id': id,
        'method': method,
        'params': params,
      });
    } catch (error) {
      _pending.remove(id);
      throw EngineException('failed to send request $method: $error');
    }
    return completer.future;
  }

  void _handleMessage(dynamic message) {
    if (message is SendPort) {
      // First message from the worker: its reply port.
      _sendPort = message;
      if (!_readyCompleter.isCompleted) {
        _readyCompleter.complete();
      }
      debugPrint('ytm_engine ${DateTime.now().toUtc().toIso8601String()} '
          'worker_ready client=${identityHashCode(this)}');
      return;
    }
    if (message is! Map) {
      return;
    }
    final id = message['id'];
    if (id is! int) {
      return;
    }
    final completer = _pending.remove(id);
    if (completer == null || completer.isCompleted) {
      return; // Late response for a call whose completer is gone.
    }

    if (message['ok'] == true) {
      final data = message['data'];
      if (data is Map) {
        completer.complete(data.cast<String, dynamic>());
      } else {
        completer.complete(<String, dynamic>{'value': data});
      }
    } else {
      final error = message['error'];
      final text = error is String && error.isNotEmpty
          ? error
          : 'the engine returned an error';
      completer.completeError(EngineException(text));
    }
  }

  void _onWorkerError(dynamic message) {
    _terminate(const EngineException('engine worker crashed'));
  }

  void _onWorkerExit(dynamic message) {
    if (_dead) return;
    _terminate(EngineException('engine worker exited: ${message ?? 'unknown'}'));
  }

  /// Mark the client unusable and fail every in-flight request.
  void _terminate(EngineException error) {
    if (_dead) return;
    debugPrint('ytm_engine ${DateTime.now().toUtc().toIso8601String()} '
        'worker_terminated client=${identityHashCode(this)}');
    _dead = true;
    _worker?.kill(priority: Isolate.immediate);
    _worker = null;
    _receivePort.close();
    _exitPort.close();
    _errorPort.close();
    if (identical(_singleton, this)) _singleton = null;
    if (!_readyCompleter.isCompleted) {
      _readyCompleter.completeError(error);
    }
    final pending = Map<int, Completer<Map<String, dynamic>>>.of(_pending);
    _pending.clear();
    for (final completer in pending.values) {
      if (!completer.isCompleted) {
        completer.completeError(error);
      }
    }
    if (kDebugMode) debugPrint('EngineClient: ${error.runtimeType}');
  }

  void dispose() {
    _exitSubscription?.cancel();
    _errorSubscription?.cancel();
    _subscription?.cancel();
    _terminate(const EngineException('engine client disposed'));
  }
}

Future<void> _engineWorkerEntry(SendPort parent) async {
  final reply = ReceivePort();
  parent.send(reply.sendPort);

  reply.listen((message) {
    if (message is! Map) {
      return;
    }
    final id = message['id'] as int?;
    final method = message['method'] as String?;
    if (id == null || method == null) {
      return;
    }
    final params =
        (message['params'] as Map?)?.cast<String, dynamic>() ??
            const <String, dynamic>{};
    try {
      final response = invokeEngine(method, params);
      final decoded = jsonDecode(response) as Map<String, dynamic>;
      parent.send(<String, dynamic>{
        'id': id,
        'ok': decoded['ok'] == true,
        'data': decoded['data'],
        if (decoded['ok'] != true) 'error': 'Engine request failed: $method',
      });
    } catch (_) {
      parent.send(<String, dynamic>{
        'id': id,
        'ok': false,
        'data': null,
        'error': 'Could not process engine response: $method',
      });
    }
  });
}

class EngineException implements Exception {
  final String message;
  const EngineException(this.message);

  @override
  String toString() => 'EngineException: $message';
}
