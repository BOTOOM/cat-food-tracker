import 'package:shared_preferences/shared_preferences.dart';

class AppSettings {
  final String baseUrl;
  final String token;

  AppSettings({required this.baseUrl, required this.token});
}

class SettingsStore {
  static const defaultBaseUrl = String.fromEnvironment('DEFAULT_API_BASE_URL');
  static const defaultApiToken = String.fromEnvironment('DEFAULT_API_TOKEN');
  static const baseUrlKey = 'api_base_url';
  static const tokenKey = 'api_token';
  Future<AppSettings> load() async {
    final prefs = await SharedPreferences.getInstance();
    return AppSettings(
      baseUrl: prefs.getString(baseUrlKey) ?? defaultBaseUrl,
      token: prefs.getString(tokenKey) ?? defaultApiToken,
    );
  }

  Future<void> save(AppSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(baseUrlKey, settings.baseUrl.trim());
    await prefs.setString(tokenKey, settings.token.trim());
  }
}
