//import 'package:flutter/widgets.dart';
import 'package:flutter_contacts/flutter_contacts.dart';

import 'cl_worker.dart';
import 'cl_city.dart';

class ContactExportService {
  static Name parseName(String fullName) {
    final parts = fullName.trim().split(RegExp(r'\s+'));

    return Name(
      last: parts.isNotEmpty && parts[0].isNotEmpty ? parts[0] : null,
      first: parts.length > 1 ? parts[1] : null,
      middle: parts.length > 2 ? parts.sublist(2).join(' ') : null,
    );
  }

  /* 
  static Future<Contact?> findContact(String fullName) async {
    final contacts = await FlutterContacts.getAll(
      properties: ContactProperties.all,
      filter: ContactFilter.name(fullName),
    );

    final normalizedName = fullName
        .trim()
        .replaceAll(RegExp(r'\s+'), ' ')
        .toLowerCase();

    for (final contact in contacts) {
      final contactName = (contact.displayName ?? '')
          .trim()
          .replaceAll(RegExp(r'\s+'), ' ')
          .toLowerCase();
      if (contactName == normalizedName) {
        return contact;
      }
    }

    return null;
  }
 */
  static List<Phone> _buildPhones(Worker worker) {
    final phones = <Phone>[];

    void addPhone(String number, PhoneLabel label) {
      final value = number.trim();

      if (value.isNotEmpty) {
        phones.add(Phone(number: value, label: Label(label)));
      }
    }

    addPhone(worker.phoneMobileWork, PhoneLabel.mobile);
    addPhone(worker.phoneMobilePersonal1, PhoneLabel.mobile);
    addPhone(worker.phoneMobilePersonal2, PhoneLabel.mobile);

    addPhone(worker.phoneWork1, PhoneLabel.work);
    addPhone(worker.phoneWork2, PhoneLabel.work);
    addPhone(worker.phoneWork3, PhoneLabel.work);
    addPhone(worker.phoneShop, PhoneLabel.work);

    return phones;
  }

  static Address _buildAddress(Worker worker, City? city) {
    final streetParts = <String>[
      if (worker.street.trim().isNotEmpty) worker.street.trim(),
      if (worker.house.trim().isNotEmpty) 'дом ${worker.house.trim()}',
      if (worker.apartment.trim().isNotEmpty) 'кв. ${worker.apartment.trim()}',
    ];

    return Address(
      city: city?.name ?? '',
      postalCode: worker.cityPostalCode,
      street: streetParts.join(', '),
    );
  }

  static List<Organization> _buildOrganizations(Worker worker) {
    if (worker.shop.trim().isEmpty && worker.position.trim().isEmpty) {
      return [];
    }

    return [
      Organization(name: worker.shop.trim(), jobTitle: worker.position.trim()),
    ];
  }

  static List<Event> _buildEvents(Worker worker) {
    return [
      Event(
        year: worker.birthday.year,
        month: worker.birthday.month,
        day: worker.birthday.day,
        label: Label(EventLabel.birthday),
      ),
    ];
  }

  static List<Note> _buildNotes(Worker worker) {
    final lines = <String>['Бригада: ${worker.brigade}'];

    if (worker.grafic7 > 0) {
      lines.add('График: ${worker.grafic7}');
    }

    return [Note(note: lines.join('\n'))];
  }

  static Contact _buildContact(Worker worker, List<City> cities) {
    final city = cities
        .where((item) => item.postalCode == worker.cityPostalCode)
        .firstOrNull;

    final streetParts = <String>[
      if (worker.street.trim().isNotEmpty) worker.street.trim(),
      if (worker.house.trim().isNotEmpty) 'дом ${worker.house.trim()}',
      if (worker.apartment.trim().isNotEmpty) 'кв. ${worker.apartment.trim()}',
    ];

    final hasAddress =
        city != null ||
        worker.cityPostalCode.trim().isNotEmpty ||
        streetParts.isNotEmpty;

    return Contact(
      name: parseName(worker.name),
      phones: _buildPhones(worker),
      addresses: hasAddress ? [_buildAddress(worker, city)] : [],
      organizations: _buildOrganizations(worker),
      events: _buildEvents(worker),
      notes: _buildNotes(worker),
    );
  }

  static Future<String> createContact(Worker worker, List<City> cities) async {
    final contact = _buildContact(worker, cities);
    return await FlutterContacts.create(contact);
  }

  /*   
  static Future<void> renameOldContact(Contact contact) async {
    final oldName = contact.name;

    if (oldName == null) {
      return;
    }

    final updateName = oldName.copyWith(last: '-${oldName.last ?? ''}');

    await FlutterContacts.update(contact.copyWith(name: updateName));
  }
 
  static Future<int> exportWorkers( List<Worker> workers, List<City> cities) async {
    var exported =0;
    
    for (final worker in workers){
      final oldContact = await findContact(worker.name);

      if(oldContact != null){
        await renameOldContact(oldContact);
      }

      await createContact(worker, cities);
      exported++;
    }

    return exported;
  }
  
  */

  static String buildVCard(Worker worker, List<City> cities) {
    final contact = _buildContact(worker, cities);

    final markedContact = contact.copyWith(
      name: parseName('${worker.name} [SRB]'),
    );

    return FlutterContacts.vCard.export(
      markedContact,
      version: VCardVersion.v3,
    );
  }
}
