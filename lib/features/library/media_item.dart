import 'dart:convert';

import 'playback_media_source.dart';
import 'playback_media_source_sorter.dart';
import '../player/player_setting_models.dart';

class MediaItem {
  const MediaItem({
    required this.id,
    required this.name,
    required this.type,
    required this.isFolder,
    this.year,
    this.premiereDate,
    this.overview,
    this.runtimeTicks,
    this.resumeTicks,
    this.lastPlayedAt,
    this.seriesName,
    this.seriesId,
    this.seasonId,
    this.indexNumber,
    this.indexNumberEnd,
    this.parentIndexNumber,
    this.isFavorite = false,
    this.isPlayed = false,
    this.isMissing = false,
    this.isVirtual = false,
    this.canDownload,
    this.primaryImageTag,
    this.seriesPrimaryImageTag,
    this.backdropImageTag,
    this.parentBackdropItemId,
    this.parentBackdropImageTag,
    this.logoImageTag,
    this.collectionType,
    this.album,
    this.albumArtist,
    this.path,
    this.imageBaseUrl,
    this.primaryImageAspectRatio,
    this.genres = const [],
    this.rating,
    this.criticRating,
    this.officialRating,
    this.recursiveItemCount,
    this.unplayedItemCount,
    this.providerIds = const {},
    this.technicalTags = const [],
  });

  final String id;
  final String name;
  final String type;
  final bool isFolder;
  final int? year;
  final String? premiereDate;
  final String? overview;
  final int? runtimeTicks;
  final int? resumeTicks;
  final DateTime? lastPlayedAt;
  final String? seriesName;
  final String? seriesId;
  final String? seasonId;
  final int? indexNumber;
  final int? indexNumberEnd;
  final int? parentIndexNumber;
  final bool isFavorite;
  final bool isPlayed;
  final bool isMissing;
  final bool isVirtual;
  final bool? canDownload;
  final String? primaryImageTag;
  final String? seriesPrimaryImageTag;
  final String? backdropImageTag;
  final String? parentBackdropItemId;
  final String? parentBackdropImageTag;
  final String? logoImageTag;
  final String? collectionType;
  final String? album;
  final String? albumArtist;
  final String? path;

  /// The server-reported primary image ratio, used to choose a mobile Hero
  /// crop without turning every poster into an arbitrary cover crop.
  final double? primaryImageAspectRatio;
  final List<String> genres;
  final double? rating;
  final double? criticRating;
  final String? officialRating;
  final int? recursiveItemCount;
  final int? unplayedItemCount;
  final Map<String, String> providerIds;
  final List<String> technicalTags;

  String? get tmdbId => _providerId('Tmdb');
  String? get imdbId => _providerId('Imdb');
  String? get tvdbId => _providerId('Tvdb');

  String? _providerId(String name) {
    for (final entry in providerIds.entries) {
      if (entry.key.toLowerCase() == name.toLowerCase() &&
          entry.value.trim().isNotEmpty) {
        return entry.value.trim();
      }
    }
    return null;
  }

  /// The API base that returned this item. This is transient route metadata,
  /// so it is intentionally excluded from snapshots.
  final String? imageBaseUrl;

  bool get isMusicLibrary => collectionType == 'music';
  bool get isMusicAlbum => type == 'MusicAlbum';
  bool get isAudio => type == 'Audio';
  bool get isSeries => type == 'Series';
  bool get isSeason => type == 'Season';
  bool get isPlaylist => type == 'Playlist';
  bool get isBoxSet => type == 'BoxSet';

  /// A server-side container must never be sent to PlaybackInfo as though it
  /// were a media file. Keep this deliberately narrow until another item type
  /// has a verified playback contract.
  bool get isPlayable =>
      !isFolder &&
      !isMissing &&
      !isVirtual &&
      switch (type) {
        'Movie' || 'Episode' || 'Audio' || 'Video' || 'MusicVideo' => true,
        _ => false,
      };

