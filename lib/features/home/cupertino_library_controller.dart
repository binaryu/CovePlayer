import 'dart:async';

import 'package:flutter/widgets.dart';

import '../library/media_item.dart';
import '../library/media_server_repository.dart';
import '../servers/server.dart';
import '../servers/session_controller.dart';
import 'server_library_summary_controller.dart';

enum CupertinoMediaSection { resume, featured, latest, libraries }

/// 首页与媒体库共同消费当前来源的请求，切换来源立即隔离旧结果。
class CupertinoLibraryController extends ChangeNotifier {
  CupertinoLibraryController(this.session) {
    session.addListener(_syncServer);
    _syncServer();
  }
  final SessionController session;
  final _repository = MediaServerRepository();
  final sections = <CupertinoMediaSection, AsyncSnapshot<List<MediaItem>>>{};
  final refreshErrors = <CupertinoMediaSection, Object>{};
  final libraryPages = <String, AsyncSnapshot<MediaItemPage>>{};
  final libraryRefreshErrors = <String, Object>{};
  final _structureSignal = ChangeNotifier();
  final _summarySignal = ChangeNotifier();
  final _sectionSignals = <CupertinoMediaSection, ChangeNotifier>{};
  final _librarySignals = <String, ChangeNotifier>{};
  ServerLibrarySummaryController? summary;
  Server? server;
  Completer<void>? _abort;
  bool? _sessionLoading;
  bool _disposed = false;

  List<Server> get sources => session.servers;
  Listenable get structureListenable => _structureSignal;
  Listenable get summaryListenable => _summarySignal;

  Listenable sectionListenable(CupertinoMediaSection section) =>
      _sectionSignals.putIfAbsent(section, ChangeNotifier.new);

  Listenable libraryListenable(String libraryId) =>
      _librarySignals.putIfAbsent(libraryId, ChangeNotifier.new);

  void _syncServer() {
    final available = sources;
    final loadingChanged = _sessionLoading != session.isLoading;
    _sessionLoading = session.isLoading;
    final next =
        available.where((s) => s.id == server?.id).firstOrNull ??
        available.where((s) => s.id == session.activeServer?.id).firstOrNull ??
        available.firstOrNull;
    final previous = server;
    server = next;
    if (previous?.id != next?.id ||
        previous?.url != next?.url ||
        previous?.userId != next?.userId ||
        previous?.deviceId != next?.deviceId ||
        previous?.token != next?.token) {
      unawaited(refresh(clear: true));
    } else if (loadingChanged) {
      _notifyStructure();
    }
  }

  void select(Server value) {
    if (value.id == server?.id) return;
    server = value;
    unawaited(refresh(clear: true));
  }

  Future<void> refresh({bool clear = false}) async {
    _abort?.complete();
    final abort = Completer<void>();
    _abort = abort;
    if (clear) {
      summary?.dispose();
      summary = null;
      sections.clear();
      libraryPages.clear();
      libraryRefreshErrors.clear();
    }
    refreshErrors.clear();
    if (clear) {
      _notifyStructure();
    } else {
      notifyListeners();
    }
    if (server == null) return;
    if (summary == null) {
      final source = server!;
      summary = ServerLibrarySummaryController(
        source,
        () => _repository.librarySummary(source),
        abortableFetch: (abortTrigger) =>
            _repository.librarySummary(source, abortTrigger: abortTrigger),
      )..addListener(_onSummaryChanged);
      unawaited(summary!.load());
    } else {
      unawaited(summary!.refresh());
    }
    await Future.wait(
      CupertinoMediaSection.values.map((section) => load(section)),
    );
  }

