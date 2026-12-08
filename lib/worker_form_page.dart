import 'package:flutter/material.dart';
import 'package:srb/vcf_import_service.dart';

import 'cl_worker.dart';

import 'package:flutter/services.dart';

import 'cl_city.dart';
import 'city_storage.dart';

import 'dart:io';

import 'package:file_picker/file_picker.dart';

class WorkerFormPage extends StatefulWidget {
  final Worker? worker;
  final VcfContactData? initialData;
  final Future<void> Function(Worker) onSave;

  const WorkerFormPage({
    super.key,
    this.worker,
    this.initialData,
    required this.onSave,
  });

  @override
  State<WorkerFormPage> createState() => _WorkerFormPageState();
}

class MobilePhoneFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');

    if (digits.isEmpty) {
      return const TextEditingValue(
        text: '',
        selection: TextSelection.collapsed(offset: 0),
      );
    }

    final startsWithPlusSeven = newValue.text.startsWith('+7');
    final hasLeadingSevenCountryCode =
        !startsWithPlusSeven && digits.startsWith('7') && digits.length > 10;

    String nationalNumber;

    if (startsWithPlusSeven || hasLeadingSevenCountryCode) {
      nationalNumber = digits.substring(1);
    } else {
      nationalNumber = digits;
    }

    if (nationalNumber.length > 10) {
      nationalNumber = nationalNumber.substring(0, 10);
    }

    final cursorOffset = newValue.selection.extentOffset
        .clamp(0, newValue.text.length)
        .toInt();

    var digitsBeforeCursor = newValue.text
        .substring(0, cursorOffset)
        .replaceAll(RegExp(r'[^0-9]'), '')
        .length;

    if (startsWithPlusSeven && cursorOffset >= 2 ||
        hasLeadingSevenCountryCode && cursorOffset >= 1) {
      digitsBeforeCursor--;
    }

    digitsBeforeCursor = digitsBeforeCursor
        .clamp(0, nationalNumber.length)
        .toInt();

    final buffer = StringBuffer('+7');

    var formattedCursorOffset = 2;

    for (var i = 0; i < nationalNumber.length; i++) {
      if (i == 0 || i == 3 || i == 6 || i == 8) {
        buffer.write(' ');
        if (i < digitsBeforeCursor) {
          formattedCursorOffset++;
        }
      }
      buffer.write(nationalNumber[i]);

      if (i < digitsBeforeCursor) {
        formattedCursorOffset++;
      }
    }

    return TextEditingValue(
      text: buffer.toString(),
      selection: TextSelection.collapsed(offset: formattedCursorOffset),
    );
  }
}

class WorkPhoneFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digitsBeforeCursor = newValue.text
        .substring(
          0,
          newValue.selection.extentOffset.clamp(0, newValue.text.length),
        )
        .replaceAll(RegExp(r'\D'), '')
        .length;

    final digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    final limitedDigits = digits.length > 6 ? digits.substring(0, 6) : digits;

    final buffer = StringBuffer();

    for (var i = 0; i < limitedDigits.length; i++) {
      if (i == 2 || i == 4) {
        buffer.write(' ');
      }
      buffer.write(limitedDigits[i]);
    }

    final formatted = buffer.toString();

    var cursorPosition = digitsBeforeCursor.clamp(0, limitedDigits.length);
    if (cursorPosition > 2) cursorPosition++;
    if (cursorPosition > 5) cursorPosition++;

    cursorPosition = cursorPosition.clamp(0, formatted.length);

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: cursorPosition),
    );
  }
}

