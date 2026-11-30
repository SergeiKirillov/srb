import 'package:flutter/material.dart';

import 'models/log_entry.dart';
import 'services/log_service.dart';
import 'services/log_cleanup_service.dart';
import 'services/log_settings_service.dart';
import 'log_details_dialog.dart';
import 'services/log_export_service.dart';

//Экран журнала событий
class LogPage extends StatefulWidget {
  const LogPage({super.key});

  @override
  State<LogPage> createState() => _LogPageState();
}

class _LogPageState extends State<LogPage> {
  final LogService _logService = LogService();
  final LogExportService _logExportService = LogExportService();
  final LogCleanupService _logCleanupService = LogCleanupService();
  final LogSettingsService _logSettingsService = LogSettingsService();

  List<LogEntry> logs = [];
  bool isLoading = true;

  //Поле сортировки
  int sortColumnIndex = 0;

  //Направление сортировки
  bool sortAscending = false;

  //Выбранные фильтры
  String? selectedLevel;
  String? selectedCategory;

  bool autoCleanupEnabled = true;
  int cleanupDays = 1;

  Future<void> loadCleanupSettings() async {
    final enabled = await _logSettingsService.getAutoCleanup();

    if (!mounted) return;

    setState(() {
      autoCleanupEnabled = enabled;
    });
  }

  @override
  void initState() {
    super.initState();
    loadLogs();
    loadCleanupSettings();
  }

  //Загружает записи журнала
  Future<void> loadLogs() async {
    final result = await _logService.getLogs();

    if (!mounted) return;

    setState(() {
      logs = result;
      isLoading = false;
    });
  }

  //Сортровка записи журнала
  void sortLogs(int columnIndex, bool ascending) {
    setState(() {
      sortColumnIndex = columnIndex;
      sortAscending = ascending;

      logs.sort((a, b) {
        int result;

        switch (columnIndex) {
          case 0:
            result = a.date.compareTo(b.date);
            break;
          case 1:
            result = a.level.compareTo(b.level);
            break;
          case 2:
            result = a.category.compareTo(b.category);
            break;
          default:
            result = a.message.compareTo(b.message);
        }
        return ascending ? result : -result;
      });
    });
  }

  //Применяет выбранные фильтры
  Future<void> filterLogs() async {
    final result = await _logService.getLogs(
      level: selectedLevel,
      category: selectedCategory,
    );

    if (!mounted) return;

    setState(() {
      logs = result;
    });

    sortLogs(sortColumnIndex, sortAscending);
  }

