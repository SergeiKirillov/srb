import '../models/log_entry.dart';
import 'log_storage.dart';

class LogService {
  final LogStorage _storage = LogStorage();

  //Регистрирует новые событие
  Future<int> log({
    required String level,
    required String category, 
    required String message, 
    String? details,
  }) async {
    final entry =LogEntry(
      date: DateTime.now(), 
      level: level, 
      category: category, 
      message: message, 
      details: details,
    );
    return await _storage.insertLog(entry);
  }

  Future<List<LogEntry>> getLogs({
    String? level,
    String? category,
  }) async {
    return await _storage.getLogs(
      level: level,
      category: category,
    );
  }

  Future<int> deleteLogsBefore(
    DateTime date, {
      required bool automatic,
    }) async {

      try{
        final count = await _storage.deleteLogsBefore(date);

        await log(
          level:'INFO',
          category: 'SYSTEM',
          message: automatic ? 'Автоматическая очистка журнала' : 'Ручная очистка журнала',
          details: 'Удалено записей: $count',

        );

        return count;

      } catch (e) {
        await log(
          level: 'ERROR',
          category: 'SYSTEM',
          message: 'Ошибка очистки журнала',
          details: e.toString(),
        );
        rethrow;
      }
    }
  
}