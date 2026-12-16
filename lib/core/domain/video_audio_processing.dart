enum VideoAudioMode { original, dialogue, night }

extension VideoAudioModeLabel on VideoAudioMode {
  String get label => switch (this) {
    VideoAudioMode.original => '原始',
    VideoAudioMode.dialogue => '人声清晰',
    VideoAudioMode.night => '夜间动态压缩',
  };
}