  bool get hasResume {
    final position = resumeTicks ?? 0;
    final duration = runtimeTicks ?? 0;
    if (position <= 0) return false;
    if (duration <= 0) return true;
    final remainingTicks = duration - position;
    return remainingTicks > 900000000 && remainingTicks > duration * .05;
  }

  String get title =>
      seriesName == null || seriesName!.isEmpty ? name : '$seriesName · $name';

  Map<String, dynamic> toSnapshotJson() => {
    'id': id,
    'name': name,
    'type': type,
    'isFolder': isFolder,
    'year': year,
    'premiereDate': premiereDate,
    'overview': overview,
    'runtimeTicks': runtimeTicks,
    'resumeTicks': resumeTicks,
    'lastPlayedAt': ?lastPlayedAt?.toIso8601String(),
    'seriesName': seriesName,
    'seriesId': seriesId,
    'seasonId': seasonId,
    'indexNumber': indexNumber,
    if (indexNumberEnd != null) 'indexNumberEnd': indexNumberEnd,
    'parentIndexNumber': parentIndexNumber,
    'isFavorite': isFavorite,
    'isPlayed': isPlayed,
    'isMissing': isMissing,
    'isVirtual': isVirtual,
    'canDownload': ?canDownload,
    'primaryImageTag': primaryImageTag,
    'seriesPrimaryImageTag': seriesPrimaryImageTag,
    'backdropImageTag': backdropImageTag,
    'parentBackdropItemId': parentBackdropItemId,
    'parentBackdropImageTag': parentBackdropImageTag,
    'logoImageTag': logoImageTag,
    'collectionType': collectionType,
    'album': album,
    'albumArtist': albumArtist,
    'primaryImageAspectRatio': primaryImageAspectRatio,
    'genres': List<String>.of(genres),
    'rating': rating,
    'criticRating': criticRating,
    'officialRating': officialRating,
    'recursiveItemCount': recursiveItemCount,
    'unplayedItemCount': unplayedItemCount,
    'providerIds': Map<String, String>.of(providerIds),
    'technicalTags': List<String>.of(technicalTags),
  };

  factory MediaItem.fromSnapshotJson(Map<String, dynamic> json) => MediaItem(
    id: json['id'] as String,
    name: json['name'] as String? ?? '',
    type: json['type'] as String? ?? '',
    isFolder: json['isFolder'] as bool? ?? false,
    year: json['year'] as int?,
    premiereDate: json['premiereDate'] as String?,
    overview: json['overview'] as String?,
    runtimeTicks: json['runtimeTicks'] as int?,
    resumeTicks: json['resumeTicks'] as int?,
    lastPlayedAt: DateTime.tryParse(json['lastPlayedAt'] as String? ?? ''),
    seriesName: json['seriesName'] as String?,
    seriesId: json['seriesId'] as String?,
    seasonId: json['seasonId'] as String?,
    indexNumber: json['indexNumber'] as int?,
    indexNumberEnd: json['indexNumberEnd'] as int?,
    parentIndexNumber: json['parentIndexNumber'] as int?,
    isFavorite: json['isFavorite'] as bool? ?? false,
    isPlayed: json['isPlayed'] as bool? ?? false,
    isMissing: json['isMissing'] as bool? ?? false,
    isVirtual: json['isVirtual'] as bool? ?? false,
    canDownload: json['canDownload'] as bool?,
    primaryImageTag: json['primaryImageTag'] as String?,
    seriesPrimaryImageTag: json['seriesPrimaryImageTag'] as String?,
    backdropImageTag: json['backdropImageTag'] as String?,
    parentBackdropItemId: json['parentBackdropItemId'] as String?,
    parentBackdropImageTag: json['parentBackdropImageTag'] as String?,
    logoImageTag: json['logoImageTag'] as String?,
    collectionType: json['collectionType'] as String?,
    album: json['album'] as String?,
    albumArtist: json['albumArtist'] as String?,
    primaryImageAspectRatio: (json['primaryImageAspectRatio'] as num?)
        ?.toDouble(),
    genres: _stringValues(json['genres']),
    rating: (json['rating'] as num?)?.toDouble(),
    criticRating: (json['criticRating'] as num?)?.toDouble(),
    officialRating: json['officialRating'] as String?,
    recursiveItemCount: json['recursiveItemCount'] as int?,
    unplayedItemCount: json['unplayedItemCount'] as int?,
    providerIds: _stringMap(json['providerIds']),
    technicalTags: _stringValues(json['technicalTags']),
  );

