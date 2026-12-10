import 'package:flutter_contacts/flutter_contacts.dart';

import 'cl_worker.dart';

class ContactExportService {
  static Name parseName(String fullName) {
    final parts = fullName.trim().split(RegExp(r'\s+'));

    return Name(
      last: parts.isNotEmpty && parts[0].isNotEmpty ? parts[0] : null,
      first: parts.length > 1 ? parts[1] : null,
      middle: parts.length > 2 ? parts.sublist(2).join(' ') : null,
    );
  }

  static Future<Contact?> findContact(String fullName) async {
    final contacts = await FlutterContacts.getAll(
      properties: ContactProperties.all,
      filter: ContactFilter.name(fullName),
    );

    final normalizedName = fullName.trim().toLowerCase();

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
}
