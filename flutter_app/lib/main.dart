import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'app.dart';
import 'core/crashes.dart';
import 'core/store.dart';
import 'data/api.dart';
import 'data/http_api.dart';
import 'data/mock_api.dart';

bool safeServer(String url) {
  final u = Uri.tryParse(url);
  return u != null && (u.scheme == 'https' || const ['localhost', '127.0.0.1'].contains(u.host));
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Faults go to Crashlytics when the build carries the owner's Firebase file.
  if (kReleaseMode) reportCrashes();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(statusBarColor: Colors.transparent, statusBarIconBrightness: Brightness.dark, systemNavigationBarColor: Colors.white, systemNavigationBarIconBrightness: Brightness.dark));
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  GoRouter.optionURLReflectsImperativeAPIs = true;
  // Sample mode unless the app is built with the backend's address:
  // --dart-define=API_URL=http://localhost:4400
  const url = String.fromEnvironment('API_URL');
  // A released app talks to its server only over an encrypted connection.
  if (kReleaseMode && url.isNotEmpty && !safeServer(url)) throw StateError('API_URL must start with https://');
  final PartnerApi api;
  if (url.isEmpty) {
    final mock = MockApi();
    await mock.load();
    api = mock;
  } else {
    final http = HttpApi(url);
    await http.load();
    api = http;
  }
  store = Store(api);
  await store.load();
  store.watch();
  // Back in front: look for news at once.
  AppLifecycleListener(onResume: () {
    store.refresh();
    store.linkPhone();
  });
  // ?sem=1 switches on the accessibility tree for the browser walkthrough.
  if (kIsWeb && Uri.base.queryParameters['sem'] == '1') SemanticsBinding.instance.ensureSemantics();
  runApp(const PartnerApp());
  store.linkPhone();
}
