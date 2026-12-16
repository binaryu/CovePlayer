import 'dart:convert';

enum CupertinoHomePageIcon {
  sparkles,
  film,
  television,
  person,
  star,
  rectangleStack,
  house,
  play,
  heart,
  clock,
  flame,
  moon,
  sun,
  music,
  headphones,
  book,
  game,
  globe,
  folder,
  photo,
  grid,
  sport,
  bolt,
  desktop,
}

enum CupertinoHomeComponentSource {
  featured,
  resume,
  latest,
  library,
  libraries,
  statistics,
}

enum CupertinoHomeDataProvider { server, tmdb, script }

enum CupertinoHomeTmdbMediaType { movie, series }

enum CupertinoHomeTmdbQuery {
  trending,
  movies,
  series,
  animation,
  genre,
  watchProvider,
  company,
  nowPlaying,
  topRated,
}

enum CupertinoHomeComponentView {
  hero,
  landscape,
  poster,
  sideInfo,
  topInfo,
  stack,
  posterStack,
  playlist,
  libraries,
  statistics,
}

enum CupertinoHomeCardSize { small, medium, large }

enum CupertinoHomePageSelectionType { custom, server }

const _ratingDefaultsVersionKey = 'railRatingDefaultsVersion';

class CupertinoHomeDataSourceConfiguration {
  const CupertinoHomeDataSourceConfiguration({
    required this.provider,
    this.widgetId,
    this.functionName,
    this.parameters = const {},
    this.serverSource = CupertinoHomeComponentSource.featured,
    this.tmdbQuery = CupertinoHomeTmdbQuery.trending,
    this.tmdbMediaType = CupertinoHomeTmdbMediaType.movie,
    this.serverId,
    this.filterId,
    this.filterName,
    this.language = 'zh-CN',
    this.page = 1,
    this.itemCount = 20,
  });

  const CupertinoHomeDataSourceConfiguration.server(
    CupertinoHomeComponentSource source, {
    String? serverId,
    String? filterId,
    String? filterName,
  }) : this(
         provider: CupertinoHomeDataProvider.server,
         serverSource: source,
         serverId: serverId,
         filterId: filterId,
         filterName: filterName,
       );

  const CupertinoHomeDataSourceConfiguration.tmdb(
    CupertinoHomeTmdbQuery query, {
    String? filterId,
    String? filterName,
    String language = 'zh-CN',
    int page = 1,
    CupertinoHomeTmdbMediaType tmdbMediaType = CupertinoHomeTmdbMediaType.movie,
    int itemCount = 20,
  }) : this(
         provider: CupertinoHomeDataProvider.tmdb,
         tmdbQuery: query,
         filterId: filterId,
         filterName: filterName,
         language: language,
         page: page,
         tmdbMediaType: tmdbMediaType,
         itemCount: itemCount,
       );

  final CupertinoHomeDataProvider provider;
  final String? widgetId;
  final String? functionName;
  final Map<String, dynamic> parameters;
  final CupertinoHomeComponentSource serverSource;
  final CupertinoHomeTmdbQuery tmdbQuery;
  final CupertinoHomeTmdbMediaType tmdbMediaType;
  final String? serverId;
  final String? filterId;
  final String? filterName;
  final String language;
  final int page;
  final int itemCount;

  CupertinoHomeDataSourceConfiguration copyWith({
    CupertinoHomeDataProvider? provider,
    CupertinoHomeComponentSource? serverSource,
    CupertinoHomeTmdbQuery? tmdbQuery,
    CupertinoHomeTmdbMediaType? tmdbMediaType,
    String? serverId,
    bool clearServerId = false,
    String? filterId,
    bool clearFilterId = false,
    String? filterName,
    bool clearFilterName = false,
    String? language,
    int? page,
    int? itemCount,
  }) => CupertinoHomeDataSourceConfiguration(
    provider: provider ?? this.provider,
    widgetId: widgetId,
    functionName: functionName,
    parameters: parameters,
    serverSource: serverSource ?? this.serverSource,
    tmdbQuery: tmdbQuery ?? this.tmdbQuery,
    tmdbMediaType: tmdbMediaType ?? this.tmdbMediaType,
    serverId: clearServerId ? null : serverId ?? this.serverId,
    filterId: clearFilterId ? null : filterId ?? this.filterId,
    filterName: clearFilterName ? null : filterName ?? this.filterName,
    language: language ?? this.language,
    page: page ?? this.page,
    itemCount: itemCount ?? this.itemCount,
  );

