import 'package:flutter_contacts/flutter_contacts.dart';

class ContactPermissionService {
  static Future<bool> request() async {
    final status = await FlutterContacts.permissions.request(
      PermissionType.readWrite,
    );
    return status == PermissionStatus.granted;
  }
}
