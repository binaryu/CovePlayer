import 'package:flutter_secure_storage/flutter_secure_storage.dart';

const coveSecureStorage = FlutterSecureStorage(
  aOptions: AndroidOptions(resetOnError: false, migrateWithBackup: true),
);
