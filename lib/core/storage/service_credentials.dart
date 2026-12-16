import 'dart:convert';

import 'cove_secure_storage.dart';

class ServiceCredentials {
  ServiceCredentials(this.service);

  final String service;
  String get _key => '${service}_custom_application';
  String _id = '';
  String _secret = '';
  bool _active = false;

  bool get saved => _id.isNotEmpty;
  bool get active => _active;
  String get id => _id;
  String get secret => _secret;

  Future<void> load() async {
    final raw = await coveSecureStorage.read(key: _key);
    if (raw == null) return;
    final data = jsonDecode(raw) as Map<String, dynamic>;
    _id = data['id'] as String;
    _secret = data['secret'] as String;
    _active = data['active'] as bool;
  }

  Future<void> save(String id, String secret, bool active) async {
    if (id.isEmpty) {
      await coveSecureStorage.delete(key: _key);
    } else {
      await coveSecureStorage.write(
        key: _key,
        value: jsonEncode({'id': id, 'secret': secret, 'active': active}),
      );
    }
    _id = id;
    _secret = secret;
    _active = active && saved;
  }
}
