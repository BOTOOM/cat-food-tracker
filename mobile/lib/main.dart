import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:flutter/material.dart';

import 'api_client.dart';
import 'screens/home_screen.dart';
import 'screens/settings_screen.dart';
import 'settings_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('es');
  Intl.defaultLocale = 'es';
  runApp(const CatFoodTrackerApp());
}

class CatFoodTrackerApp extends StatefulWidget {
  const CatFoodTrackerApp({super.key});

  @override
  State<CatFoodTrackerApp> createState() => _CatFoodTrackerAppState();
}

class _CatFoodTrackerAppState extends State<CatFoodTrackerApp> {
  final _settingsStore = SettingsStore();
  late Future<AppSettings> _settingsFuture;
  AppSettings? _settings;

  @override
  void initState() {
    super.initState();
    _settingsFuture = _settingsStore.load().then((settings) {
      _settings = settings;
      return settings;
    });
  }

  ApiClient _apiFor(AppSettings settings) => ApiClient(baseUrl: settings.baseUrl, token: settings.token);

  Future<void> _openSettings(BuildContext context) async {
    final current = _settings;
    if (current == null) return;
    final updated = await Navigator.of(context).push<AppSettings>(
      MaterialPageRoute(builder: (_) => SettingsScreen(settings: current)),
    );
    if (updated != null) {
      await _settingsStore.save(updated);
      setState(() => _settings = updated);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: const Color(0xff0f766e),
      brightness: Brightness.light,
    );
    return MaterialApp(
      title: 'Comida de gatos',
      debugShowCheckedModeBanner: false,
      locale: const Locale('es'),
      supportedLocales: const [Locale('es')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: colorScheme,
        cardTheme: const CardThemeData(margin: EdgeInsets.zero),
        inputDecorationTheme: const InputDecorationTheme(filled: false),
      ),
      home: FutureBuilder<AppSettings>(
        future: _settingsFuture,
        builder: (context, snapshot) {
          final settings = _settings ?? snapshot.data;
          if (settings == null) {
            return const Scaffold(body: Center(child: CircularProgressIndicator()));
          }
          return HomeScreen(
            key: ValueKey('${settings.baseUrl}|${settings.token.length}'),
            api: _apiFor(settings),
            onOpenSettings: () => _openSettings(context),
          );
        },
      ),
    );
  }
}
