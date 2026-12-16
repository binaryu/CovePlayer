part of 'app_preferences.dart';

const _ignoreInvalidCertificatesKey = 'ignore_invalid_certificates';

extension AppPreferencesNetworkSecurity on AppPreferences {
  bool get ignoreInvalidCertificates => _ignoreInvalidCertificates;

  Future<void> setIgnoreInvalidCertificates(bool value) async {
    if (_ignoreInvalidCertificates == value) return;
    _ignoreInvalidCertificates = value;
    notifyListeners();
    await _storage.write(key: _ignoreInvalidCertificatesKey, value: '$value');
  }
}
