part of 'media_server_repository.dart';

extension MediaServerRepositorySubtitles on MediaServerRepository {
  Future<List<RemoteSubtitleResult>> searchRemoteSubtitles(
    Server server,
    String itemId,
    String language, {
    bool perfectMatchOnly = false,
  }) async {
    final normalizedLanguage = language.trim().toLowerCase();
    if (normalizedLanguage.isEmpty) {
      throw const MediaServerException('请选择字幕语言');
    }
    try {
      final response = await _getWithEmbyBase(
        server,
        '/Items/${Uri.encodeComponent(itemId)}/RemoteSearch/Subtitles/'
        '${Uri.encodeComponent(normalizedLanguage)}',
        perfectMatchOnly ? const {'isPerfectMatch': 'true'} : null,
      );
      final decoded = jsonDecode(response.body);
      if (decoded is! List) return const [];
      return List.unmodifiable(
        decoded
            .whereType<Map<String, dynamic>>()
            .map(RemoteSubtitleResult.fromJson)
            .where((result) => result.isValid),
      );
    } on MediaServerException catch (error) {
      if (error.statusCode == 403) {
        throw const MediaServerException('当前账号没有管理字幕的权限', statusCode: 403);
      }
      if (error.statusCode == 404) {
        throw const MediaServerException(
          '服务器未配置在线字幕提供器，或当前媒体不可搜索',
          statusCode: 404,
        );
      }
      rethrow;
    }
  }

  Future<void> downloadRemoteSubtitle(
    Server server,
    String itemId,
    String subtitleId,
  ) async {
    final response = await _postWithEmbyBase(
      server,
      '/Items/${Uri.encodeComponent(itemId)}/RemoteSearch/Subtitles/'
      '${Uri.encodeComponent(subtitleId)}',
    );
    if (response.statusCode >= 200 && response.statusCode < 300) return;
    if (response.statusCode == 403) {
      throw const MediaServerException('当前账号没有管理字幕的权限', statusCode: 403);
    }
    if (response.statusCode == 404) {
      throw const MediaServerException('字幕已失效或服务器未配置对应提供器', statusCode: 404);
    }
    throw MediaServerException(
      '下载字幕失败：${serverHttpErrorMessage(response.statusCode)}',
      statusCode: response.statusCode,
    );
  }
}