  Map<String, Object> toJson() => {
    'provider': provider.name,
    if (provider == CupertinoHomeDataProvider.script) ...{
      'widgetId': widgetId!,
      'functionName': functionName!,
      'parameters': parameters,
    },
    'serverSource': serverSource.name,
    'tmdbQuery': tmdbQuery.name,
    'tmdbMediaType': tmdbMediaType.name,
    'language': language,
    'page': page,
    'itemCount': itemCount,
    'serverId': ?serverId,
    'filterId': ?filterId,
    'filterName': ?filterName,
  };

  static CupertinoHomeDataSourceConfiguration? fromJson(Object? value) {
    if (value is! Map) return null;
    final provider = _enumByName(
      CupertinoHomeDataProvider.values,
      value['provider'],
    );
    final serverSource =
        _enumByName(
          CupertinoHomeComponentSource.values,
          value['serverSource'],
        ) ??
        CupertinoHomeComponentSource.featured;
    final tmdbQuery =
        _enumByName(CupertinoHomeTmdbQuery.values, value['tmdbQuery']) ??
        CupertinoHomeTmdbQuery.trending;
    final tmdbMediaType = value.containsKey('tmdbMediaType')
        ? _enumByName(CupertinoHomeTmdbMediaType.values, value['tmdbMediaType'])
        : CupertinoHomeTmdbMediaType.movie;
    final serverId = _optionalText(value['serverId'], 128);
    final filterId = _optionalText(value['filterId'], 128);
    final filterName = _optionalText(value['filterName'], 80);
    final language = value['language'];
    final page = value['page'];
    final itemCount = value['itemCount'] ?? 20;
    if (provider == CupertinoHomeDataProvider.script &&
        (value['widgetId'] is! String || value['functionName'] is! String ||
            value['parameters'] is! Map<String, dynamic>)) {
      return null;
    }
    if (provider == null ||
        serverId == _invalidText ||
        filterId == _invalidText ||
        filterName == _invalidText ||
        language is! String ||
        language.trim().isEmpty ||
        language.length > 20 ||
        page is! int ||
        page < 1 ||
        page > 500 ||
        tmdbMediaType == null ||
        itemCount is! int ||
        itemCount < 1 ||
        itemCount > 40) {
      return null;
    }
    return CupertinoHomeDataSourceConfiguration(
      provider: provider,
      widgetId: provider == CupertinoHomeDataProvider.script ? value['widgetId'] : null,
      functionName: provider == CupertinoHomeDataProvider.script ? value['functionName'] : null,
      parameters: provider == CupertinoHomeDataProvider.script ? value['parameters'] : const {},
      serverSource: serverSource,
      tmdbQuery: tmdbQuery,
      tmdbMediaType: tmdbMediaType,
      serverId: serverId as String?,
      filterId: filterId as String?,
      filterName: filterName as String?,
      language: language.trim(),
      page: page,
      itemCount: itemCount,
    );
  }
}

class CupertinoHomeComponentConfiguration {
  CupertinoHomeComponentConfiguration({
    required this.id,
    required this.source,
    required this.view,
    CupertinoHomeDataSourceConfiguration? dataSource,
    this.title,
    this.hidden = false,
    this.showTitle = true,
    this.showYear = true,
    this.showRating = true,
    this.showRank = false,
    this.cardSize = CupertinoHomeCardSize.medium,
    this.libraryIds,
  }) : dataSource =
           dataSource ?? CupertinoHomeDataSourceConfiguration.server(source);

  final String id;
  final CupertinoHomeComponentSource source;
  final CupertinoHomeComponentView view;
  final CupertinoHomeDataSourceConfiguration dataSource;
  final String? title;
  final bool hidden;
  final bool showTitle;
  final bool showYear;
  final bool showRating;
  final bool showRank;
  final CupertinoHomeCardSize cardSize;
  final List<String>? libraryIds;

