part of 'media_server_repository.dart';

extension MediaServerRepositoryHierarchy on MediaServerRepository {
  Future<List<MediaItem>> _children(
    Server server,
    String parentId, {
    bool audio = false,
  }) async {
    final response = await _getUserItems(server, {
      'ParentId': parentId,
      'Recursive': 'true',
      'IncludeItemTypes': audio ? 'Audio' : 'Episode',
      'Fields': 'Overview,PrimaryImageAspectRatio,ProductionYear,CommunityRating,RecursiveItemCount,UserData,Album,AlbumArtist,SeriesName,SeriesId,SeasonId,IndexNumber,ParentIndexNumber,Path',
      'SortBy': audio
          ? 'ParentIndexNumber,IndexNumber,SortName'
          : 'ParentIndexNumber,IndexNumber',
      'SortOrder': 'Ascending',
      'Limit': '500',
    });
    final items = _page(server, response).items;
    return audio
        ? items
        : items
              .where((item) => !item.isMissing && !item.isVirtual)
              .toList(growable: false);
  }

  Future<_SeriesItems> _seriesItems(Server server, String seriesId) async {
    // Keep the series detail response small. Episodes are loaded only after a
    // season is opened; unseasoned series still use the direct episode route.
    final seasons = await _seriesSeasons(server, seriesId);
    if (seasons.isNotEmpty) {
      return _SeriesItems(seasons: seasons, episodes: const []);
    }
    try {
      final response = await _showEpisodes(server, seriesId: seriesId);
      return _SeriesItems(
        seasons: const [],
        episodes: _episodesFromResponse(server, response),
      );
    } on MediaServerException catch (error) {
      if (!error.isUnsupportedRoute) rethrow;
      return _SeriesItems(
        seasons: const [],
        episodes: await _children(server, seriesId),
      );
    }
  }

  Future<List<MediaItem>> _seriesSeasons(Server server, String seriesId) async {
    try {
      final response = await _getWithEmbyBase(
        server,
        '/Shows/$seriesId/Seasons',
        {
          'UserId': server.userId,
          'Fields':
              'Overview,PrimaryImageAspectRatio,ProductionYear,CommunityRating,RecursiveItemCount,UserData,ImageTags',
          'EnableUserData': 'true',
          'EnableImages': 'true',
          'EnableImageTypes': 'Primary,Backdrop',
          'ImageTypeLimit': '1',
          'Limit': '100',
        },
      );
      final items = _page(server, response).items
        ..removeWhere((item) => !item.isSeason)
        ..sort(_byIndexNumber);
      return items;
    } on Object {
      // Older Emby servers can reject the dedicated show route while still
      // exposing Season children through the common user item query. Keep the
      // hierarchy when that compatible route is available; only the final
      // failure falls back to the flat episode view.
      try {
        final response = await _getUserItems(server, {
          'ParentId': seriesId,
          'Recursive': 'false',
          'IncludeItemTypes': 'Season',
          'Fields': 'Overview,PrimaryImageAspectRatio,ProductionYear,CommunityRating,RecursiveItemCount,UserData,ImageTags',
          'EnableUserData': 'true',
          'EnableImages': 'true',
          'EnableImageTypes': 'Primary,Backdrop',
          'ImageTypeLimit': '1',
          'Limit': '100',
        });
        final items = _page(server, response).items
          ..removeWhere((item) => !item.isSeason)
          ..sort(_byIndexNumber);
        return items;
      } on Object {
        // Season names and artwork enrich the selector but must not make a
        // successful episode list unusable on older or restricted servers.
        return const [];
      }
    }
  }

  Future<List<MediaItem>> _seasonEpisodes(
    Server server, {
    required String seasonId,
    required String? seriesId,
  }) async {
    if (seriesId == null) return _children(server, seasonId);
    try {
      final response = await _showEpisodes(
        server,
        seriesId: seriesId,
        seasonId: seasonId,
      );
      // Some Emby-compatible servers return the whole series even when the
      // season filter is present. Keep specials out of a season detail.
      return _episodesFromResponse(server, response)
          .where(
            (episode) =>
                episode.seasonId == null || episode.seasonId == seasonId,
          )
          .toList();
    } on MediaServerException catch (error) {
      if (!error.isUnsupportedRoute) rethrow;
      return _children(server, seasonId);
    }
  }

  Future<http.Response> _showEpisodes(
    Server server, {
    required String seriesId,
    String? seasonId,
  }) => _getWithEmbyBase(server, '/Shows/$seriesId/Episodes', {
    'UserId': server.userId,
    // Emya's Emby-compatible route reads the standard query key as
    // `seasonid`. Emby and Jellyfin bind query keys case-insensitively too,
    // while Emya otherwise falls back to the first season (often specials).
    'seasonid': ?seasonId,
    'Fields':
        'Overview,PrimaryImageAspectRatio,ProductionYear,CommunityRating,RecursiveItemCount,UserData,ImageTags,RunTimeTicks,SeriesName,SeriesId,SeasonId,IndexNumber,ParentIndexNumber,Path',
    'EnableUserData': 'true',
    'EnableImages': 'true',
    'EnableImageTypes': 'Primary,Backdrop',
    'ImageTypeLimit': '1',
    'IsMissing': 'false',
    'Limit': '500',
  });

  List<MediaItem> _episodesFromResponse(Server server, http.Response response) {
    final items =
        _page(server, response).items
            .where(
              (item) =>
                  item.type == 'Episode' && !item.isMissing && !item.isVirtual,
            )
            .toList()
          ..sort(_byEpisodeIndex);
    return items;
  }

  Future<List<MediaItem>> _playlistItems(
    Server server,
    String playlistId,
  ) async {
    // Do not send sorting parameters here. Playlist order is authored on the
    // server and becomes the queue order once the user starts playback.
    final response = await _getWithEmbyBase(
      server,
      '/Playlists/$playlistId/Items',
      {
        'UserId': server.userId,
        'Fields':
            'Overview,PrimaryImageAspectRatio,ProductionYear,CommunityRating,RecursiveItemCount,UserData,ImageTags,SeriesName,Album,AlbumArtist',
        'Limit': '500',
      },
    );
    return _page(server, response).items;
  }

  Future<List<MediaItem>> _boxSetItems(Server server, String boxSetId) async {
    final response = await _getUserItems(server, {
      'ParentId': boxSetId,
      'Recursive': 'false',
      'Fields': 'Overview,PrimaryImageAspectRatio,ProductionYear,CommunityRating,RecursiveItemCount,UserData,ImageTags,SeriesName,Album,AlbumArtist',
      'SortBy': 'SortName',
      'SortOrder': 'Ascending',
      'Limit': '500',
    });
    return _page(server, response).items;
  }
}
