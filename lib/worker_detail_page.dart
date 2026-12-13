import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:srb/city_storage.dart';
import 'package:srb/contact_export_service.dart';
import 'package:url_launcher/url_launcher.dart';
//import 'package:cross_file/cross_file.dart';
import 'package:share_plus/share_plus.dart';
//import 'package:vcard_dart/vcard_dart.dart';

import 'cl_worker.dart';
import 'worker_form_page.dart';
import 'services/log_service.dart';

enum WorkerDetailAction { updated, deleted, cancelled }

class WorkerDetailResult {
  final WorkerDetailAction action;
  final Worker? worker;

  const WorkerDetailResult({required this.action, this.worker});
}

class WorkerDetailPage extends StatelessWidget {
  final Worker worker;

  const WorkerDetailPage({super.key, required this.worker});

  String? preparePhoneNumber(String phone, {required bool mobile}) {
    final value = phone.trim();

    if (value.isEmpty) return null;

    if (mobile) {
      //Мобильный номер должен быть в формате +7 ХХХ ХХХ ХХ ХХ .

      final normalized = value.replaceAll(RegExp(r'\s+'), '');

      if (RegExp(r'^\+7\d{10}$').hasMatch(normalized)) {
        return normalized;
      }
      return null;
    }

    //Рабочий городской номер: 6 цифр + код Казахстана и города
    if (RegExp(r'^\d{6}$').hasMatch(value)) {
      return '+77213$value';
    }

    return null;
  }

  Future<void> _openContactInPhonebook(BuildContext context) async {
    final logService = LogService();
    try {
      final cities = await CityStorage().loadCities();
      final vCard = ContactExportService.buildVCard(worker, cities);

      final directory = await getTemporaryDirectory();
      final file = File('${directory.path}/contact.vcf');

      await file.writeAsString(vCard, encoding: utf8);

      await logService.log(
        level: 'INFO',
        category: 'EXPORT',
        message: 'Подготовлен контакт для импорта',
        details: 'Работник: ${worker.name}; файл: ${file.path}',
      );

      await OpenFilex.open(file.path, type: 'text/vcard');
    } catch (e) {
      await logService.log(
        level: 'ERROR',
        category: 'EXPORT',
        message: 'Ошибка передачи контакта',
        details: 'Работник: ${worker.name}; ${e.toString()}',
      );

      if (!context.mounted) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Ошибка передачи контакта: $e')));
    }
  }