  factory MediaItem.fromJson(
    Map<String, dynamic> json, {
    String? imageBaseUrl,
  }) {
    final userData = json['UserData'] as Map<String, dynamic>?;
    return MediaItem(
      id: json['Id'] as String,
      name: json['Name'] as String? ?? '',
      type: json['Type'] as String? ?? '',
      isFolder: json['IsFolder'] as bool? ?? false,
      year: json['ProductionYear'] as int?,
      premiereDate: json['PremiereDate'] as String?,
      overview: json['Overview'] as String?,
      runtimeTicks: json['RunTimeTicks'] as int?,
      resumeTicks: userData?['PlaybackPositionTicks'] as int?,
      lastPlayedAt: DateTime.tryParse(
        userData?['LastPlayedDate'] as String? ?? '',
      ),
      seriesName: json['SeriesName'] as String?,
      seriesId: _optionalString(json['SeriesId']),
      seasonId: _optionalString(json['SeasonId']),
      indexNumber: json['IndexNumber'] as int?,
      indexNumberEnd: json['IndexNumberEnd'] as int?,
      parentIndexNumber: json['ParentIndexNumber'] as int?,
      isFavorite: userData?['IsFavorite'] as bool? ?? false,
      isPlayed: userData?['Played'] == true || userData?['IsPlayed'] == true,
      isMissing: json['IsMissing'] as bool? ?? false,
      isVirtual: json['LocationType'] == 'Virtual',
      canDownload: json['CanDownload'] as bool?,
      primaryImageTag: json['ImageTags'] is Map<String, dynamic>
          ? (json['ImageTags'] as Map<String, dynamic>)['Primary'] as String?
          : null,
      seriesPrimaryImageTag: json['SeriesPrimaryImageTag'] as String?,
      backdropImageTag: (json['BackdropImageTags'] as List<dynamic>?)
          ?.whereType<String>()
          .firstOrNull,
      parentBackdropItemId: _optionalString(json['ParentBackdropItemId']),
      parentBackdropImageTag:
          (json['ParentBackdropImageTags'] as List<dynamic>?)
              ?.whereType<String>()
              .firstOrNull,
      logoImageTag: json['ImageTags'] is Map<String, dynamic>
          ? (json['ImageTags'] as Map<String, dynamic>)['Logo'] as String?
          : null,
      collectionType: json['CollectionType'] as String?,
      album: json['Album'] as String?,
      albumArtist: json['AlbumArtist'] as String?,
      path: json['Path'] as String?,
      imageBaseUrl: imageBaseUrl,
      primaryImageAspectRatio: (json['PrimaryImageAspectRatio'] as num?)
          ?.toDouble(),
      genres: _stringValues(json['Genres']),
      rating: (json['CommunityRating'] as num?)?.toDouble(),
      criticRating: (json['CriticRating'] as num?)?.toDouble(),
      officialRating: json['OfficialRating'] as String?,
      recursiveItemCount: (json['RecursiveItemCount'] as num?)?.toInt(),
      unplayedItemCount: (userData?['UnplayedItemCount'] as num?)?.toInt(),
      providerIds: _stringMap(json['ProviderIds']),
      technicalTags: _mediaTechnicalTags(json),
    );
  }
}

