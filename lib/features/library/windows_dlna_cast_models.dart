class WindowsDlnaDevice {
  const WindowsDlnaDevice({
    required this.id,
    required this.name,
    required this.location,
    required this.controlUri,
    this.renderingControlUri,
    this.renderingControlServiceType,
  });

  final String id;
  final String name;
  final Uri location;
  final Uri controlUri;
  final Uri? renderingControlUri;
  final String? renderingControlServiceType;

  bool get supportsVolume => renderingControlUri != null;
}

class DlnaPlaybackStatus {
  const DlnaPlaybackStatus({
    this.position,
    this.duration,
    this.playing,
    this.volume,
  });

  final Duration? position;
  final Duration? duration;
  final bool? playing;
  final int? volume;
}