  Future<void> load(CupertinoMediaSection section) async {
    final source = server;
    if (source == null || _disposed) return;
    final abort = _abort;
    final previous = sections[section]?.data;
    refreshErrors.remove(section);
    sections[section] = previous == null
        ? const AsyncSnapshot.waiting()
        : AsyncSnapshot.withData(ConnectionState.waiting, previous);
    _notifySection(section);
    try {
      final items = await switch (section) {
        CupertinoMediaSection.resume => _repository.resumeItems(
          source,
          abortTrigger: abort?.future,
        ),
        CupertinoMediaSection.featured => _repository.recommendedItems(
          source,
          abortTrigger: abort?.future,
        ),
        CupertinoMediaSection.latest => _repository.latestItems(
          source,
          abortTrigger: abort?.future,
        ),
        CupertinoMediaSection.libraries => _repository.libraries(
          source,
          abortTrigger: abort?.future,
        ),
      };
      if (_disposed || abort != _abort) return;
      sections[section] = AsyncSnapshot.withData(ConnectionState.done, items);
      _notifySection(section);
      if (section == CupertinoMediaSection.libraries) {
        session.reportLibraryAccess(source, authorized: true);
        await Future.wait(items.map(_loadLibrary));
      }
      return;
    } catch (error, stack) {
      if (_disposed || abort != _abort) return;
      if (section == CupertinoMediaSection.libraries &&
          error is MediaServerException && error.statusCode == 401) {
        session.reportLibraryAccess(source, authorized: false);
      }
      if (previous != null) {
        sections[section] = AsyncSnapshot.withData(
          ConnectionState.done,
          previous,
        );
        refreshErrors[section] = error;
      } else {
        sections[section] = AsyncSnapshot.withError(
          ConnectionState.done,
          error,
          stack,
        );
      }
    }
    _notifySection(section);
  }

  Future<void> _loadLibrary(MediaItem library) async {
    final source = server;
    if (source == null || _disposed) return;
    final abort = _abort;
    final previous = libraryPages[library.id]?.data;
    libraryRefreshErrors.remove(library.id);
    libraryPages[library.id] = previous == null
        ? const AsyncSnapshot.waiting()
        : AsyncSnapshot.withData(ConnectionState.waiting, previous);
    _notifyLibrary(library.id);
    try {
      final page = await _repository.items(
        source,
        library.id,
        includeItemTypes: switch (library.collectionType) {
          'movies' => 'Movie',
          'tvshows' => 'Series',
          'music' => 'MusicAlbum',
          _ => 'Movie,Series',
        },
        sortBy: 'DateCreated',
        descending: true,
        limit: 12,
        abortTrigger: abort?.future,
      );
      if (_disposed || abort != _abort) return;
      libraryPages[library.id] = AsyncSnapshot.withData(
        ConnectionState.done,
        page,
      );
    } catch (error, stack) {
      if (_disposed || abort != _abort) return;
      libraryPages[library.id] = previous == null
          ? AsyncSnapshot.withError(ConnectionState.done, error, stack)
          : AsyncSnapshot.withData(ConnectionState.done, previous);
      if (previous != null) libraryRefreshErrors[library.id] = error;
    }
    _notifyLibrary(library.id);
  }

  Future<void> reloadLibrary(MediaItem library) => _loadLibrary(library);

  void _onSummaryChanged() {
    if (_disposed) return;
    _summarySignal.notifyListeners();
    notifyListeners();
  }

  void _notifyStructure() {
    if (_disposed) return;
    _structureSignal.notifyListeners();
    notifyListeners();
  }

  void _notifySection(CupertinoMediaSection section) {
    if (_disposed) return;
    (_sectionSignals[section] ??= ChangeNotifier()).notifyListeners();
    notifyListeners();
  }

  void _notifyLibrary(String libraryId) {
    if (_disposed) return;
    (_librarySignals[libraryId] ??= ChangeNotifier()).notifyListeners();
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    session.removeListener(_syncServer);
    _abort?.complete();
    summary?.dispose();
    _repository.dispose();
    _structureSignal.dispose();
    _summarySignal.dispose();
    for (final signal in _sectionSignals.values) {
      signal.dispose();
    }
    for (final signal in _librarySignals.values) {
      signal.dispose();
    }
    super.dispose();
  }
}