List<String> _mediaTechnicalTags(Map<String, dynamic> json) {
  final source = (json['MediaSources'] as List<dynamic>?)
      ?.whereType<Map<String, dynamic>>()
      .firstOrNull;
  final streams =
      (source?['MediaStreams'] ?? json['MediaStreams']) as List<dynamic>?;
  final video = streams
      ?.whereType<Map<String, dynamic>>()
      .where((stream) => stream['Type'] == 'Video')
      .firstOrNull;
  final audio = streams
      ?.whereType<Map<String, dynamic>>()
      .where((stream) => stream['Type'] == 'Audio')
      .firstOrNull;
  final width = (video?['Width'] as num?)?.toInt();
  final height = (video?['Height'] as num?)?.toInt();
  final resolution = width == null || height == null
      ? null
      : width >= 3800 || height >= 2100
      ? '4K'
      : height >= 1000
      ? '1080p'
      : height >= 700
      ? '720p'
      : '${width}x$height';
  final tags = <String>{
    ?resolution,
    if (video?['Codec'] case final String codec when codec.trim().isNotEmpty)
      codec.trim().toUpperCase(),
    if (video?['VideoRangeType'] case final String range
        when range.trim().isNotEmpty)
      range.trim().toUpperCase(),
    if (audio?['Codec'] case final String codec when codec.trim().isNotEmpty)
      codec.trim().toUpperCase(),
  };
  return List.unmodifiable(tags.take(4));
}

class MediaItemPage {
  const MediaItemPage({required this.items, required this.total});

  final List<MediaItem> items;
  final int total;

  Map<String, dynamic> toSnapshotJson() => {
    'items': items.map((item) => item.toSnapshotJson()).toList(),
    'total': total,
  };

  factory MediaItemPage.fromSnapshotJson(Map<String, dynamic> json) {
    final values = json['items'] as List<dynamic>? ?? const [];
    return MediaItemPage(
      items: values
          .whereType<Map<String, dynamic>>()
          .map(MediaItem.fromSnapshotJson)
          .toList(),
      total: json['total'] as int? ?? values.length,
    );
  }

  factory MediaItemPage.fromJson(
    Map<String, dynamic> json, {
    String? imageBaseUrl,
  }) {
    final values = json['Items'] as List<dynamic>? ?? const [];
    return MediaItemPage(
      items: values
          .map(
            (value) => MediaItem.fromJson(
              value as Map<String, dynamic>,
              imageBaseUrl: imageBaseUrl,
            ),
          )
          .toList(),
      total: json['TotalRecordCount'] as int? ?? values.length,
    );
  }
}

class MediaDetail extends MediaItem {
  const MediaDetail({
    required super.id,
    required super.name,
    required super.type,
    required super.isFolder,
    super.year,
    super.premiereDate,
    super.overview,
    super.runtimeTicks,
    super.resumeTicks,
    super.lastPlayedAt,
    super.seriesName,
    super.seriesId,
    super.seasonId,
    super.indexNumber,
    super.indexNumberEnd,
    super.parentIndexNumber,
    super.isFavorite,
    super.isPlayed,
    super.isMissing,
    super.isVirtual,
    super.canDownload,
    super.primaryImageTag,
    super.seriesPrimaryImageTag,
    super.backdropImageTag,
    super.parentBackdropItemId,
    super.parentBackdropImageTag,
    super.logoImageTag,
    super.collectionType,
    super.album,
    super.albumArtist,
    super.path,
    super.imageBaseUrl,
    super.primaryImageAspectRatio,
    super.genres,
    super.rating,
    super.criticRating,
    super.officialRating,
    super.recursiveItemCount,
    super.unplayedItemCount,
    super.providerIds,
    this.externalUrls = const [],
    this.dateCreated,
    this.tagline,
    this.originalTitle,
    this.productionLocations = const [],
    this.studios = const [],
    this.people = const [],
    this.seasons = const [],
    this.children = const [],
    this.mediaVersions = const [],
  });

  final List<MediaExternalUrl> externalUrls;
  final DateTime? dateCreated;
  final String? tagline;
  final String? originalTitle;
  final List<String> productionLocations;
  final List<String> studios;
  final List<MediaPerson> people;
  final List<MediaItem> seasons;
  final List<MediaItem> children;
  final List<PlaybackMediaSource> mediaVersions;
  List<MediaItem> get playableChildren =>
      List.unmodifiable(children.where((item) => item.isPlayable));

  /// The episode that should anchor a series detail page. Prefer an unfinished
  /// episode, then fall back to the most recently watched one. The result is
  /// display navigation only and must never imply an automatic playback.
  MediaItem? get lastWatchedEpisode => lastWatchedEpisodeFor(children);

