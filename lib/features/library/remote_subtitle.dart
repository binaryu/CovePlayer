class RemoteSubtitleResult {
  const RemoteSubtitleResult({
    required this.id,
    required this.name,
    this.providerName,
    this.format,
    this.author,
    this.comment,
    this.rating,
    this.downloadCount,
    this.frameRate,
    this.isHashMatch = false,
    this.isForced = false,
    this.isHearingImpaired = false,
    this.isAiTranslated = false,
  });

  factory RemoteSubtitleResult.fromJson(Map<String, dynamic> json) =>
      RemoteSubtitleResult(
        id: (json['Id'] as String? ?? '').trim(),
        name: _text(json['Name']) ?? _text(json['DisplayTitle']) ?? '在线字幕',
        providerName: _text(json['ProviderName']),
        format: _text(json['Format']),
        author: _text(json['Author']),
        comment: _text(json['Comment']),
        rating: (json['CommunityRating'] as num?)?.toDouble(),
        downloadCount: (json['DownloadCount'] as num?)?.toInt(),
        frameRate: (json['FrameRate'] as num?)?.toDouble(),
        isHashMatch: json['IsHashMatch'] == true,
        isForced: json['IsForced'] == true,
        isHearingImpaired:
            json['IsHearingImpaired'] == true ||
            json['IsHearingImpairedText'] == true,
        isAiTranslated:
            json['IsAiTranslated'] == true || json['AiTranslated'] == true,
      );

  final String id;
  final String name;
  final String? providerName;
  final String? format;
  final String? author;
  final String? comment;
  final double? rating;
  final int? downloadCount;
  final double? frameRate;
  final bool isHashMatch;
  final bool isForced;
  final bool isHearingImpaired;
  final bool isAiTranslated;

  bool get isValid => id.isNotEmpty;

  String get detail {
    final values = <String>[
      ?providerName,
      if (format case final format?) format.toUpperCase(),
      if (isHashMatch) '哈希匹配',
      if (isForced) '强制字幕',
      if (isHearingImpaired) 'SDH',
      if (isAiTranslated) 'AI 翻译',
      if (rating != null) '评分 ${rating!.toStringAsFixed(1)}',
      if (downloadCount != null) '下载 $downloadCount',
      if (frameRate != null) '${frameRate!.toStringAsFixed(3)} fps',
    ];
    return values.join(' · ');
  }
}

String? _text(Object? value) {
  final text = value is String ? value.trim() : '';
  return text.isEmpty ? null : text;
}