  Future<void> exportLogs() async {
    final success = await _logExportService.exportLogs();

    if (!mounted) return;

    await loadLogs();

    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          success
              ? 'Экспорт журнала выполнен'
              : 'Экспорт не выполнен или отменен',
        ),
      ),
    );
  }

  Future<void> toggleAutoCleanup(bool value) async {
    await _logSettingsService.setAutoCleanup(value);

    if (!mounted) return;

    setState(() {
      autoCleanupEnabled = value;
    });

    await _logService.log(
      level: 'INFO',
      category: 'SYSTEM',
      message: value
          ? 'Автоматическая очистка включена'
          : 'Автоматическая очистка отключена',
    );
  }

  void showCleanupSettings() {
    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Очистка журнала'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SwitchListTile(
                    title: const Text('Автоматическая очистка'),
                    subtitle: const Text('Удалять записи старше месяца'),
                    value: autoCleanupEnabled,
                    onChanged: (value) async {
                      await toggleAutoCleanup(value);
                      setDialogState(() {});
                    },
                  ),
                  const Divider(),
                  DropdownButtonFormField<int>(
                    initialValue: cleanupDays,
                    decoration: const InputDecoration(
                      labelText: 'Удалить записи старше',
                    ),
                    items: [1, 7, 30, 90].map((days) {
                      return DropdownMenuItem(
                        value: days,
                        child: Text('$days дн.'),
                      );
                    }).toList(),
                    onChanged: (value) {
                      if (value == null) return;

                      setDialogState(() {
                        cleanupDays = value;
                      });
                    },
                  ),
                ],
              ),

              actions: [
                TextButton(
                  onPressed: () async {
                    final confirmed = await showDialog<bool>(
                      context: context,
                      builder: (context) => AlertDialog(
                        title: const Text('Подтверждение'),
                        content: Text(
                          'Удалить записи старше $cleanupDays дн. ?',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(context, false),
                            child: const Text('Отмена'),
                          ),
                          TextButton(
                            onPressed: () => Navigator.pop(context, true),
                            child: const Text('Удалить'),
                          ),
                        ],
                      ),
                    );
                    if (confirmed == true) {
                      await runManualCleanup();
                    }
                  },
                  child: const Text('Очистить'),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Закрыть'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> runManualCleanup() async {
    final count = await _logCleanupService.runManualCleanup(cleanupDays);

    if (!mounted) return;

    await loadLogs();

    if (!mounted) return;

    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('Удалено записей: $count')));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Журнал событий'),
        actions: [
          IconButton(
            onPressed: exportLogs,
            icon: const Icon(Icons.save_alt),
            tooltip: 'Экспорт журнала в JSON',
          ),
          IconButton(
            onPressed: showCleanupSettings,
            icon: const Icon(Icons.cleaning_services),
            tooltip: 'Настройка очистки журнала',
          ),
        ],
      ),
      body: Column(
        children: [
          //Здесь фильтры
          Padding(
            padding: const EdgeInsets.all(8.0),
            child: DropdownButtonFormField<String>(
              initialValue: selectedLevel,
              decoration: const InputDecoration(
                labelText: 'Уровень события',
                border: OutlineInputBorder(),
              ),
              items: [
                const DropdownMenuItem(value: null, child: Text('Все уровни')),
                ...['INFO', 'WARNING', 'ERROR'].map(
                  (level) => DropdownMenuItem(value: level, child: Text(level)),
                ),
              ],
              onChanged: (value) {
                selectedLevel = value;
                filterLogs();
              },
            ),
          ),

          Padding(
            padding: const EdgeInsets.all(8.0),
            child: DropdownButtonFormField<String>(
              initialValue: selectedCategory,
              decoration: const InputDecoration(
                labelText: 'Категория события',
                border: OutlineInputBorder(),
              ),
              items: [
                const DropdownMenuItem<String>(
                  value: null,
                  child: Text('Все категории'),
                ),
                ...['SYSTEM', 'WORKER', 'IMPORT', 'EXPORT'].map(
                  (category) =>
                      DropdownMenuItem(value: category, child: Text(category)),
                ),
              ],
              onChanged: (value) {
                selectedCategory = value;
                filterLogs();
              },
            ),
          ),

          Expanded(
            child: isLoading
                ? const Center(child: CircularProgressIndicator())
                : logs.isEmpty
                ? const Center(child: Text('Журнал пуст'))
                : SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: SingleChildScrollView(
                      child: DataTable(
                        sortColumnIndex: sortColumnIndex,
                        sortAscending: sortAscending,
                        columns: [
                          DataColumn(
                            label: const Text('Дата и время'),
                            onSort: sortLogs,
                          ),
                          DataColumn(
                            label: const Text('Уровень'),
                            onSort: sortLogs,
                          ),
                          DataColumn(
                            label: const Text('Категория'),
                            onSort: sortLogs,
                          ),
                          DataColumn(
                            label: const Text('Сообщение'),
                            onSort: sortLogs,
                          ),
                        ],
                        rows: logs.map((log) {
                          return DataRow(
                            onSelectChanged: (selected) {
                              if (selected == true) {
                                showDialog(
                                  context: context,
                                  builder: (context) =>
                                      LogDetailsDialog(log: log),
                                );
                              }
                            },
                            cells: [
                              DataCell(Text(log.date.toString())),
                              DataCell(Text(log.level)),
                              DataCell(Text(log.category)),
                              DataCell(Text(log.message)),
                            ],
                          );
                        }).toList(),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