class _WorkerFormPageState extends State<WorkerFormPage> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _shopController = TextEditingController();
  final _positionController = TextEditingController();
  final _streetController = TextEditingController();
  final _houseController = TextEditingController();
  final _apartmentController = TextEditingController();
  final CityStorage _cityStorage = CityStorage();
  List<City> _cities = [];
  String _cityPostalCode = '101400';
  final _phoneMobileWorkController = TextEditingController();
  final _phoneMobilePersonal1Controller = TextEditingController();
  final _phoneMobilePersonal2Controller = TextEditingController();
  final _phoneWork1Controller = TextEditingController();
  final _phoneWork2Controller = TextEditingController();
  final _phoneWork3Controller = TextEditingController();
  final _phoneShopController = TextEditingController();
  DateTime _birthday = DateTime(2000, 1, 1);
  int _brigade = 5;
  int _grafic7 = 0;
  bool _working = true;
  List<VcfContactData> _vcfContacts = [];
  List<VcfPhoneData> _vcfPhones = [];

  int _vcfCurrentIndex = 0;

  String _formatWorkPhone(String phone) {
    final digits = phone.replaceAll(RegExp(r'\D'), '');

    if (digits.length != 6) return phone;

    return '${digits.substring(0, 2)} '
        '${digits.substring(2, 4)} '
        '${digits.substring(4, 6)}';
  }

  //TODO Преобразование из рабочего 6 значного в мобильный
  // String _formatWorkPhoneToMobil(String phone) {
  //   final digits = phone.replaceAll(RegExp(r'\D'), '');

  //   if (digits.length != 6) return phone;

  //   //96-03-27
  //   //+7771956 0327

  //   return '+7771956 '
  //       '${digits.substring(2, 4)} '
  //       '${digits.substring(4, 6)}';
  // }

  Future<void> _importVcf() async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['vcf'],
    );

    if (file == null || file.path == null) {
      return;
    }

    try {
      final content = await File(file.path!).readAsString();
      final normalizedContent = content.replaceAll(RegExp(r'=\r?\n'), '');
      final service = VcfImportService();
      final contacts = service.readContacts(normalizedContent);

      if (!mounted) return;

      if (contacts.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Контакты в файле не найдены')),
        );
        return;
      }
      setState(() {
        _vcfContacts = contacts;
        _vcfCurrentIndex = 0;
      });

      _applyVcfContact(contacts.first);
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Ошибка импорта VCF: $error')));
    }
  }

  void _assignVcfPhones() {
    _phoneMobileWorkController.clear();
    _phoneMobilePersonal1Controller.clear();
    _phoneMobilePersonal2Controller.clear();
    _phoneWork1Controller.clear();
    _phoneWork2Controller.clear();
    _phoneWork3Controller.clear();
    _phoneShopController.clear();

    final workPhones = <String>[];

    //final assigned = <String>{};

    for (final phone in _vcfPhones) {
      final number = phone.number;
      final digits = number.replaceAll(RegExp(r'\D'), '');
      final types = phone.types;

      if (digits.length > 8) {
        if (types.contains('work')) {
          if (_phoneMobileWorkController.text.isEmpty) {
            _phoneMobileWorkController.text = number;
          }
        } else if (types.contains('home')) {
          if (_phoneMobilePersonal1Controller.text.isEmpty) {
            _phoneMobilePersonal1Controller.text = number;
          }
        } else if (types.contains('cell')) {
          if (_phoneMobilePersonal2Controller.text.isEmpty) {
            _phoneMobilePersonal2Controller.text = number;
          }
        }
      } else if (digits.length <= 3) {
        if (_phoneShopController.text.isEmpty) {
          _phoneShopController.text = number;
        }
      } else if (digits.length <= 9) {
        workPhones.add(number);
      }
    }

    if (workPhones.isNotEmpty) {
      _phoneWork1Controller.text = _formatWorkPhone(workPhones[0]);
    }
    if (workPhones.length > 1) {
      _phoneWork2Controller.text = _formatWorkPhone(workPhones[1]);
    }
    if (workPhones.length > 2) {
      _phoneWork3Controller.text = _formatWorkPhone(workPhones[2]);
    }
  }

  void _applyVcfContact(VcfContactData contact) {
    _vcfPhones = List<VcfPhoneData>.from(contact.phones);
    _assignVcfPhones();

    _nameController.text = contact.name;
    _shopController.text = contact.shop;
    _positionController.text = contact.position;
    _streetController.text = contact.street;

    _houseController.clear();
    _apartmentController.clear();

    final postalCode = contact.postalCode;

    setState(() {
      _birthday = contact.birthday;

      if (_cities.any((city) => city.postalCode == postalCode)) {
        _cityPostalCode = postalCode;
      } else if (_cities.any((city) => city.postalCode == '101400')) {
        _cityPostalCode = '101400';
      } else if (_cities.isNotEmpty) {
        _cityPostalCode = _cities.first.postalCode;
      }
    });
  }

  //Выбор телефона из списка
  Future<void> _selectVcfPhone(TextEditingController controller) async {
    final controllers = [
      _phoneMobileWorkController,
      _phoneMobilePersonal1Controller,
      _phoneMobilePersonal2Controller,
      _phoneWork1Controller,
      _phoneWork2Controller,
      _phoneWork3Controller,
      _phoneShopController,
    ];

    final assignedNumbers = controllers
        .map((item) => item.text.replaceAll(RegExp(r'\D'), ''))
        .where((number) => number.isNotEmpty)
        .toSet();

    final availablePhones = _vcfPhones.where((phone) {
      final number = phone.number.replaceAll(RegExp(r'\D'), "");
      return number.isNotEmpty && !assignedNumbers.contains(number);
    }).toList();

    if (availablePhones.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Свободных номеров нет')));
      return;
    }

    final selectedPhone = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Выбор номера'),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView(
              shrinkWrap: true,
              children: availablePhones.map((phone) {
                return ListTile(
                  title: Text(phone.number),
                  subtitle: Text(phone.types.join(', ')),
                  onTap: () {
                    Navigator.pop(dialogContext, phone.number);
                  },
                );
              }).toList(),
            ),
          ),
        );
      },
    );
    if (selectedPhone != null && mounted) {
      controller.text = selectedPhone;
    }
  }

  @override
  void initState() {
    super.initState();
    _loadCities();

    final worker = widget.worker;
    final initialData = widget.initialData;

    if (worker != null) {
      _nameController.text = worker.name;
      _shopController.text = worker.shop;
      _positionController.text = worker.position;
      _streetController.text = worker.street;
      _houseController.text = worker.house;
      _apartmentController.text = worker.apartment;

      _birthday = widget.worker!.birthday;
      _brigade = widget.worker!.brigade;
      _grafic7 = widget.worker!.grafic7;
      _working = widget.worker!.working;

      _phoneMobileWorkController.text = widget.worker!.phoneMobileWork;
      _phoneMobilePersonal1Controller.text =
          widget.worker!.phoneMobilePersonal1;
      _phoneMobilePersonal2Controller.text =
          widget.worker!.phoneMobilePersonal2;

      _phoneWork1Controller.text = widget.worker!.phoneWork1;
      _phoneWork2Controller.text = widget.worker!.phoneWork2;
      _phoneWork3Controller.text = widget.worker!.phoneWork3;

      _phoneShopController.text = widget.worker!.phoneShop;
    } else if (initialData != null) {
      _nameController.text = initialData.name;
      _shopController.text = initialData.shop;
      _positionController.text = initialData.position;
      _streetController.text = initialData.street;

      _brigade = initialData.brigade;
      _grafic7 = initialData.grafic7;

      _birthday = initialData.birthday;

      _vcfPhones = List<VcfPhoneData>.from(initialData.phones);
      _assignVcfPhones();
    }
  }

  Future<void> _loadCities() async {
    final cities = await _cityStorage.loadCities();

    if (!mounted) return;

    setState(() {
      _cities = cities;

      //final worker = widget.worker;
      final savedPostalCode =
          widget.worker?.cityPostalCode ??
          widget.initialData?.postalCode ??
          '101400';

      if (cities.any((city) => city.postalCode == savedPostalCode)) {
        _cityPostalCode = savedPostalCode;
      } else if (cities.any((city) => city.postalCode == '101400')) {
        _cityPostalCode = '101400';
      } else if (cities.isNotEmpty) {
        _cityPostalCode = cities.first.postalCode;
      }
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    _shopController.dispose();
    _positionController.dispose();
    _streetController.dispose();
    _houseController.dispose();
    _apartmentController.dispose();
    _phoneMobileWorkController.dispose();
    _phoneMobilePersonal1Controller.dispose();
    _phoneMobilePersonal2Controller.dispose();
    _phoneWork1Controller.dispose();
    _phoneWork2Controller.dispose();
    _phoneWork3Controller.dispose();
    _phoneShopController.dispose();

    super.dispose();
  }

  String? _validateMobilePhone(String? value) {
    final phone = value?.trim() ?? "";

    if (phone.isEmpty) return null;

    final digits = phone.replaceAll(' ', '');

    if (!RegExp(r'^[+]7[0-9]{10}$').hasMatch(digits)) {
      return 'Формат: +7 XXX XXX XX XX';
    }

    return null;
  }

  String? _validateWorkPhone(String? value) {
    final phone = value?.trim() ?? "";

    if (phone.isEmpty) return null;

    final digits = phone.replaceAll(' ', '');

    //96-03-27
    //+7771956 0327

    if ((!RegExp(r'^96[0-9]{4}$').hasMatch(digits)) &&
        (!RegExp(r'^[+]7771956[0-9]{4}$').hasMatch(digits))) {
      return 'Формат: 96 XX XX или +7771956 ХХ ХХ';
    }

    return null;
  }

  String? _validateShopPhone(String? value) {
    final phone = value?.trim() ?? "";

    if (phone.isEmpty) return null;

    if (!RegExp(r'^[0-9]{3}$').hasMatch(phone)) {
      return 'Формат: XXX';
    }

    return null;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.worker == null ? 'Новый работник' : 'Редактирование работника',
        ),
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (widget.worker == null) ...[
                OutlinedButton.icon(
                  onPressed: _importVcf,
                  icon: const Icon(Icons.contact_page),
                  label: const Text('Импорт из VCF'),
                ),
                const SizedBox(height: 16),
              ],
              TextFormField(
                controller: _nameController,
                decoration: const InputDecoration(
                  labelText: 'ФИО',
                  border: OutlineInputBorder(),
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Введите ФИО';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _shopController,
                decoration: const InputDecoration(
                  labelText: 'Цех',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _positionController,
                decoration: const InputDecoration(
                  labelText: 'Должность',
                  border: OutlineInputBorder(),
                ),
              ),

              //-----------------------------------------------------------------------------
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue:
                    _cities.any((city) => city.postalCode == _cityPostalCode)
                    ? _cityPostalCode
                    : null,
                decoration: const InputDecoration(
                  labelText: 'Город',
                  border: OutlineInputBorder(),
                ),
                items: _cities.map((city) {
                  return DropdownMenuItem<String>(
                    value: city.postalCode,
                    child: Text('${city.name} (${city.postalCode})'),
                  );
                }).toList(),
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'Выберите город';
                  }
                  return null;
                },
                onChanged: (value) {
                  if (value != null) {
                    setState(() {
                      _cityPostalCode = value;
                    });
                  }
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _streetController,
                decoration: const InputDecoration(
                  labelText: 'Улица (необязательно)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _houseController,
                decoration: const InputDecoration(
                  labelText: 'Дом (необязательно)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _apartmentController,
                decoration: const InputDecoration(
                  labelText: 'Квартира (необязательно)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              //----------------------------------------------------------------------

              ListTile(
                title: const Text('Дата рождения'),
                subtitle: Text(
                  '${_birthday.day.toString().padLeft(2, '0')}.'
                  '${_birthday.month.toString().padLeft(2, '0')}.'
                  '${_birthday.year}',
                ),
                trailing: const Icon(Icons.calendar_month),
                onTap: () async {
                  final selectedDate = await showDatePicker(
                    context: context,
                    initialDate: _birthday,
                    firstDate: DateTime(1900),
                    lastDate: DateTime.now(),
                  );
                  if (selectedDate != null && mounted) {
                    setState(() {
                      _birthday = selectedDate;
                    });
                  }
                },
              ),

              DropdownButtonFormField(
                initialValue: _brigade,
                decoration: const InputDecoration(
                  labelText: 'Бригада',
                  border: OutlineInputBorder(),
                ),
                items: List.generate(5, (index) {
                  final brigade = index + 1;
                  return DropdownMenuItem<int>(
                    value: brigade,
                    child: Text('Бригада $brigade'),
                  );
                }),
                onChanged: (value) {
                  if (value != null) {
                    setState(() {
                      _brigade = value;
                    });
                  }
                },
              ),

              if (_brigade == 5) ...[
                const SizedBox(height: 16),
                DropdownButtonFormField<int>(
                  initialValue: _grafic7,
                  decoration: const InputDecoration(
                    labelText: 'График работы',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 0,
                      child: Text('Понедельник-пятница'),
                    ),
                    DropdownMenuItem(
                      value: 1,
                      child: Text('7-й график -- вторник-суббота'),
                    ),
                    DropdownMenuItem(
                      value: 2,
                      child: Text('7-й график -- воскреснье-пятница'),
                    ),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      setState(() {
                        _grafic7 = value;
                      });
                    }
                  },
                ),
              ],

              SwitchListTile(
                title: const Text('Работает'),
                value: _working,
                onChanged: (value) {
                  setState(() {
                    _working = value;
                  });
                },
              ),

              TextFormField(
                controller: _phoneMobileWorkController,
                decoration: InputDecoration(
                  labelText: 'Рабочий мобильный номер',
                  border: OutlineInputBorder(),
                  suffixIcon: IconButton(
                    onPressed: () =>
                        _selectVcfPhone(_phoneMobileWorkController),
                    icon: const Icon(Icons.contact_phone),
                  ),
                ),

                keyboardType: TextInputType.phone,
                //inputFormatters: [MobilePhoneFormatter()],
                validator: _validateMobilePhone,
              ),
              const SizedBox(height: 12),

              TextFormField(
                controller: _phoneMobilePersonal1Controller,
                decoration: InputDecoration(
                  labelText: 'Личный мобильный номер №1',
                  border: OutlineInputBorder(),
                  suffixIcon: IconButton(
                    onPressed: () =>
                        _selectVcfPhone(_phoneMobilePersonal1Controller),
                    icon: const Icon(Icons.contact_phone),
                  ),
                ),
                keyboardType: TextInputType.phone,
                //inputFormatters: [MobilePhoneFormatter()],
                validator: _validateMobilePhone,
              ),
              const SizedBox(height: 12),

              TextFormField(
                controller: _phoneMobilePersonal2Controller,
                decoration: InputDecoration(
                  labelText: 'Личный мобильный номер №2',
                  border: OutlineInputBorder(),
                  suffixIcon: IconButton(
                    onPressed: () =>
                        _selectVcfPhone(_phoneMobilePersonal2Controller),
                    icon: const Icon(Icons.contact_phone),
                  ),
                ),
                keyboardType: TextInputType.phone,
                //inputFormatters: [MobilePhoneFormatter()],
                validator: _validateMobilePhone,
              ),
              const SizedBox(height: 12),
              //-------------------------------------------------------

              TextFormField(
                controller: _phoneWork1Controller,
                decoration: InputDecoration(
                  labelText: 'Рабочий телефон № 1',
                  border: OutlineInputBorder(),
                  suffixIcon: IconButton(
                    onPressed: () => _selectVcfPhone(_phoneWork1Controller),
                    icon: const Icon(Icons.contact_phone),
                  ),
                ),
                keyboardType: TextInputType.phone,
                inputFormatters: [WorkPhoneFormatter()],
                validator: _validateWorkPhone,
              ),
              const SizedBox(height: 12),

              TextFormField(
                controller: _phoneWork2Controller,
                decoration: InputDecoration(
                  labelText: 'Рабочий телефон № 2',
                  border: OutlineInputBorder(),
                  suffixIcon: IconButton(
                    onPressed: () => _selectVcfPhone(_phoneWork2Controller),
                    icon: const Icon(Icons.contact_phone),
                  ),
                ),
                keyboardType: TextInputType.phone,
                //inputFormatters: [WorkPhoneFormatter()],
                validator: _validateWorkPhone,
              ),
              const SizedBox(height: 12),

              TextFormField(
                controller: _phoneWork3Controller,
                decoration: InputDecoration(
                  labelText: 'Рабочий телефон № 3',
                  border: OutlineInputBorder(),
                  suffixIcon: IconButton(
                    onPressed: () => _selectVcfPhone(_phoneWork3Controller),
                    icon: const Icon(Icons.contact_phone),
                  ),
                ),
                keyboardType: TextInputType.phone,
                //inputFormatters: [WorkPhoneFormatter()],
                validator: _validateWorkPhone,
              ),

              //------------------------------------------------------------------
              const SizedBox(height: 12),
              TextFormField(
                controller: _phoneShopController,
                decoration: InputDecoration(
                  labelText: 'Диспетческий телефон',
                  border: OutlineInputBorder(),
                  suffixIcon: IconButton(
                    onPressed: () => _selectVcfPhone(_phoneShopController),
                    icon: const Icon(Icons.contact_phone),
                  ),
                ),
                keyboardType: TextInputType.phone,
                validator: _validateShopPhone,
              ),
              const SizedBox(height: 12),

              const SizedBox(height: 16),

              //------------------------------------------
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: () async {
                  if (_formKey.currentState!.validate()) {
                    // Сохранение.
                    final oldWorker = widget.worker;

                    if (oldWorker == null) {
                      final newWorker = Worker(
                        id: 'W${DateTime.now().microsecondsSinceEpoch}',
                        name: _nameController.text.trim(),
                        birthday: _birthday,
                        shop: _shopController.text.trim(),
                        position: _positionController.text.trim(),
                        cityPostalCode: _cityPostalCode,
                        street: _streetController.text.trim(),
                        house: _houseController.text.trim(),
                        apartment: _apartmentController.text.trim(),
                        brigade: _brigade,
                        grafic7: _brigade == 5 ? _grafic7 : 0,
                        working: _working,
                        phoneMobileWork: _phoneMobileWorkController.text.trim(),
                        phoneMobilePersonal1: _phoneMobilePersonal1Controller
                            .text
                            .trim(),
                        phoneMobilePersonal2: _phoneMobilePersonal2Controller
                            .text
                            .trim(),
                        phoneWork1: _phoneWork1Controller.text.trim(),
                        phoneWork2: _phoneWork2Controller.text.trim(),
                        phoneWork3: _phoneWork3Controller.text.trim(),
                        phoneShop: _phoneShopController.text.trim(),
                      );

                      //final navigator = Navigator.of(context);

                      await widget.onSave(newWorker);

                      if (!mounted) return;

                      //ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Добавление нового работника подключим далее'),),);
                      //navigator.pop(newWorker);
                      if (_vcfCurrentIndex + 1 < _vcfContacts.length) {
                        setState(() {
                          _vcfCurrentIndex++;
                        });
                        _applyVcfContact(_vcfContacts[_vcfCurrentIndex]);
                        return;
                      }

                      Navigator.of(this.context).pop(newWorker);
                      return;
                    }

                    final updatedWorker = Worker(
                      id: oldWorker.id,
                      name: _nameController.text.trim(),
                      birthday: _birthday,
                      shop: _shopController.text.trim(),
                      position: _positionController.text.trim(),
                      cityPostalCode: _cityPostalCode,
                      street: _streetController.text.trim(),
                      house: _houseController.text.trim(),
                      apartment: _apartmentController.text.trim(),
                      brigade: _brigade,
                      grafic7: _brigade == 5 ? _grafic7 : 0,
                      working: _working,
                      phoneMobileWork: _phoneMobileWorkController.text.trim(),
                      phoneMobilePersonal1: _phoneMobilePersonal1Controller.text
                          .trim(),
                      phoneMobilePersonal2: _phoneMobilePersonal2Controller.text
                          .trim(),
                      phoneWork1: _phoneWork1Controller.text.trim(),
                      phoneWork2: _phoneWork2Controller.text.trim(),
                      phoneWork3: _phoneWork3Controller.text.trim(),
                      phoneShop: _phoneShopController.text.trim(),
                    );

                    await widget.onSave(updatedWorker);

                    if (!mounted) return;

                    Navigator.of(this.context).pop(updatedWorker);
                  }
                },
                icon: const Icon(Icons.save),
                label: const Text('Сохранить'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
