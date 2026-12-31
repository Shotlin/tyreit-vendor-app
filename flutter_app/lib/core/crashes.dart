import 'package:flutter/foundation.dart';
import 'phone.dart';

/// Sends what went wrong to the phone's crash reporter: the error and where in
/// the code, never what was on the screen.
void reportCrashes() {
  final show = FlutterError.onError;
  FlutterError.onError = (details) {
    show?.call(details);
    crash(details.exception, details.stack);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    crash(error, stack);
    return false;
  };
}

/// Only the kind of error and the first line of it, so no customer detail is carried along.
void crash(Object error, StackTrace? stack) {
  final first = '$error'.split('\n').first;
  phone.call('crash', {'error': first.length > 200 ? first.substring(0, 200) : first, 'stack': '${stack ?? ''}'});
}