  Future<void> _shareContact(BuildContext context) async {
    final logService = LogService();

    try {
      final cities = await CityStorage().loadCities();
      final vCard = ContactExportService.buildVCard(worker, cities);

      final file = XFile.fromData(
        utf8.encode(vCard),
        mimeType: 'text/vcard',
        name: 'contact.vcf',
      );

      await SharePlus.instance.share(
        ShareParams(files: [file], subject: 'Контакт ${worker.name}'),
      );

      await logService.log(
        level: 'INFO',
        category: 'EXPORT',
        message: 'Передача контакта через меню Android',
        details: 'Работник: ${worker.name}',
      );
    } catch (e) {
      await logService.log(
        level: 'ERROR',
        category: 'EXPORT',
        message: 'Ошибка передачи контакта',
        details: 'Работник: ${worker.name}; ${e.toString()}',
      );

      if (!context.mounted) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Ошибка передачи контакта: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Карточка работника'),
        actions: [
          PopupMenuButton<String>(
            onSelected: (value) {
              if (value == 'share') {
                _shareContact(context);
              } else if (value == 'phonebook') {
                _openContactInPhonebook(context);
              }
            },
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: 'share',
                child: ListTile(
                  leading: Icon(Icons.share),
                  title: Text('Поделиться контактом'),
                ),
              ),
              const PopupMenuItem(
                value: 'phonebook',
                child: ListTile(
                  leading: Icon(Icons.contacts),
                  title: Text('Передача в телефонную книгу'),
                ),
              ),
            ],
          ),
          IconButton(
            tooltip: 'Редактировать',
            icon: const Icon(Icons.edit),
            onPressed: () async {
              //Открытие формы для редактирования
              final updatedWorker = await Navigator.push<Worker>(
                context,
                MaterialPageRoute(
                  builder: (context) => WorkerFormPage(
                    worker: worker,
                    onSave: (updatedWorker) async {
                      // Сохранение списка подключается на экране «Все работники».
                    },
                  ),
                ),
              );
              if (!context.mounted || updatedWorker == null) return;
              //Navigator.pop(context, updatedWorker);
              Navigator.pop(
                context,
                WorkerDetailResult(
                  action: WorkerDetailAction.updated,
                  worker: updatedWorker,
                ),
              );
            },
          ),
          //2 -button - Удаление работника
          IconButton(
            tooltip: 'Удаление работника',
            icon: const Icon(Icons.delete),
            onPressed: () async {
              final confirmed = await showDialog<bool>(
                context: context,
                builder: (dialogContext) => AlertDialog(
                  title: const Text('Удаление работника'),
                  content: Text('Удалить работника ${worker.name}?'),
                  actions: [
                    TextButton(
                      onPressed: () {
                        Navigator.pop(dialogContext, false);
                      },
                      child: const Text('Отмена'),
                    ),
                    TextButton(
                      onPressed: () {
                        Navigator.pop(dialogContext, true);
                      },
                      child: const Text('Удалить'),
                    ),
                  ],
                ),
              );

              if (confirmed != true || !context.mounted) return;

              Navigator.pop(
                context,
                const WorkerDetailResult(action: WorkerDetailAction.deleted),
              );
            },
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(worker.name, style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 20),

            ListTile(
              leading: const Icon(Icons.cake),
              title: const Text('Дата рождения'),
              subtitle: Text(
                '${worker.birthday.day.toString().padLeft(2, '0')}.'
                '${worker.birthday.month.toString().padLeft(2, '0')}.'
                '${worker.birthday.year}',
              ),
            ),
            ListTile(
              leading: const Icon(Icons.work),
              title: const Text('Должность'),
              subtitle: Text(worker.position),
            ),

            ListTile(
              leading: const Icon(Icons.location_on),
              title: const Text('Адрес'),
              subtitle: FutureBuilder(
                future: CityStorage().loadCities(),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Text('Загрузка адреса...');
                  }
                  if (snapshot.hasError) {
                    return const Text('Ошибка загрузки адреса');
                  }
                  final cities = snapshot.data ?? [];

                  final matchingCities = cities.where(
                    (city) => city.postalCode == worker.cityPostalCode,
                  );

                  final cityName = matchingCities.isNotEmpty
                      ? matchingCities.first.name
                      : 'Город не найден';

                  final addressParts = <String>[
                    cityName,
                    if (worker.street.isNotEmpty) 'ул. ${worker.street}',
                    if (worker.house.isNotEmpty) 'д. ${worker.house}',
                    if (worker.apartment.isNotEmpty) 'кв. ${worker.apartment}',
                  ];

                  return Text(addressParts.join(', '));
                },
              ),
            ),

            ListTile(
              leading: const Icon(Icons.groups),
              title: const Text('Бригада'),
              subtitle: Text('${worker.brigade}'),
            ),

            ListTile(
              leading: Icon(
                worker.working ? Icons.check_circle : Icons.cancel,
                color: worker.working ? Colors.green : Colors.red,
              ),
              title: const Text('Статус'),
              subtitle: Text(worker.working ? 'Работает' : 'Не работает'),
            ),

