import 'package:shared_preferences/shared_preferences.dart';

//Настройки журнала событий
class LogSettingsService {
  static const String _autoCleanupKey = 'log_auto_cleanup';

  //Возвращает состояние автоматической очистки.
  Future<bool> getAutoCleanup() async {
    final prefs = await SharedPreferences.getInstance();

    return prefs.getBool(_autoCleanupKey) ?? true;
  }

  //Сохраняем состояние автоматической очистки
  Future<void> setAutoCleanup(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();

    await prefs.setBool(_autoCleanupKey, enabled);
  }
}
