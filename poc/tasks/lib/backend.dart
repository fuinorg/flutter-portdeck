import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

typedef _Post = NativeFunction<Int8 Function(Int64, Pointer<Dart_CObject>)>;

/// The module's backend, a library written in Rust that runs in this process. No call waits for it.
class Backend implements Finalizable {
  Backend(String directory, void Function(Map<String, dynamic>) heard) {
    final name = Platform.isWindows ? 'tasks_backend.dll' : 'libtasks_backend.${Platform.isMacOS ? 'dylib' : 'so'}';
    final library = DynamicLibrary.open('$directory${Platform.pathSeparator}$name');
    final start = library
        .lookupFunction<Pointer<Void> Function(Pointer<_Post>, Int64), Pointer<Void> Function(Pointer<_Post>, int)>(
          'backend_start',
        );
    _command = library.lookupFunction<Void Function(Pointer<Void>, Int32), void Function(Pointer<Void>, int)>(
      'backend_command',
    );
    _messages.listen((text) => heard(jsonDecode(text as String) as Map<String, dynamic>));
    _backend = start(NativeApi.postCObject, _messages.sendPort.nativePort);
    if (_backend == nullptr) throw StateError('the backend did not start');
    _stop = NativeFinalizer(library.lookup('backend_stop'))..attach(this, _backend);
  }
  /// Runs also when the module is closed and its engine ends, but only while something still holds the finalizer.
  static late final NativeFinalizer _stop;
  final _messages = ReceivePort();
  late final Pointer<Void> _backend;
  late final void Function(Pointer<Void>, int) _command;

  void add() => _command(_backend, 0);
  void work() => _command(_backend, 1);
  void panic() => _command(_backend, 2);
}