            const Divider(),

            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Телефоны',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
            ),

            WorkerPhoneTile(
              title: 'Рабочий мобильный',
              phone: worker.phoneMobileWork,
              mobile: true,
              cityPostalCode: worker.cityPostalCode,
            ),

            WorkerPhoneTile(
              title: 'Личный мобильный 1',
              phone: worker.phoneMobilePersonal1,
              mobile: true,
              cityPostalCode: worker.cityPostalCode,
            ),

            WorkerPhoneTile(
              title: 'Личный мобильный 2',
              phone: worker.phoneMobilePersonal2,
              mobile: true,
              cityPostalCode: worker.cityPostalCode,
            ),

            WorkerPhoneTile(
              title: 'Рабочий телефон 1',
              phone: worker.phoneWork1,
              cityPostalCode: worker.cityPostalCode,
            ),

            WorkerPhoneTile(
              title: 'Рабочий телефон 2',
              phone: worker.phoneWork2,
              mobile: true,
              cityPostalCode: worker.cityPostalCode,
            ),

            WorkerPhoneTile(
              title: 'Рабочий телефон 3',
              phone: worker.phoneWork3,
              cityPostalCode: worker.cityPostalCode,
            ),

            WorkerPhoneTile(
              title: 'Цеховой телефон',
              phone: worker.phoneShop,
              cityPostalCode: worker.cityPostalCode,
            ),
          ],
        ),
      ),
    );
  }
}

class WorkerPhoneTile extends StatelessWidget {
  final String title;
  final String phone;
  final bool mobile;
  final String cityPostalCode;

  const WorkerPhoneTile({
    super.key,
    required this.title,
    required this.phone,
    this.mobile = false,
    required this.cityPostalCode,
  });

  String? preparePhoneNumber() {
    final value = phone.trim();

    if (value.isEmpty) return null;

    if (mobile) {
      final normalized = value.replaceAll(RegExp(r'\s+'), '');

      if (RegExp(r'^\+7\d{10}$').hasMatch(normalized)) {
        return normalized;
      }
      return null;
    }

    final digits = value.replaceAll(RegExp(r'\s+'), '');
    if (RegExp(r'^96\d{4}$').hasMatch(digits)) {
      //return '+77213$value';
      return digits;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final value = phone.trim();

    if (value.isEmpty) {
      return const SizedBox.shrink();
    }

    final number = preparePhoneNumber();
    final isInternal = !mobile && RegExp(r'^\d{3}$').hasMatch(value);

    return ListTile(
      leading: const Icon(Icons.phone),
      title: Text(title),
      subtitle: Text(
        isInternal
            ? '$value (внутренний номер)'
            : number == null
            ? '$value (неверный формат номера)'
            : value,
      ),
      trailing: number == null
          ? null
          : IconButton(
              icon: const Icon(Icons.call),
              tooltip: 'Позвонить',
              onPressed: () async {
                String dialNumber = number;

                if (!mobile) {
                  try {
                    final cities = await CityStorage().loadCities();

                    final matchingCities = cities.where(
                      (city) => city.postalCode == cityPostalCode,
                    );

                    if (matchingCities.isEmpty ||
                        matchingCities.first.phoneCode.trim().isEmpty) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Не найден телефонный код города. '
                              'Проверте справичник городов.',
                            ),
                          ),
                        );
                      }
                      return;
                    }

                    final phoneCode = matchingCities.first.phoneCode.trim();

                    if (!RegExp(r'^\+\d+$').hasMatch(phoneCode)) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Неверный телефонный код города.'),
                          ),
                        );
                      }
                      return;
                    }

                    dialNumber = '$phoneCode$number';
                  } catch (_) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Не удалось загрузить справочник городов',
                          ),
                        ),
                      );
                    }
                    return;
                  }
                }
                final uri = Uri(scheme: 'tel', path: dialNumber);

                try {
                  final launched = await launchUrl(uri);
                  if (!launched && context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Не удалось открыть приложение телефона'),
                      ),
                    );
                  }
                } catch (_) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Ошибка при открытии приложения телефона',
                        ),
                      ),
                    );
                  }
                }
              },
            ),
    );
  }
}
