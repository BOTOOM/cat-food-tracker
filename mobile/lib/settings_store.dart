import 'package:shared_preferences/shared_preferences.dart';

class AppSettings {
  final String baseUrl;
  final String token;

  AppSettings({required this.baseUrl, required this.token});
}

class SettingsStore {
  static const baseUrlKey = 'api_base_url';
  static const tokenKey = 'api_token';
  static const emulatorDefaultUrl = 'http://10.0.2.2:8080';

  Future<AppSettings> load() async {
    final prefs = await SharedPreferences.getInstance();
    return AppSettings(
      baseUrl: prefs.getString(baseUrlKey) ?? emulatorDefaultUrl,
      token: prefs.getString(tokenKey) ?? '',
    );
  }

  Future<void> save(AppSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(baseUrlKey, settings.baseUrl.trim());
    await prefs.setString(tokenKey, settings.token.trim());
  }
}
