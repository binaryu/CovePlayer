import 'dart:convert';

import 'package:cove_player/core/update/release_update_checker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test(
    'accepts a newer stable GitHub release and builds its canonical page',
    () async {
      late http.Request request;
      final checker = GitHubReleaseUpdateChecker(
        client: MockClient((value) async {
          request = value;
          return _releaseResponse(
            tag: 'v0.2.0',
            htmlUrl: 'https://bad.example',
          );
        }),
      );

      final result = await checker.check(currentVersion: '0.1.1');

      expect(result.status, ReleaseUpdateStatus.updateAvailable);
      expect(result.currentVersion.toString(), '0.1.1');
      expect(result.latestVersion.toString(), '0.2.0');
      expect(
        result.releasePage,
        Uri.parse('https://github.com/qianqi32/CovePlayer/releases/tag/v0.2.0'),
      );
      expect(request.url, GitHubReleaseUpdateChecker.latestReleaseEndpoint);
      expect(request.method, 'GET');
      expect(request.followRedirects, isFalse);
      expect(request.maxRedirects, 0);
      expect(request.headers['Accept'], 'application/vnd.github+json');
      expect(request.headers['User-Agent'], 'CovePlayer/0.1');
    },
  );

  test(
    'does not offer an update for the same or an older stable release',
    () async {
      final checker = GitHubReleaseUpdateChecker(
        client: MockClient((_) async => _releaseResponse(tag: 'v1.2.3')),
      );

      final result = await checker.check(currentVersion: '1.2.3');

      expect(result.status, ReleaseUpdateStatus.upToDate);
      expect(result.hasUpdate, isFalse);
      expect(result.releasePage, isNull);
    },
  );

  test(
    'rejects pre-release, draft, malformed and untrusted release tags',
    () async {
      for (final payload in <Map<String, Object?>>[
        {'tag_name': 'v1.2.4-beta', 'draft': false, 'prerelease': false},
        {'tag_name': 'v1.2.4', 'draft': true, 'prerelease': false},
        {'tag_name': 'v1.2.4', 'draft': false, 'prerelease': true},
        {
          'tag_name': 'https://bad.example/v1.2.4',
          'draft': false,
          'prerelease': false,
        },
        {'tag_name': 'v01.2.4', 'draft': false, 'prerelease': false},
      ]) {
        final checker = GitHubReleaseUpdateChecker(
          client: MockClient(
            (_) async => http.Response(jsonEncode(payload), 200),
          ),
        );

        final result = await checker.check(currentVersion: '1.2.3');

        expect(
          result.status,
          ReleaseUpdateStatus.unavailable,
          reason: '$payload',
        );
      }
    },
  );

  test(
    'treats invalid current versions, failed requests and non-200 responses as non-updates',
    () async {
      final invalidCurrent = await GitHubReleaseUpdateChecker(
        client: MockClient((_) async => _releaseResponse(tag: 'v1.2.4')),
      ).check(currentVersion: '1.2.3-beta');
      expect(invalidCurrent.status, ReleaseUpdateStatus.invalidCurrentVersion);

      final unavailable = await GitHubReleaseUpdateChecker(
        client: MockClient((_) async => throw http.ClientException('offline')),
      ).check(currentVersion: '1.2.3');
      expect(unavailable.status, ReleaseUpdateStatus.unavailable);

      final nonSuccess = await GitHubReleaseUpdateChecker(
        client: MockClient((_) async => http.Response('', 302)),
      ).check(currentVersion: '1.2.3');
      expect(nonSuccess.status, ReleaseUpdateStatus.unavailable);
    },
  );
}

http.Response _releaseResponse({required String tag, String? htmlUrl}) =>
    http.Response(
      jsonEncode({
        'tag_name': tag,
        'draft': false,
        'prerelease': false,
        'html_url': htmlUrl,
      }),
      200,
      headers: const {'content-type': 'application/json'},
    );