  CupertinoHomeComponentConfiguration copyWith({
    CupertinoHomeComponentSource? source,
    CupertinoHomeComponentView? view,
    CupertinoHomeDataSourceConfiguration? dataSource,
    String? title,
    bool clearTitle = false,
    bool? hidden,
    bool? showTitle,
    bool? showYear,
    bool? showRating,
    bool? showRank,
    CupertinoHomeCardSize? cardSize,
    List<String>? libraryIds,
    bool clearLibraryIds = false,
  }) {
    final resolvedDataSource = dataSource ?? this.dataSource;
    return CupertinoHomeComponentConfiguration(
      id: id,
      source: source ?? resolvedDataSource.serverSource,
      view: view ?? this.view,
      dataSource: resolvedDataSource,
      title: clearTitle ? null : title ?? this.title,
      hidden: hidden ?? this.hidden,
      showTitle: showTitle ?? this.showTitle,
      showYear: showYear ?? this.showYear,
      showRating: showRating ?? this.showRating,
      showRank: showRank ?? this.showRank,
      cardSize: cardSize ?? this.cardSize,
      libraryIds: clearLibraryIds
          ? null
          : libraryIds == null
          ? this.libraryIds
          : List.unmodifiable(libraryIds),
    );
  }

  Map<String, Object> toJson() => {
    'id': id,
    'source': source.name,
    'view': view.name,
    'dataSource': dataSource.toJson(),
    'hidden': hidden,
    'showTitle': showTitle,
    'showYear': showYear,
    'showRating': showRating,
    'showRank': showRank,
    'cardSize': cardSize.name,
    if (libraryIds != null) 'libraryIds': List<String>.of(libraryIds!),
    'title': ?title,
  };

  static CupertinoHomeComponentConfiguration? fromJson(Object? value) {
    if (value is! Map) return null;
    final id = value['id'];
    final source = _enumByName(
      CupertinoHomeComponentSource.values,
      value['source'],
    );
    final view = _enumByName(CupertinoHomeComponentView.values, value['view']);
    final parsedDataSource = value['dataSource'] == null
        ? null
        : CupertinoHomeDataSourceConfiguration.fromJson(value['dataSource']);
    final title = _optionalText(value['title'], 40);
    final hidden = value['hidden'] ?? false;
    final showTitle = value['showTitle'] ?? true;
    final showYear = value['showYear'] ?? true;
    final showRating = value['showRating'] ?? true;
    final showRank = value['showRank'] ?? false;
    final cardSize =
        _enumByName(CupertinoHomeCardSize.values, value['cardSize']) ??
        CupertinoHomeCardSize.medium;
    final libraryIds = _optionalStringList(value['libraryIds'], 128);
    if (id is! String ||
        id.isEmpty ||
        id.length > 64 ||
        source == null ||
        view == null ||
        title == _invalidText ||
        hidden is! bool ||
        showTitle is! bool ||
        showYear is! bool ||
        showRating is! bool ||
        showRank is! bool ||
        libraryIds == _invalidStringList ||
        (value['dataSource'] != null && parsedDataSource == null)) {
      return null;
    }
    final dataSource =
        parsedDataSource ?? CupertinoHomeDataSourceConfiguration.server(source);
    if (!supportsView(dataSource, view)) return null;
    return CupertinoHomeComponentConfiguration(
      id: id,
      source: dataSource.serverSource,
      view: view,
      dataSource: dataSource,
      title: title as String?,
      hidden: hidden,
      showTitle: showTitle,
      showYear: showYear,
      showRating: showRating,
      showRank: showRank,
      cardSize: cardSize,
      libraryIds: libraryIds as List<String>?,
    );
  }

  static bool supportsView(
    CupertinoHomeDataSourceConfiguration dataSource,
    CupertinoHomeComponentView view,
  ) {
    if (dataSource.provider != CupertinoHomeDataProvider.server) {
      return view != CupertinoHomeComponentView.libraries &&
          view != CupertinoHomeComponentView.statistics;
    }
    return switch (dataSource.serverSource) {
      CupertinoHomeComponentSource.featured =>
        view != CupertinoHomeComponentView.libraries &&
            view != CupertinoHomeComponentView.statistics,
      CupertinoHomeComponentSource.resume =>
        view != CupertinoHomeComponentView.libraries &&
            view != CupertinoHomeComponentView.statistics,
      CupertinoHomeComponentSource.latest =>
        view != CupertinoHomeComponentView.libraries &&
            view != CupertinoHomeComponentView.statistics,
      CupertinoHomeComponentSource.library =>
        view != CupertinoHomeComponentView.libraries &&
            view != CupertinoHomeComponentView.statistics,
      CupertinoHomeComponentSource.libraries =>
        view == CupertinoHomeComponentView.libraries,
      CupertinoHomeComponentSource.statistics =>
        view == CupertinoHomeComponentView.statistics,
    };
  }

