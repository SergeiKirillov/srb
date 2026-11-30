import 'log_service.dart';
import 'log_settings_service.dart';

//Сервис очистки журнала событий
class LogCleanupService {
  final LogService _logService = LogService();
  final LogSettingsService _settingsService = LogSettingsService();

  //Выполняет автоматическую очистку журнала.
  Future<void> runAutomaticCleanup() async {
    final enabled = await _settingsService.getAutoCleanup();

    if (!enabled) return;

    final date = DateTime.now().subtract(const Duration(days: 30));

    await _logService.deleteLogsBefore(date, automatic: true);
  }

  Future<int> runManualCleanup(int days) async {
    final date = DateTime.now().subtract(Duration(days: days));

    return await _logService.deleteLogsBefore(date, automatic: false);
  }
  
}
