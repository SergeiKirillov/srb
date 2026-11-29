import 'dart:typed_data';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';

//import '../models/log_entry.dart';
import 'log_service.dart';

//Сервис экспорта журнала событий

class LogExportService {
  final LogService _logService = LogService();

  Future<bool> exportLogs() async {
    try {
      final logs = await _logService.getLogs();

      final jsonText = jsonEncode(logs.map((log) => log.toMap()).toList());

      final result = await FilePicker.saveFile(
        dialogTitle: 'Эксорт журнала событий',
        fileName: 'srb_logs.json',
        bytes: Uint8List.fromList(utf8.encode(jsonText)),
      );

      if (result != null) {
        return false;
      }

      await _logService.log(
        level: 'INFO',
        category: 'EXPORT',
        message: 'Экспорт журнала выполнен',
        details: 'Файл: $result',
      );

      return true;
    } catch (e) {
      await _logService.log(
        level: 'ERROR',
        category: 'EXPORT',
        message: 'Ошибка экспорта журнала',
        details: e.toString(),
      );
      return false;
    }
  }
}