  static MediaItem? lastWatchedEpisodeFor(Iterable<MediaItem> items) {
    final episodes = items.where((item) => item.type == 'Episode').toList();
    if (episodes.isEmpty) return null;
    final resumable = episodes.where((item) => item.hasResume).toList();
    final candidates = resumable.isEmpty
        ? episodes.where((item) => item.lastPlayedAt != null).toList()
        : resumable;
    if (candidates.isEmpty) return null;
    candidates.sort(
      (left, right) =>
          (right.lastPlayedAt ?? DateTime.fromMillisecondsSinceEpoch(0))
              .compareTo(
                left.lastPlayedAt ?? DateTime.fromMillisecondsSinceEpoch(0),
              ),
    );
    return candidates.first;
  }

  MediaItem? get playableItem {
    // Box sets describe a collection rather than an ordered playback list.
    // Opening a contained item preserves its own detail and playback rules.
    if (isBoxSet) return null;
    if (isPlayable) return this;
    if (!isSeries && !isSeason && !isMusicAlbum && !isPlaylist) return null;
    final items = playableChildren;
    for (final item in items) {
      if (item.hasResume) return item;
    }
    return items.firstOrNull;
  }

  @override
  Map<String, dynamic> toSnapshotJson() => {
    'item': super.toSnapshotJson(),
    'externalUrls': externalUrls.map((url) => url.toSnapshotJson()).toList(),
    if (dateCreated != null) 'dateCreated': dateCreated!.toIso8601String(),
    'tagline': tagline,
    'originalTitle': originalTitle,
    'productionLocations': List<String>.of(productionLocations),
    'studios': List<String>.of(studios),
    'people': people.map((person) => person.toSnapshotJson()).toList(),
    'seasons': seasons.map((item) => item.toSnapshotJson()).toList(),
    'children': children.map((item) => item.toSnapshotJson()).toList(),
  };

