import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// What this phone allows, for the ring when the app is closed.
class PhoneStatus {
  final bool notifications, fullScreen, battery, volume, push;
  final String brand, model;
  const PhoneStatus({this.notifications = true, this.fullScreen = true, this.battery = true, this.volume = true, this.push = false, this.brand = '', this.model = ''});

  /// Nothing the dealer still has to switch on.
  bool get ready => notifications && fullScreen && battery && volume;

  static PhoneStatus from(Map<Object?, Object?> j) => PhoneStatus(
      notifications: j['notifications'] == true,
      fullScreen: j['fullScreen'] == true,
      battery: j['battery'] == true,
      volume: j['volume'] == true,
      push: j['push'] == true,
      brand: '${j['brand'] ?? ''}',
      model: '${j['model'] ?? ''}');
}

/// The Android side (MainActivity.kt). Does nothing anywhere else.
class Phone {
  static const channel = MethodChannel('tyreit/phone');
  bool get android => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Null until the phone has said, and always off Android.
  final status = ValueNotifier<PhoneStatus?>(null);

  /// The server's word on whether it can reach this phone: live, simulated or off.
  final delivery = ValueNotifier<String?>(null);

  Future<T?> call<T>(String method, [Object? args]) async {
    if (!android) return null;
    try {
      return await channel.invokeMethod<T>(method, args);
    } catch (_) {
      // Ringing is extra: whatever Android says, the app carries on.
      return null;
    }
  }

  Future<void> check() async {
    final said = await call<Map<Object?, Object?>>('status');
    if (said != null) status.value = PhoneStatus.from(said);
  }

  /// [news] runs when a message arrived or an alert was tapped.
  void listen(Future<void> Function() news) {
    if (android) {
      channel.setMethodCallHandler((c) async {
        if (c.method == 'news') await news();
      });
    }
  }
}

final phone = Phone();
