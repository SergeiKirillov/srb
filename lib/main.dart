// Стандартные библиотеки Dart
import 'dart:async';
import 'dart:convert';
import 'dart:io';

// Пакеты Flutter
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';
import 'package:srb/services/log_service.dart';
import 'package:flutter/foundation.dart';
import 'package:sqflite_common_ffi/sqflite_common_ffi.dart';

// Файлы проекта
import 'all_workers_page.dart';
import 'vcf_import_service.dart';
import 'cl_worker.dart';
import 'workers_page.dart';
import 'worker_storage.dart';
import 'worker_form_page.dart';
import 'log_page.dart';
import 'services/log_cleanup_service.dart';
import 'about_page.dart';

//import 'contact_export_service.dart';
//import 'contact_permission_service.dart';
//import 'city_storage.dart';

const widgetChannel = MethodChannel('com.example.srb/widget');

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  if (Platform.isLinux) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }

  runApp(const SRBApp());
}

class SRBApp extends StatelessWidget {
  const SRBApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Сменный справочник',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: .fromSeed(seedColor: Colors.blue),
        useMaterial3: true,
      ),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  DateTime selectDate = DateTime.now();
  int? requiredBrigade;

  final WorkerStorage storage = WorkerStorage();
  List<Worker> workers = [];
  bool isLoadingWorkers = true;
  String? workersError;
  StreamSubscription<List<SharedMediaFile>>? _intentSub;

  Future<void> importWorkers() async {
    try {
      final selectedFile = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['json'],
      );

      if (selectedFile == null) return;

      final jsonText = await File(selectedFile.path!).readAsString();

      final List<dynamic> data = jsonDecode(jsonText);

      final importedWorkers = data.map((item) {
        return Worker.fromJson(Map<String, dynamic>.from(item as Map));
      }).toList();

      await storage.saveWorkers(importedWorkers);

      if (!mounted) return;

      setState(() {
        workers = importedWorkers;
        workersError = null;
        isLoadingWorkers = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Работники успешно импортированы')),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Ошибка импорта: $e')));
    }
  }

  String normalizeName(String value) {
    return value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  }

  String normalizePhone(String value) {
    return value.replaceAll(RegExp(r'\D'), '');
  }

  bool isDuplicateContact(VcfContactData contact) {
    final contactName = normalizeName(contact.name);

    final contactPhones = contact.phones
        .map((phone) => normalizePhone(phone.number))
        .where((phone) => phone.isNotEmpty)
        .toSet();

    if (contactName.isEmpty) return false;

    return workers.any((worker) {
      if (normalizeName(worker.name) != contactName) {
        return false;
      }
      if (contactPhones.isEmpty) {
        return true;
      }

      final workerPhones = [
        worker.phoneMobileWork,
        worker.phoneMobilePersonal1,
        worker.phoneMobilePersonal2,
        worker.phoneWork1,
        worker.phoneWork2,
        worker.phoneWork3,
        worker.phoneShop,
      ].map(normalizePhone).where((phone) => phone.isNotEmpty).toSet();

      return contactPhones.intersection(workerPhones).isNotEmpty;
    });
  }

  Future<void> importVcf() async {
    try {
      final selectedFile = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['vcf'],
      );

      if (selectedFile == null) return;

      final content = await File(selectedFile.path!).readAsString();

      final service = VcfImportService();
      final normalizedContent = content.replaceAll(RegExp('\r?\n'), '');
      final contacts = service.readContacts(normalizedContent);

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Найдено контактов: ${contacts.length}')),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Ошибка импорта VCF: $e')));
    }
  }

  //Метод который убирает из строки 'Перенос Quoted-Printable' и объединяет строки в одну строку
  List<String> unfoldVCardLines(String content) {
    final physicalLines = content.split(RegExp(r'\r\n|\n|\r'));

    final logicalLines = <String>[];
    var currentLine = '';

    for (final line in physicalLines) {
      if (currentLine.isEmpty) {
        currentLine = line;
        continue;
      }

      //Перенос Quoted-Printable
      if (currentLine.endsWith('=')) {
        currentLine = currentLine.substring(0, currentLine.length - 1) + line;
        continue;
      }

      //Обычный перенос VCard
      if (line.startsWith(' ') || line.startsWith('\t')) {
        currentLine += line.substring(1);
        continue;
      }

      logicalLines.add(currentLine);
      currentLine = line;
    }

    if (currentLine.isNotEmpty) {
      logicalLines.add(currentLine);
    }

    return logicalLines;
  }

  //Функция получает значение файла и преобразует его в заданный
  Future<void> handleSharedFiles(List<SharedMediaFile> files) async {
    final service = VcfImportService();

    for (final file in files) {
      try {
        final content = await File(file.path).readAsString();

        // Объединяем физические строки VCF.
        final logicalLines = unfoldVCardLines(content);

        //final lines = content.split(RegExp(r'\r?\n'));

        for (var i = 0; i < logicalLines.length; i++) {
          final line = logicalLines[i];

          if (line.trim().isEmpty) {
            continue;
          }

          if (!line.contains(':')) {
            debugPrint('Некорректная строка ${i + 1}: "$line"');
          }
        }

        // Передаём объединённый текст парсеру.
        final normalizedContent = logicalLines.join('\r\n');
        final contacts = service.readContacts(normalizedContent);

        if (!mounted) return;

        /*
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              contacts
                  .map((contact) {
                    //return '${contact.name}: ${contact.phoneMobilePersonal1}';
                    return '''
                      Имя: ${contact.name}
                      Дата рождения: ${contact.birthday}
                      Цех: ${contact.shop}
                      Должность: ${contact.position}
                      Адрес: ${contact.postalCode}
                      Бригада: ${contact.brigade}
                      График: ${contact.grafic7}
                      Рабочий мобильный: ${contact.phoneMobileWork}
                      Личный 1: ${contact.phoneMobilePersonal1}
                      Личный 2: ${contact.phoneMobilePersonal2}
                      Рабочий 1: ${contact.phoneWork1}
                      Рабочий 2: ${contact.phoneWork2}
                      Рабочий 3: ${contact.phoneWork3}
                      Диспетчерский: ${contact.phoneShop}
                    ''';
                  })
                  .join('\n'),
            ),
            duration: const Duration(seconds: 5),
          ),
        ); 
        */

        for (final contact in contacts) {
          if (!mounted) return;

          await Navigator.of(context).push(
            MaterialPageRoute(
              builder: (context) => WorkerFormPage(
                initialData: contact,
                onSave: (worker) async {
                  //await WorkerStorage.saveWorker(worker);

                  final updatedWorkers = [...workers];

                  final index = updatedWorkers.indexWhere(
                    (item) => item.id == worker.id,
                  );

                  if (index == -1) {
                    updatedWorkers.add(worker);
                  } else {
                    updatedWorkers[index] = worker;
                  }

                  await saveWorkers(updatedWorkers);

                  if (!mounted) return;

                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        'Работник <<${worker.name}>> успешно сохранен',
                      ),
                      duration: const Duration(seconds: 2),
                    ),
                  );
                },
              ),
            ),
          );
        }

        /*
          MaterialPageRoute(
              builder: (context) => WorkerFormPage(
                onSave: (newWorker) async {
                  final updatedWorkers = [...currentWorkers, newWorker];
                  await widget.onWorkersChanged(updatedWorkers);
                },
              ),
            ),
       */
      } catch (e) {
        if (!mounted) return;

        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Ошибка чтения VCF: $e')));
      }
    }
  }

  /*
  Future<void> exportWorkers() async {
    try {
      final jsonText = jsonEncode(
        workers.map((worker) => worker.toJson()).toList(),
      );

      final result = await FilePicker.saveFile(
        dialogTitle: 'Экспорт работников',
        fileName: 'workers.json',
        type: FileType.custom,
        allowedExtensions: ['json'],
        bytes: utf8.encode(jsonText),
      );
      if (!mounted) return;

      if (result == null) {
        result;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Экспорт работника выполнен')),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Ошибка Экспорта: $e')));
    }
  } 
  */

  /* 
  Future<void> exportContacts() async {
    final logService = LogService();
    try {
      final granted = await ContactPermissionService.request();

      if (!granted) {
        throw Exception('Нет разрешения на работу с контактами.');
      }
      final cities = await CityStorage().loadCities();

      final exported = await ContactExportService.exportWorkers(
        workers,
        cities,
      );

      await logService.log(
        level: 'INFO',
        category: 'EXPORT',
        message: 'Экспорт контактов выполнен',
        details: 'Создано  контактов: $exported',
      );

      if (!mounted) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Создано контактов: $exported')));
    } catch (e) {
      await logService.log(
        level: 'ERROR',
        category: 'EXPORT',
        message: 'Ошибка экспорта контактов',
        details: e.toString(),
      );

      if (!mounted) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Ошибка экспорта контактов: $e')));
    }
  } 
  */

  Future<void> saveWorkers(List<Worker> updatedWorkers) async {
    await storage.saveWorkers(updatedWorkers);

    if (!mounted) return;

    setState(() {
      workers = updatedWorkers;
    });
  }

  Future<void> loadWorkers() async {
    try {
      final loadedWorkers = await storage.loadWorkers();

      if (!mounted) return;

      setState(() {
        workers = loadedWorkers;
        workersError = null;
        isLoadingWorkers = false;
      });
      openRequestedBrigade();

      //debugPrint('Загружено работников: ${workers.length}');
    } catch (e) {
      if (!mounted) return;

      setState(() {
        workersError = 'НЕ УДАЛОСЬ ЗАГРУЗИТЬ РАБОТНИКОВ: $e';
        isLoadingWorkers = true;
      });
    }
  }

  void openRequestedBrigade() {
    final brigade = requiredBrigade;

    if (brigade == null || isLoadingWorkers || workersError != null) {
      return;
    }

    requiredBrigade = null;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;

      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (context) => WorkersPage(brigade: brigade, workers: workers),
        ),
      );
    });
  }

  int countWorkersInBrigade(int brigade) {
    return workers.where((worker) => worker.brigade == brigade).length;
  }

  bool isBrigade5Working(DateTime date, int grafic7) {
    switch (grafic7) {
      case 1:
        //Выходные: Воскресенье и понедельник.
        return date.weekday >= DateTime.tuesday &&
            date.weekday <= DateTime.saturday;
      case 2:
        //Выходные: Пятница и суббота
        return (date.weekday >= DateTime.monday &&
                date.weekday <= DateTime.thursday) ||
            (date.weekday == DateTime.sunday);
      default:
        return date.weekday >= DateTime.monday &&
            date.weekday <= DateTime.friday;
    }
  }

  final Set<String> holidays = {
    '2026-01-01',
    '2026-01-02',
    '2026-10-25',
    '2026-12-31',
  };

  bool isHoliday(DateTime date) {
    final key =
        '${date.year}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';
    return holidays.contains(key);
  }

  int getNightBrigade(DateTime date) {
    final statDate = DateTime(2026, 1, 1);
    final days = DateTime(
      date.year,
      date.month,
      date.day,
    ).difference(statDate).inDays;
    const brigades = [2, 1, 4, 3];

    return brigades[days % 4];
  }

  int getNextNightBrigade(DateTime date) {
    final previousDate = DateTime(date.year, date.month, date.day + 1);
    return getNightBrigade(previousDate);
  }

  int getDayBrigade(DateTime date) {
    final nightBrigade = getNightBrigade(date);
    return switch (nightBrigade) {
      2 => 4,
      1 => 3,
      4 => 2,
      3 => 1,
      _ => 0,
    };
  }

  void goToToday() {
    setState(() {
      selectDate = DateTime.now();
    });
  }

  void previousDay() {
    setState(() {
      selectDate = selectDate.subtract(const Duration(days: 1));
    });
  }

  void nextDay() {
    setState(() {
      selectDate = selectDate.add(const Duration(days: 1));
    });
  }

  Future<void> selectedDate() async {
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: selectDate,
      firstDate: DateTime(2000, 1, 1),
      lastDate: DateTime(2035, 04, 24),
      helpText: 'Выберите дату смены',
      cancelText: 'Отмена',
      confirmText: 'Выбрать',
    );
    if (pickedDate != null) {
      setState(() {
        selectDate = pickedDate;
      });
    }
  }

  // Future<void> testLogFilter() async {
  //   final service = LogService();

  //   final allLogs = await service.getLogs();
  //   final infoLogs = await service.getLogs(level: 'INFO');
  //   final systemLogs = await service.getLogs(category: 'SYSTEM');

  //   debugPrint('Все записи: ${allLogs.length}');
  //   debugPrint('INFO: ${infoLogs.length}');
  //   debugPrint('SYSTEM: ${systemLogs.length}');
  // }

  @override
  void initState() {
    super.initState();

    LogService().log(
      level: 'INFO',
      category: 'SYSTEM',
      message: 'Запуск программы',
    );

    LogCleanupService().runAutomaticCleanup();
    /*
    .then((_) async {
      //final logs = await LogService().getLogs();
      //debugPrint('Количество записей в журнале: ${logs.length}');
    }); */

    //testLogFilter();

    widgetChannel.setMethodCallHandler((call) async {
      if (call.method == 'openBrigade') {
        final brigade = call.arguments as int;

        if (brigade < 1 || brigade > 4) {
          return;
        }

        if (!mounted) return;

        setState(() {
          requiredBrigade = brigade;
        });

        openRequestedBrigade();
      }
    });
    loadWorkers();

    if (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS) {
      _intentSub = ReceiveSharingIntent.instance.getMediaStream().listen(
        (files) {
          //        for (final file in files) {
          //          debugPrint('Получен файл: ${file.path}');
          //        }
          handleSharedFiles(files);
        },
        onError: (error) {
          debugPrint('Ошибка получения файла: $error');
        },
      );

      ReceiveSharingIntent.instance.getInitialMedia().then((files) {
        //      for (final file in files) {
        //        debugPrint('Получен начальный файл: ${file.path}');
        //      }
        handleSharedFiles(files);
        ReceiveSharingIntent.instance.reset();
      });
    }
  }

  @override
  void dispose() {
    _intentSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final weekdays = [
      'Понедельник',
      'Вторник',
      'Среда',
      'Четверг',
      'Пятница',
      'Суббота',
      'Воскресенье',
    ];
    final weekdayText = weekdays[selectDate.weekday - 1];

    final dateText =
        '$weekdayText, '
        '${selectDate.day.toString().padLeft(2, '0')}.'
        '${selectDate.month.toString().padLeft(2, '0')}.'
        '${selectDate.year}';

    final previousNight = getNightBrigade(selectDate);
    final day = getDayBrigade(selectDate);
    final nextNight = getNextNightBrigade(selectDate);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Сменный справочник'),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert),
            onSelected: (value) {
              switch (value) {
                case 'workers':
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => AllWorkersPage(
                        workers: workers,
                        onWorkersChanged: saveWorkers,
                      ),
                    ),
                  );
                  break;
                case 'import':
                  //Здесь импорт работников.
                  importWorkers();
                  break;
                case 'importVcf':
                  //VCF
                  importVcf();
                  break;
                /* 
                case 'export':
                  //Здесь экспорт работников.
                  exportWorkers();
                  break;
                case 'exportContacts':
                  exportContacts();
                  break; 
                */
                case 'logs':
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => const LogPage()),
                  );
                  break;
                case 'about':
                  //Информация о программе
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => const AboutPage()),
                  );
                  break;
              }
            },
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: 'workers',
                child: ListTile(
                  leading: Icon(Icons.people),
                  title: Text('Просмотр работников'),
                ),
              ),
              const PopupMenuItem(
                value: 'import',
                child: ListTile(
                  leading: Icon(Icons.file_open),
                  title: Text('Импорт работников'),
                ),
              ),
              const PopupMenuItem(
                value: 'importVcf',
                child: ListTile(
                  leading: Icon(Icons.contact_page),
                  title: Text('Импорт контактов VCF'),
                ),
              ),
              const PopupMenuItem(
                value: 'export',
                child: ListTile(
                  leading: Icon(Icons.save_alt),
                  title: Text('Эксорт работников'),
                ),
              ),
              /* const PopupMenuItem(
                child: ListTile(
                  leading: Icon(Icons.contacts),
                  title: Text('Экспорт контактов'),
                ),
              ), */
              const PopupMenuItem(
                value: 'logs',
                child: ListTile(
                  leading: Icon(Icons.history),
                  title: Text('Журнал событий'),
                ),
              ),
              const PopupMenuItem(
                value: 'about',
                child: ListTile(
                  leading: Icon(Icons.info_outline),
                  title: Text('О программе'),
                ),
              ),
            ],
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ElevatedButton.icon(
            //   onPressed: importWorkers,
            //   icon: const Icon(Icons.upload_file),
            //   label: const Text('Импорт сотрудников'),
            // ),

            const Text(
              'Расписание смен',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconButton(
                      onPressed: previousDay,
                      icon: const Icon(Icons.chevron_left),
                    ),
                    Expanded(
                      child: TextButton(
                        onPressed: selectedDate,
                        child: Text(
                          dateText,
                          textAlign: TextAlign.center,
                          softWrap: true,
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: isHoliday(selectDate)
                                ? Colors.red
                                : selectDate.weekday >= 6
                                ? Colors.green
                                : Colors.black,
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: nextDay,
                      icon: const Icon(Icons.chevron_right),
                    ),
                  ],
                ),
              ),
            ),
            if (isHoliday(selectDate))
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text(
                  'Праздничный день',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.red,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: goToToday,
                icon: const Icon(Icons.today),
                label: const Text('Сегодня'),
              ),
            ),
            const SizedBox(height: 5),
            //------------------------------
            Card(
              child: ListTile(
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) =>
                          WorkersPage(brigade: previousNight, workers: workers),
                    ),
                  );
                },
                title: const Text('Предыдущая ночная смена'),
                subtitle: Text(
                  '19:00 - 7:00 | Бригада №$previousNight'
                  ' - ${countWorkersInBrigade(previousNight)} работников',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                leading: const Icon(
                  Icons.nightlight_round,
                  color: Colors.blue,
                  size: 30,
                ),
              ),
            ),
            //------------------------------------------------------------------
            const SizedBox(height: 5),

            Card(
              child: ListTile(
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) =>
                          WorkersPage(brigade: day, workers: workers),
                    ),
                  );
                },
                title: const Text('Дневная смена'),
                subtitle: Text(
                  '07:00 - 19:00 | Бригада № $day'
                  ' - ${countWorkersInBrigade(day)} работников',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                leading: const Icon(
                  Icons.wb_sunny,
                  color: Colors.amber,
                  size: 30,
                ),
              ),
            ),
            const SizedBox(height: 5),

            Card(
              child: ListTile(
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) =>
                          WorkersPage(brigade: nextNight, workers: workers),
                    ),
                  );
                },
                title: const Text('Ночная смена (следующая)'),
                subtitle: Text(
                  '19:00 - 7:00 | Бригада № $nextNight'
                  ' - ${countWorkersInBrigade(nextNight)} работников',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                leading: const Icon(
                  Icons.nightlight_round,
                  color: Colors.blue,
                  size: 30,
                ),
              ),
            ),
            const SizedBox(height: 10),

            Card(
              child: ListTile(
                onTap: () {
                  final workingWorkers = workers.where((worker) {
                    return worker.brigade == 5 &&
                        worker.working &&
                        isBrigade5Working(selectDate, worker.grafic7);
                  }).toList();

                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) =>
                          WorkersPage(brigade: 5, workers: workingWorkers),
                    ),
                  );
                },
                title: const Text('5-я Бригада'),
                subtitle: Text(
                  'Работает: '
                  '${workers.where((worker) => (worker.brigade == 5 && worker.working && isBrigade5Working(selectDate, worker.grafic7))).length} '
                  'из ${countWorkersInBrigade(5)} работников',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                leading: const Icon(Icons.group, color: Colors.green, size: 30),
              ),
            ),
            //------------------------------------------------------------------
          ],
        ),
      ),
    );
  }
}