  factory MediaDetail.fromSnapshotJson(Map<String, dynamic> json) {
    final item = MediaItem.fromSnapshotJson(
      Map<String, dynamic>.from(json['item'] as Map),
    );
    List<MediaItem> items(String key) =>
        (json[key] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(MediaItem.fromSnapshotJson)
            .toList(growable: false);
    return MediaDetail(
      id: item.id,
      name: item.name,
      type: item.type,
      isFolder: item.isFolder,
      year: item.year,
      premiereDate: item.premiereDate,
      overview: item.overview,
      runtimeTicks: item.runtimeTicks,
      resumeTicks: item.resumeTicks,
      lastPlayedAt: item.lastPlayedAt,
      seriesName: item.seriesName,
      seriesId: item.seriesId,
      seasonId: item.seasonId,
      indexNumber: item.indexNumber,
      indexNumberEnd: item.indexNumberEnd,
      parentIndexNumber: item.parentIndexNumber,
      isFavorite: item.isFavorite,
      isPlayed: item.isPlayed,
      isMissing: item.isMissing,
      isVirtual: item.isVirtual,
      canDownload: item.canDownload,
      primaryImageTag: item.primaryImageTag,
      seriesPrimaryImageTag: item.seriesPrimaryImageTag,
      backdropImageTag: item.backdropImageTag,
      parentBackdropItemId: item.parentBackdropItemId,
      parentBackdropImageTag: item.parentBackdropImageTag,
      logoImageTag: item.logoImageTag,
      collectionType: item.collectionType,
      album: item.album,
      albumArtist: item.albumArtist,
      primaryImageAspectRatio: item.primaryImageAspectRatio,
      genres: item.genres,
      rating: item.rating,
      criticRating: item.criticRating,
      officialRating: item.officialRating,
      recursiveItemCount: item.recursiveItemCount,
      unplayedItemCount: item.unplayedItemCount,
      providerIds: item.providerIds,
      externalUrls: (json['externalUrls'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(MediaExternalUrl.fromSnapshotJson)
          .toList(growable: false),
      dateCreated: DateTime.tryParse(json['dateCreated'] as String? ?? ''),
      tagline: json['tagline'] as String?,
      originalTitle: json['originalTitle'] as String?,
      productionLocations: _stringValues(json['productionLocations']),
      studios: _stringValues(json['studios']),
      people: (json['people'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(MediaPerson.fromSnapshotJson)
          .toList(growable: false),
      seasons: items('seasons'),
      children: items('children'),
    );
  }

  factory MediaDetail.fromJson(
    Map<String, dynamic> json,
    List<MediaItem> children, {
    List<MediaItem> seasons = const [],
    String? imageBaseUrl,
    PlaybackVersionPreference versionPreference =
        PlaybackVersionPreference.automatic,
  }) {
    final item = MediaItem.fromJson(json, imageBaseUrl: imageBaseUrl);
    return MediaDetail(
      id: item.id,
      name: item.name,
      type: item.type,
      isFolder: item.isFolder,
      year: item.year,
      premiereDate: item.premiereDate,
      overview: item.overview,
      runtimeTicks: item.runtimeTicks,
      resumeTicks: item.resumeTicks,
      lastPlayedAt: item.lastPlayedAt,
      seriesName: item.seriesName,
      seriesId: item.seriesId,
      seasonId: item.seasonId,
      indexNumber: item.indexNumber,
      indexNumberEnd: item.indexNumberEnd,
      parentIndexNumber: item.parentIndexNumber,
      isFavorite: item.isFavorite,
      isPlayed: item.isPlayed,
      isMissing: item.isMissing,
      isVirtual: item.isVirtual,
      canDownload: item.canDownload,
      primaryImageTag: item.primaryImageTag,
      seriesPrimaryImageTag: item.seriesPrimaryImageTag,
      backdropImageTag: item.backdropImageTag,
      parentBackdropItemId: item.parentBackdropItemId,
      parentBackdropImageTag: item.parentBackdropImageTag,
      logoImageTag: item.logoImageTag,
      collectionType: item.collectionType,
      album: item.album,
      albumArtist: item.albumArtist,
      path: item.path,
      primaryImageAspectRatio: item.primaryImageAspectRatio,
      genres: item.genres,
      rating: item.rating,
      criticRating: item.criticRating,
      officialRating: item.officialRating,
      recursiveItemCount: item.recursiveItemCount,
      unplayedItemCount: item.unplayedItemCount,
      providerIds: item.providerIds,
      externalUrls: MediaExternalUrl.fromJsonList(json['ExternalUrls']),
      dateCreated: DateTime.tryParse(json['DateCreated'] as String? ?? ''),
      tagline: _stringValues(json['Taglines']).firstOrNull,
      originalTitle: json['OriginalTitle'] as String?,
      productionLocations: _stringValues(json['ProductionLocations']),
      studios: _nameValues(json['Studios']),
      people: MediaPerson.fromJsonList(
        json['People'],
        imageBaseUrl: imageBaseUrl,
      ),
      seasons: seasons,
      children: children,
      mediaVersions: PlaybackMediaSourceSorter.sort(
        PlaybackMediaSource.fromJsonList(json['MediaSources']),
        preference: versionPreference,
      ),
      imageBaseUrl: imageBaseUrl,
    );
  }

  MediaDetail withHierarchy({
    required List<MediaItem> children,
    required List<MediaItem> seasons,
  }) => MediaDetail(
    id: id,
    name: name,
    type: type,
    isFolder: isFolder,
    year: year,
    premiereDate: premiereDate,
    overview: overview,
    runtimeTicks: runtimeTicks,
    resumeTicks: resumeTicks,
    lastPlayedAt: lastPlayedAt,
    seriesName: seriesName,
    seriesId: seriesId,
    seasonId: seasonId,
    indexNumber: indexNumber,
    indexNumberEnd: indexNumberEnd,
    parentIndexNumber: parentIndexNumber,
    isFavorite: isFavorite,
    isPlayed: isPlayed,
    isMissing: isMissing,
    isVirtual: isVirtual,
    canDownload: canDownload,
    primaryImageTag: primaryImageTag,
    seriesPrimaryImageTag: seriesPrimaryImageTag,
    backdropImageTag: backdropImageTag,
    parentBackdropItemId: parentBackdropItemId,
    parentBackdropImageTag: parentBackdropImageTag,
    logoImageTag: logoImageTag,
    collectionType: collectionType,
    album: album,
    albumArtist: albumArtist,
    path: path,
    imageBaseUrl: imageBaseUrl,
    primaryImageAspectRatio: primaryImageAspectRatio,
    genres: genres,
    rating: rating,
    criticRating: criticRating,
    officialRating: officialRating,
    recursiveItemCount: recursiveItemCount,
    unplayedItemCount: unplayedItemCount,
    providerIds: providerIds,
    externalUrls: externalUrls,
    dateCreated: dateCreated,
    tagline: tagline,
    originalTitle: originalTitle,
    productionLocations: productionLocations,
    studios: studios,
    people: people,
    seasons: List<MediaItem>.unmodifiable(seasons),
    children: List<MediaItem>.unmodifiable(children),
    mediaVersions: mediaVersions,
  );
}

class MediaExternalUrl {
  const MediaExternalUrl({required this.name, required this.url});

  final String name;
  final String url;

  Map<String, dynamic> toSnapshotJson() => {'name': name, 'url': url};

  factory MediaExternalUrl.fromSnapshotJson(Map<String, dynamic> json) =>
      MediaExternalUrl(
        name: json['name'] as String? ?? '',
        url: json['url'] as String? ?? '',
      );

  static List<MediaExternalUrl> fromJsonList(Object? value) {
    if (value is! List<dynamic>) return const [];
    final results = <MediaExternalUrl>[];
    for (final entry in value) {
      if (entry is! Map) continue;
      final url = _optionalString(entry['Url'] ?? entry['url']);
      if (url == null) continue;
      final rawName = _optionalString(entry['Name'] ?? entry['name']);
      final fallbackName = Uri.tryParse(url)?.host ?? url;
      results.add(MediaExternalUrl(name: rawName ?? fallbackName, url: url));
    }
    return List<MediaExternalUrl>.unmodifiable(results);
  }
}

class MediaPerson {
  const MediaPerson({
    required this.name,
    this.id,
    this.role,
    this.type,
    this.primaryImageTag,
    this.imageBaseUrl,
    this.providerIds = const {},
    this.overview,
    this.birthday,
    this.deathday,
    this.placeOfBirth,
  });

  final String name;
  final String? id;
  final String? role;
  final String? type;
  final String? primaryImageTag;
  final String? imageBaseUrl;
  final Map<String, String> providerIds;
  final String? overview;
  final String? birthday;
  final String? deathday;
  final String? placeOfBirth;

  String? get tmdbId => _providerId('Tmdb');
  String? get imdbId => _providerId('Imdb');

  String? _providerId(String name) {
    for (final entry in providerIds.entries) {
      if (entry.key.toLowerCase() == name.toLowerCase() &&
          entry.value.trim().isNotEmpty) {
        return entry.value.trim();
      }
    }
    return null;
  }

  bool get hasId => id?.trim().isNotEmpty == true;

  bool hasType(String expected) =>
      type?.trim().toLowerCase() == expected.toLowerCase();

  String get displayName =>
      role == null || role!.trim().isEmpty ? name : '$name · $role';

  bool get hasProfileDetails =>
      overview?.trim().isNotEmpty == true ||
      birthday?.trim().isNotEmpty == true ||
      deathday?.trim().isNotEmpty == true ||
      placeOfBirth?.trim().isNotEmpty == true;

  /// Keeps the media-detail person as the source of identity and role data,
  /// while filling missing profile fields from the full server person DTO.
  MediaPerson merge(MediaPerson supplement) => MediaPerson(
    name: name.trim().isEmpty ? supplement.name : name,
    id: _optionalString(id) ?? supplement.id,
    role: _optionalString(role) ?? supplement.role,
    type: _optionalString(type) ?? supplement.type,
    primaryImageTag:
        _optionalString(primaryImageTag) ?? supplement.primaryImageTag,
    imageBaseUrl: _optionalString(imageBaseUrl) ?? supplement.imageBaseUrl,
    providerIds: {...supplement.providerIds, ...providerIds},
    overview: _optionalString(overview) ?? supplement.overview,
    birthday: _optionalString(birthday) ?? supplement.birthday,
    deathday: _optionalString(deathday) ?? supplement.deathday,
    placeOfBirth: _optionalString(placeOfBirth) ?? supplement.placeOfBirth,
  );

  Map<String, dynamic> toSnapshotJson() => {
    'name': name,
    'id': id,
    'role': role,
    'type': type,
    'primaryImageTag': primaryImageTag,
    'providerIds': Map<String, String>.of(providerIds),
    'overview': overview,
    'birthday': birthday,
    'deathday': deathday,
    'placeOfBirth': placeOfBirth,
  };

  factory MediaPerson.fromSnapshotJson(Map<String, dynamic> json) =>
      MediaPerson(
        name: json['name'] as String? ?? '',
        id: json['id'] as String?,
        role: json['role'] as String?,
        type: json['type'] as String?,
        primaryImageTag: json['primaryImageTag'] as String?,
        providerIds: _stringMap(json['providerIds']),
        overview: json['overview'] as String?,
        birthday: json['birthday'] as String?,
        deathday: json['deathday'] as String?,
        placeOfBirth: json['placeOfBirth'] as String?,
      );

  factory MediaPerson.fromJson(
    Map<String, dynamic> json, {
    String? imageBaseUrl,
  }) => MediaPerson(
    name: json['Name'] as String? ?? '',
    id: _optionalString(json['Id']),
    role: json['Role'] as String?,
    type: json['Type'] as String?,
    primaryImageTag:
        _optionalString(json['PrimaryImageTag']) ??
        _optionalString(
          json['ImageTags'] is Map
              ? (json['ImageTags'] as Map)['Primary']
              : null,
        ),
    imageBaseUrl: imageBaseUrl,
    providerIds: _stringMap(json['ProviderIds']),
    overview: _optionalString(json['Overview']),
    birthday: _optionalString(json['PremiereDate'] ?? json['Birthday']),
    deathday: _optionalString(json['EndDate'] ?? json['Deathday']),
    placeOfBirth:
        _stringValues(json['ProductionLocations']).firstOrNull ??
        _optionalString(json['PlaceOfBirth']),
  );

  static List<MediaPerson> fromJsonList(Object? value, {String? imageBaseUrl}) {
    if (value is! List<dynamic>) return const [];
    final people = <MediaPerson>[];
    for (final entry in value) {
      if (entry is! Map) continue;
      final person = MediaPerson.fromJson(
        Map<String, dynamic>.from(entry),
        imageBaseUrl: imageBaseUrl,
      );
      if (person.name.trim().isNotEmpty) people.add(person);
    }
    return people;
  }
}

String? _optionalString(Object? value) {
  final text = value?.toString().trim();
  return text == null || text.isEmpty ? null : text;
}

List<String> _stringValues(Object? value) {
  if (value is! List<dynamic>) return const [];
  return value
      .whereType<String>()
      .map((entry) => entry.trim())
      .where((entry) => entry.isNotEmpty)
      .toList(growable: false);
}

List<String> _nameValues(Object? value) {
  if (value is! List<dynamic>) return const [];
  return [
    for (final entry in value)
      if (entry is String && entry.trim().isNotEmpty)
        entry.trim()
      else if (entry is Map && entry['Name'] is String)
        (entry['Name'] as String).trim(),
  ].where((entry) => entry.isNotEmpty).toList(growable: false);
}

Map<String, String> _stringMap(Object? value) {
  if (value is! Map) return const {};
  return Map<String, String>.unmodifiable({
    for (final entry in value.entries)
      if (entry.key != null && entry.value != null) ...{
        entry.key.toString(): entry.value.toString(),
      },
  });
}

String encodeJson(Map<String, dynamic> value) => jsonEncode(value);

extension<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
