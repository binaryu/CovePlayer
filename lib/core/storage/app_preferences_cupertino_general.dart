part of 'app_preferences.dart';

extension AppPreferencesCupertinoGeneral on AppPreferences {
  bool get cupertinoLandscapeMenuBottom => _cupertinoLandscapeMenuBottom;
  CupertinoGlassStyle get cupertinoGlassStyle => _cupertinoGlassStyle;
  CupertinoGlassIntensity get cupertinoGlassIntensity => _cupertinoGlassIntensity;
  bool get hasCupertinoGlassStylePreference =>
      _hasCupertinoGlassStylePreference;
  CupertinoDetailTransition get cupertinoDetailTransition =>
      _cupertinoDetailTransition;
  CupertinoBottomBarBehavior get cupertinoBottomBarBehavior =>
      _cupertinoBottomBarBehavior;
  CupertinoBackgroundStyle get cupertinoBackgroundStyle =>
      _cupertinoBackgroundStyle;
  String get cupertinoFontPath => _cupertinoFontPath;
  String get cupertinoFontName => _cupertinoFontName;
  String get cupertinoLauncherIcon => _cupertinoLauncherIcon;
  bool get impellerEnabled => _impellerEnabled;
  bool get mediaHttp2Enabled => _mediaHttp2Enabled;

  Future<void> setCupertinoLandscapeMenuBottom(bool value) =>
      _saveCupertinoGeneral(
        AppPreferences._cupertinoLandscapeMenuBottomKey,
        '$value',
        () => _cupertinoLandscapeMenuBottom = value,
      );
  Future<void> setCupertinoGlassStyle(CupertinoGlassStyle value) =>
      _saveCupertinoGeneral(
        AppPreferences._cupertinoGlassStyleKey,
        value.name,
        () {
          _cupertinoGlassStyle = value;
          _hasCupertinoGlassStylePreference = true;
        },
      );
  Future<void> setCupertinoGlassIntensity(CupertinoGlassIntensity value) =>
      _saveCupertinoGeneral(
        AppPreferences._cupertinoGlassIntensityKey,
        value.name,
        () => _cupertinoGlassIntensity = value,
      );
  Future<void> setCupertinoDetailTransition(CupertinoDetailTransition value) =>
      _saveCupertinoGeneral(
        AppPreferences._cupertinoDetailTransitionKey,
        value.name,
        () => _cupertinoDetailTransition = value,
      );
  Future<void> setCupertinoBottomBarBehavior(
    CupertinoBottomBarBehavior value,
  ) => _saveCupertinoGeneral(
    AppPreferences._cupertinoBottomBarBehaviorKey,
    value.name,
    () => _cupertinoBottomBarBehavior = value,
  );
  Future<void> setCupertinoBackgroundStyle(CupertinoBackgroundStyle value) =>
      _saveCupertinoGeneral(
        AppPreferences._cupertinoBackgroundStyleKey,
        value.name,
        () => _cupertinoBackgroundStyle = value,
      );
  Future<void> setCupertinoFont(String path, String name) async {
    try {
      await _storage.write(
        key: AppPreferences._cupertinoFontPathKey,
        value: path,
      );
      await _storage.write(
        key: AppPreferences._cupertinoFontNameKey,
        value: name,
      );
    } on Object {
      try {
        await _storage.write(
          key: AppPreferences._cupertinoFontPathKey,
          value: _cupertinoFontPath,
        );
        await _storage.write(
          key: AppPreferences._cupertinoFontNameKey,
          value: _cupertinoFontName,
        );
      } on Object {
        throw StateError('字体设置保存及恢复失败，请检查设置');
      }
      rethrow;
    }
    _cupertinoFontPath = path;
    _cupertinoFontName = name;
    notifyListeners();
  }

  Future<void> setCupertinoLauncherIcon(String value) => _saveCupertinoGeneral(
    AppPreferences._cupertinoLauncherIconKey,
    value,
    () => _cupertinoLauncherIcon = value,
  );
  Future<void> setImpellerEnabled(bool value) => _saveCupertinoGeneral(
    AppPreferences._impellerEnabledKey,
    '$value',
    () => _impellerEnabled = value,
  );
  Future<void> setMediaHttp2Enabled(bool value) => _saveCupertinoGeneral(
    AppPreferences._mediaHttp2EnabledKey,
    '$value',
    () => _mediaHttp2Enabled = value,
  );

  Future<void> _saveCupertinoGeneral(
    String key,
    String value,
    void Function() apply,
  ) async {
    await _storage.write(key: key, value: value);
    apply();
    notifyListeners();
  }
}
