import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'package:ffi/ffi.dart';

/// The shared ytm-rs engine, loaded from the Rust cdylib. One JSON request goes in
/// (`ytm_invoke`), one JSON response comes back (`ytm_free_string` releases it).

final DynamicLibrary _dylib = Platform.isAndroid
    ? DynamicLibrary.open('libytm_mobile_ffi.so')
    : DynamicLibrary.executable();

// ytm_invoke: Pointer<Utf8> Function(Pointer<Utf8>)
final ytmInvoke = _dylib
    .lookup<NativeFunction<Pointer<Utf8> Function(Pointer<Utf8>)>>('ytm_invoke')
    .asFunction<Pointer<Utf8> Function(Pointer<Utf8>)>();

// ytm_free_string: void Function(Pointer<Utf8>)
// Use NativeFunctionPointer and Function.fromPointer for void return types
final _ytmFreePtr = _dylib.lookup<NativeFunction<Void Function(Pointer<Utf8>)>>('ytm_free_string');

/// A typedef for the void function signature
typedef YtmFreeNativeFunc = Void Function(Pointer<Utf8>);

/// A typedef for the Dart function signature
typedef YtmFreeDartFunc = void Function(Pointer<Utf8>);

/// Free a string returned by [ytmInvoke].
void ytmFree(Pointer<Utf8> ptr) {
  if (ptr != nullptr) {
    // Convert the native function pointer to a Dart function and call it
    final dartFunc = _ytmFreePtr.asFunction<YtmFreeDartFunc>();
    dartFunc(ptr);
  }
}

/// Invoke one engine method and hand back its response: `{"ok":true,"data":...}` or
/// `{"ok":false,"error":"..."}`.
String invokeEngine(String method, Map<String, dynamic> params) {
  final request = jsonEncode(<String, dynamic>{'method': method, 'params': params})
      .toNativeUtf8();
  try {
    final response = ytmInvoke(request);
    try {
      return response == nullptr ? '' : response.toDartString();
    } finally {
      ytmFree(response);
    }
  } finally {
    malloc.free(request);
  }
}

Map<String, dynamic> decodeEngineResponse(String response) {
  final decoded = jsonDecode(response) as Map<String, dynamic>;
  return decoded;
}

class EngineException implements Exception {
  final String message;
  const EngineException(this.message);

  @override
  String toString() => 'EngineException: $message';
}
