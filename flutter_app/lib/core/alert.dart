import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'phone.dart';

/// The loud ring for a new order. It repeats until someone answers or silences it.
class Alarm {
  static bool mute = false;

  /// True when a browser refused to play before the first touch.
  static final blocked = ValueNotifier(false);
  static AudioPlayer? _player;
  static Timer? _buzz;
  static bool get ringing => _buzz != null;

  static Future<void> start() async {
    if (_buzz != null) return;
    _vibrate();
    _buzz = Timer.periodic(const Duration(milliseconds: 1600), (_) => _vibrate());
    await _play(loop: true);
  }

  static Future<void> stop() async {
    _buzz?.cancel();
    _buzz = null;
    try {
      await _player?.stop();
    } catch (_) {/* nothing was playing */}
  }

  static Future<void> test() => _play(loop: false);

  static void _vibrate() {
    HapticFeedback.vibrate();
    Timer(const Duration(milliseconds: 250), HapticFeedback.vibrate);
  }

  static Future<void> _play({required bool loop}) async {
    if (mute) return;
    // The phone's own notification is already sounding this order.
    if (loop && (await phone.call<bool>('ringing') == true || !ringing)) return;
    try {
      final p = _player ??= AudioPlayer(playerId: 'order');
      await p.stop();
      await p.setReleaseMode(loop ? ReleaseMode.loop : ReleaseMode.stop);
      // The alarm stream is heard even when media volume is low.
      if (!kIsWeb) await p.setAudioContext(AudioContext(android: const AudioContextAndroid(usageType: AndroidUsageType.alarm, contentType: AndroidContentType.sonification, audioFocus: AndroidAudioFocus.gainTransient)));
      await p.play(AssetSource('sfx/order.wav'), volume: 1);
      blocked.value = false;
    } catch (_) {
      blocked.value = true;
    }
  }
}
