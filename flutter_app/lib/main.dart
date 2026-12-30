import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'app.dart';
import 'core/store.dart';
import 'data/api.dart';
import 'data/http_api.dart';
import 'data/mock_api.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(statusBarColor: Colors.transparent, statusBarIconBrightness: Brightness.dark, systemNavigationBarColor: Colors.white, systemNavigationBarIconBrightness: Brightness.dark));
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  GoRouter.optionURLReflectsImperativeAPIs = true;
  // Sample mode unless the app is built with the backend's address:
  // --dart-define=API_URL=http://localhost:4400
  const url = String.fromEnvironment('API_URL');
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
  // ?sem=1 switches on the accessibility tree for the browser walkthrough.
  if (kIsWeb && Uri.base.queryParameters['sem'] == '1') SemanticsBinding.instance.ensureSemantics();
  runApp(const PartnerApp());
}