  static CupertinoHomeComponentView defaultView(
    CupertinoHomeDataSourceConfiguration dataSource,
  ) {
    if (dataSource.provider != CupertinoHomeDataProvider.server) {
      return CupertinoHomeComponentView.poster;
    }
    return switch (dataSource.serverSource) {
      CupertinoHomeComponentSource.featured => CupertinoHomeComponentView.hero,
      CupertinoHomeComponentSource.resume =>
        CupertinoHomeComponentView.landscape,
      CupertinoHomeComponentSource.latest => CupertinoHomeComponentView.poster,
      CupertinoHomeComponentSource.library =>
        CupertinoHomeComponentView.landscape,
      CupertinoHomeComponentSource.libraries =>
        CupertinoHomeComponentView.libraries,
      CupertinoHomeComponentSource.statistics =>
        CupertinoHomeComponentView.statistics,
    };
  }
}

class CupertinoHomePageConfiguration {
  const CupertinoHomePageConfiguration({
    required this.id,
    required this.name,
    required this.icon,
    this.iconArtwork,
    this.iconImage,
    required this.carouselEnabled,
    required this.components,
    this.carouselSource = const CupertinoHomeDataSourceConfiguration.server(
      CupertinoHomeComponentSource.featured,
    ),
  });

  final String id;
  final String name;
  final CupertinoHomePageIcon icon;
  final String? iconArtwork;
  final String? iconImage;
  final bool carouselEnabled;
  final CupertinoHomeDataSourceConfiguration carouselSource;
  final List<CupertinoHomeComponentConfiguration> components;

  CupertinoHomePageConfiguration copyWith({
    String? name,
    CupertinoHomePageIcon? icon,
    String? iconArtwork,
    bool clearIconArtwork = false,
    String? iconImage,
    bool clearIconImage = false,
    bool? carouselEnabled,
    CupertinoHomeDataSourceConfiguration? carouselSource,
    List<CupertinoHomeComponentConfiguration>? components,
  }) => CupertinoHomePageConfiguration(
    id: id,
    name: name ?? this.name,
    icon: icon ?? this.icon,
    iconArtwork: clearIconArtwork ? null : iconArtwork ?? this.iconArtwork,
    iconImage: clearIconImage ? null : iconImage ?? this.iconImage,
    carouselEnabled: carouselEnabled ?? this.carouselEnabled,
    carouselSource: carouselSource ?? this.carouselSource,
    components: List.unmodifiable(components ?? this.components),
  );

  Map<String, Object> toJson() => {
    'id': id,
    'name': name,
    'icon': icon.name,
    'iconArtwork': ?iconArtwork,
    'iconImage': ?iconImage,
    'carouselEnabled': carouselEnabled,
    'carouselSource': carouselSource.toJson(),
    'components': components.map((entry) => entry.toJson()).toList(),
    _ratingDefaultsVersionKey: 1,
  };

