import 'server.dart';

class BatchServerDraft {
  const BatchServerDraft({
    required this.line,
    required this.url,
    required this.username,
    required this.password,
    required this.kind,
  });

  final int line;
  final String url;
  final String username;
  final String password;
  final ServerKind kind;
}

class BatchServerParseResult {
  const BatchServerParseResult({this.draft, this.error});

  final BatchServerDraft? draft;
  final String? error;
  bool get isValid => draft != null;
}

List<BatchServerParseResult> parseBatchServers(String value) {
  final results = <BatchServerParseResult>[];
  final lines = value.split(RegExp(r'\r?\n'));
  for (var index = 0; index < lines.length; index++) {
    final line = lines[index].trim();
    if (line.isEmpty || line.startsWith('#')) continue;
    final parts = line
        .split(line.contains('|') ? '|' : ',')
        .map((part) => part.trim())
        .toList();
    if (parts.length < 3 ||
        parts.length > 4 ||
        parts.take(3).any((part) => part.isEmpty)) {
      results.add(
        const BatchServerParseResult(error: '格式应为 地址 | 用户名 | 密码 | 类型'),
      );
      continue;
    }
    final kind = switch (parts.length == 4 ? parts[3].toLowerCase() : 'emby') {
      'emby' => ServerKind.emby,
      'jellyfin' => ServerKind.jellyfin,
      _ => null,
    };
    if (kind == null) {
      results.add(const BatchServerParseResult(error: '类型仅支持 emby 或 jellyfin'));
      continue;
    }
    results.add(
      BatchServerParseResult(
        draft: BatchServerDraft(
          line: index + 1,
          url: parts[0],
          username: parts[1],
          password: parts[2],
          kind: kind,
        ),
      ),
    );
  }
  return results;
}

class BatchServerImportResult {
  const BatchServerImportResult({required this.draft, this.error});

  final BatchServerDraft draft;
  final String? error;
  bool get isSuccess => error == null;
}