  static CupertinoHomePageConfiguration? fromJson(Object? value) {
    if (value is! Map) return null;
    final id = value['id'];
    final name = value['name'];
    final icon = _enumByName(CupertinoHomePageIcon.values, value['icon']);
    final iconArtwork = value['iconArtwork'];
    final iconImage = value['iconImage'];
    final carouselEnabled = value['carouselEnabled'];
    final rawComponents = value['components'];
    final parsedCarouselSource = value['carouselSource'] == null
        ? const CupertinoHomeDataSourceConfiguration.server(
            CupertinoHomeComponentSource.featured,
          )
        : CupertinoHomeDataSourceConfiguration.fromJson(
            value['carouselSource'],
          );
    if (id is! String || id.isEmpty || id.length > 128) return null;
    if (name is! String || name.trim().isEmpty || name.trim().length > 128) {
      return null;
    }
    if (carouselEnabled is! bool ||
        rawComponents is! List ||
        rawComponents.length > 24 ||
        icon == null ||
        (iconArtwork != null &&
            (iconArtwork is! String ||
                !RegExp(r'^portrait_(0[1-9]|1[0-9]|20)$')
                    .hasMatch(iconArtwork))) ||
        (iconImage != null &&
            (iconImage is! String || iconImage.length > 48 * 1024)) ||
        parsedCarouselSource == null) {
      return null;
    }
    if (iconImage is String) {
      try {
        if (base64Decode(iconImage).length > 36 * 1024) return null;
      } on FormatException {
        return null;
      }
    }
    final components = <CupertinoHomeComponentConfiguration>[];
    final ids = <String>{};
    for (final raw in rawComponents) {
      final component = CupertinoHomeComponentConfiguration.fromJson(raw);
      if (component == null || !ids.add(component.id)) return null;
      components.add(component);
    }
    return CupertinoHomePageConfiguration(
      id: id,
      name: name.trim(),
      icon: icon,
      iconArtwork: iconArtwork as String?,
      iconImage: iconImage as String?,
      carouselEnabled: carouselEnabled,
      carouselSource: parsedCarouselSource,
      components: List.unmodifiable(components),
    );
  }

  static List<CupertinoHomePageConfiguration>? listFromJson(Object? value) {
    if (value is! List || value.length > 12) return null;
    final pages = <CupertinoHomePageConfiguration>[];
    final ids = <String>{};
    for (final raw in value) {
      final page = CupertinoHomePageConfiguration.fromJson(raw);
      if (page == null || !ids.add(page.id)) return null;
      pages.add(_withCurrentRatingDefaults(page, raw));
    }
    return List.unmodifiable(pages);
  }

  static Map<String, CupertinoHomePageConfiguration>? sourceMapFromJson(
    Object? value,
  ) {
    if (value is! Map || value.length > 64) return null;
    final pages = <String, CupertinoHomePageConfiguration>{};
    for (final entry in value.entries) {
      final serverId = entry.key;
      final page = fromJson(entry.value);
      if (serverId is! String ||
          serverId.isEmpty ||
          serverId.length > 128 ||
          page == null) {
        return null;
      }
      pages[serverId] = _withCurrentRatingDefaults(page, entry.value);
    }
    return Map.unmodifiable(pages);
  }

  static CupertinoHomePageConfiguration _withCurrentRatingDefaults(
    CupertinoHomePageConfiguration page,
    Object? raw,
  ) {
    if (raw is! Map || raw.containsKey(_ratingDefaultsVersionKey)) {
      return page;
    }
    // 旧配置把通用的评分默认值写入所有组件；新页面默认只显示年份。
    return page.copyWith(
      components: [
        for (final component in page.components)
          component.copyWith(showRating: false),
      ],
    );
  }
}

class CupertinoHomePageSelection {
  const CupertinoHomePageSelection({required this.type, required this.id});

  final CupertinoHomePageSelectionType type;
  final String id;

  Map<String, Object> toJson() => {'type': type.name, 'id': id};

  static CupertinoHomePageSelection? fromJson(Object? value) {
    if (value is! Map) return null;
    final type = _enumByName(
      CupertinoHomePageSelectionType.values,
      value['type'],
    );
    final id = value['id'];
    if (type == null || id is! String || id.isEmpty || id.length > 128) {
      return null;
    }
    return CupertinoHomePageSelection(type: type, id: id);
  }
}

const _invalidText = Object();
const _invalidStringList = Object();

Object? _optionalText(Object? value, int maxLength) {
  if (value == null) return null;
  if (value is! String ||
      value.trim().isEmpty ||
      value.trim().length > maxLength) {
    return _invalidText;
  }
  return value.trim();
}

Object? _optionalStringList(Object? value, int maxLength) {
  if (value == null) return null;
  if (value is! List || value.length > 100) return _invalidStringList;
  final result = <String>[];
  final seen = <String>{};
  for (final entry in value) {
    if (entry is! String ||
        entry.isEmpty ||
        entry.length > maxLength ||
        !seen.add(entry)) {
      return _invalidStringList;
    }
    result.add(entry);
  }
  return List<String>.unmodifiable(result);
}

T? _enumByName<T extends Enum>(Iterable<T> values, Object? name) =>
    values.where((entry) => entry.name == name).firstOrNull;
