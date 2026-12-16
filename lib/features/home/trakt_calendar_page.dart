import 'dart:convert';

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart' show setEquals;
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import '../../app/cove_cupertino_design.dart';
import '../../app/cove_feedback.dart';
import '../../app/cove_localizations.dart';
import '../../app/cove_modal.dart';
import '../../app/router.dart';
import '../../core/trakt/trakt_service.dart';
import '../../core/storage/app_preferences.dart';
import '../../core/network/cove_http_client.dart';
import '../../core/network/cove_user_agent.dart';
import '../library/tmdb_api.dart';
import 'cupertino_home_components.dart';
import 'tvmaze_calendar_client.dart';

class CalendarServerShows {
  const CalendarServerShows({required this.shows, required this.failedSources});

  final List<TraktTrackedShow> shows;
  final int failedSources;
}

class TraktCalendarPage extends StatelessWidget {
  const TraktCalendarPage({
    super.key,
    required this.trakt,
    required this.preferences,
  });

  final TraktService trakt;
  final AppPreferences preferences;

  @override
  Widget build(BuildContext context) => CoveCupertinoPage(
    title: '追更',
    role: CoveCupertinoPageRole.standard,
    children: [TraktCalendarView(trakt: trakt, preferences: preferences)],
  );
}

class TraktCalendarView extends StatefulWidget {
  const TraktCalendarView({
    super.key,
    required this.trakt,
    required this.preferences,
    this.serverShows,
    this.playLibraryEpisode,
  });

  final TraktService trakt;
  final AppPreferences preferences;
  final Future<CalendarServerShows> Function(bool forceRefresh)? serverShows;
  final Future<void> Function(TraktEpisode episode, bool Function() isCurrent)?
      playLibraryEpisode;

  @override
  State<TraktCalendarView> createState() => TraktCalendarViewState();
}

class TraktCalendarViewState extends State<TraktCalendarView> {
  late DateTime _selectedDate;
  Future<List<TraktCalendarEntry>>? _request;
  Future<List<TraktCalendarEntry>>? _localizedRequest;
  Future<Map<int, List<_BangumiScheduleItem>>>? _bangumiRequest;
  late final http.Client _bangumiClient;
  late final TmdbClient _tmdb;
  late final TvmazeCalendarClient _tvmaze;
  final Map<String, Future<List<TmdbCalendarEpisode>>> _tmdbCalendarCache = {};
  final Map<int, Future<List<TvmazeCalendarEpisode>>> _tvmazeCalendarCache = {};
  final Map<int, Future<List<TraktEpisode>>> _bangumiEpisodeCache = {};
  Future<void> _bangumiRequestSlot = Future<void>.value();
  Set<int> _bangumiDatedSubjects = const {};
  var _language = 'zh-CN';
  bool _expanded = false;
  bool _storageReady = false;
  bool? _requestUsesAccount;
  late bool _lastHideWatched;
  late bool _lastBangumiEnabled;
  late String _lastPublicTraktUsername;
  late Set<CalendarServerSource> _lastServerSources;
  late String _lastTmdbToken;
  Object? _storageError;
  Object? _calendarLoadError;
  int _tmdbFailures = 0;
  int _tvmazeFailures = 0;
  int _bangumiFailures = 0;
  int _serverSourceFailures = 0;
  bool _traktListUnavailable = false;
  bool _watchedProgressUnavailable = false;
  bool _enrichingCalendar = false;
  int _calendarGeneration = 0;
  TraktEpisode? _openingLibraryEpisode;

  Future<void> _openLibraryEpisode(TraktEpisode episode) async {
    final play = widget.playLibraryEpisode;
    if (play == null || _openingLibraryEpisode != null) return;
    final date = _selectedDate;
    setState(() => _openingLibraryEpisode = episode);
    try {
      await play(episode, () => mounted && _selectedDate == date);
    } finally {
      if (mounted) setState(() => _openingLibraryEpisode = null);
    }
  }

  @override
  void initState() {
    super.initState();
    _selectedDate = _dateOnly(DateTime.now());
    _lastHideWatched = widget.preferences.calendarHideWatched;
    _lastBangumiEnabled = widget.preferences.calendarBangumiEnabled;
    _lastPublicTraktUsername = widget.preferences.calendarPublicTraktUsername;
    _lastServerSources = widget.preferences.calendarServerSources;
    _lastTmdbToken = widget.preferences.tmdbReadAccessToken;
    _bangumiClient = CoveNetworkSecurity.createClient(
      service: CoveNetworkService.metadata,
    );
    if (_lastBangumiEnabled) _reloadBangumi();
    _tmdb = TmdbClient(
      token: widget.preferences.tmdbReadAccessToken,
      preferences: widget.preferences,
    );
    _tvmaze = TvmazeCalendarClient();
    widget.trakt.addListener(_onTraktChanged);
    widget.preferences.addListener(_onCalendarPreferencesChanged);
    _initialize();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final language = context.l10n.isEnglish ? 'en-US' : 'zh-CN';
    if (_language == language) return;
    _language = language;
    final request = _request;
    if (request != null) {
      _localizedRequest = _localize(
        request,
        date: _selectedDate,
        language: language,
      );
    }
  }

  Future<void> _initialize() async {
    try {
      await widget.trakt.load();
      if (!mounted) return;
      setState(() {
        _storageReady = true;
        _storageError = null;
        _reload();
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _storageError = error);
    }
  }

  void _onTraktChanged() {
    if (!mounted) return;
    if (_storageReady && _requestUsesAccount != widget.trakt.connected) {
      setState(_reload);
    } else {
      setState(() {});
    }
  }

  bool _dateInRange(DateTime date) {
    final today = _dateOnly(DateTime.now());
    return !date.isBefore(
          today.subtract(Duration(days: widget.preferences.calendarPastDays)),
        ) &&
        !date.isAfter(
          today.add(Duration(days: widget.preferences.calendarFutureDays)),
        );
  }

  void _onCalendarPreferencesChanged() {
    if (!mounted) return;
    if (_lastTmdbToken != widget.preferences.tmdbReadAccessToken) {
      _lastTmdbToken = widget.preferences.tmdbReadAccessToken;
      _tmdbCalendarCache.clear();
      setState(_reload);
      return;
    }
    if (_lastBangumiEnabled != widget.preferences.calendarBangumiEnabled) {
      _lastBangumiEnabled = widget.preferences.calendarBangumiEnabled;
      if (_lastBangumiEnabled) _reloadBangumi();
      setState(_reload);
      return;
    }
    if (_lastPublicTraktUsername !=
        widget.preferences.calendarPublicTraktUsername) {
      _lastPublicTraktUsername = widget.preferences.calendarPublicTraktUsername;
      setState(_reload);
      return;
    }
    if (!setEquals(
      _lastServerSources,
      widget.preferences.calendarServerSources,
    )) {
      _lastServerSources = widget.preferences.calendarServerSources;
      setState(() => _reload(forceRefresh: true));
      return;
    }
    if (_lastHideWatched != widget.preferences.calendarHideWatched) {
      _lastHideWatched = widget.preferences.calendarHideWatched;
      setState(_reload);
      return;
    }
    final today = _dateOnly(DateTime.now());
    final earliest = today.subtract(
      Duration(days: widget.preferences.calendarPastDays),
    );
    final latest = today.add(
      Duration(days: widget.preferences.calendarFutureDays),
    );
    if (_selectedDate.isBefore(earliest) || _selectedDate.isAfter(latest)) {
      _selectDate(_selectedDate.isBefore(earliest) ? earliest : latest);
    } else {
      setState(() {});
    }
  }

  void _reload({bool forceRefresh = false}) {
    if (forceRefresh) {
      _tmdbCalendarCache.clear();
      _tvmazeCalendarCache.clear();
      _bangumiEpisodeCache.clear();
    }
    final generation = ++_calendarGeneration;
    _tmdbFailures = 0;
    _tvmazeFailures = 0;
    _bangumiFailures = 0;
    _bangumiDatedSubjects = const {};
    _serverSourceFailures = 0;
    _traktListUnavailable = false;
    _calendarLoadError = null;
    _watchedProgressUnavailable = false;
    _enrichingCalendar = false;
    final hasTraktSource =
        widget.trakt.config.traktClientId.isNotEmpty &&
        (widget.trakt.connected ||
            widget.preferences.calendarPublicTraktUsername.isNotEmpty);
    final hasServerSource =
        widget.serverShows != null &&
        widget.preferences.calendarServerSources.isNotEmpty;
    if (!_storageReady ||
        (!hasTraktSource &&
            !hasServerSource &&
            !widget.preferences.calendarBangumiEnabled)) {
      _requestUsesAccount = widget.trakt.connected;
      _request = null;
      _localizedRequest = null;
      return;
    }
    _requestUsesAccount = widget.trakt.connected;
    final start = _startOfWeek(_selectedDate);
    final request = hasTraktSource && widget.trakt.connected
        ? widget.trakt.calendarEntries(
            start.subtract(const Duration(days: 7)),
            mine: true,
            days: 21,
            forceRefresh: forceRefresh,
            watchedDate: widget.preferences.calendarHideWatched
                ? _selectedDate
                : null,
          )
        : Future<List<TraktCalendarEntry>>.value(const []);
    _request = request;
    _localizedRequest = _localize(
      request,
      date: _selectedDate,
      language: _language,
    );
    _enrichingCalendar = true;
    _mergeCalendar(
      request,
      start: start,
      forceRefresh: forceRefresh,
      generation: generation,
    ).then(
      (entries) {
        if (!mounted || generation != _calendarGeneration) return;
        setState(() {
          _enrichingCalendar = false;
          _request = Future.value(entries);
          _localizedRequest = _localize(
            _request!,
            date: _selectedDate,
            language: _language,
          );
        });
      },
      onError: (Object error) {
        if (!mounted || generation != _calendarGeneration) return;
        setState(() {
          _enrichingCalendar = false;
          _calendarLoadError = error;
        });
      },
    );
  }

  Future<List<TraktCalendarEntry>> _mergeCalendar(
    Future<List<TraktCalendarEntry>> request, {
    required DateTime start,
    required bool forceRefresh,
    required int generation,
  }) async {
    final entries = await request;
    final end = start.add(const Duration(days: 6));
    final trackedByTmdb = <int, TraktTrackedShow>{};
    var traktUnavailable = false;
    var serverFailures = 0;
    if (widget.trakt.config.traktClientId.isNotEmpty &&
        (widget.trakt.connected ||
            widget.preferences.calendarPublicTraktUsername.isNotEmpty)) {
      try {
        final traktShows = widget.trakt.connected
            ? await widget.trakt.trackedShows(forceRefresh: forceRefresh)
            : await widget.trakt.publicTrackedShows(
                widget.preferences.calendarPublicTraktUsername,
                forceRefresh: forceRefresh,
              );
        for (final show in traktShows) {
          trackedByTmdb[show.tmdbId] = show;
        }
      } on Object {
        traktUnavailable = true;
        if (widget.serverShows == null ||
            widget.preferences.calendarServerSources.isEmpty) {
          rethrow;
        }
      }
    }
    if (widget.serverShows != null &&
        widget.preferences.calendarServerSources.isNotEmpty) {
      final local = await widget.serverShows!(forceRefresh);
      serverFailures = local.failedSources;
      for (final show in local.shows) {
        final existing = trackedByTmdb[show.tmdbId];
        if (existing == null) {
          trackedByTmdb[show.tmdbId] = show;
        } else if (existing.tvdbId == null && show.tvdbId != null) {
          trackedByTmdb[show.tmdbId] = TraktTrackedShow(
            tmdbId: existing.tmdbId,
            traktId: existing.traktId,
            title: existing.title,
            year: existing.year,
            tvdbId: show.tvdbId,
          );
        }
      }
    }
    final tracked = trackedByTmdb.values.toList(growable: false);
    final progress = <int, TraktShowProgress>{
      for (final entry in entries)
        if (entry.episode.showTraktId != null && entry.progress != null)
          entry.episode.showTraktId!: entry.progress!,
    };
    var progressFailed = false;
    if (widget.trakt.connected) {
      try {
        progress.addAll(
          await widget.trakt.watchedProgress(forceRefresh: forceRefresh),
        );
      } on Object {
        progressFailed = true;
      }
    }
    final existing = {
      for (final entry in entries)
        '${entry.episode.showId}:${entry.episode.season}:${entry.episode.number}',
    };
    final supplements = <TraktCalendarEntry>[];
    var tmdbFailed = 0;
    var tvmazeFailed = 0;
    var next = 0;
    Future<void> loadNext() async {
      while (next < tracked.length) {
        final show = tracked[next++];
        if (widget.trakt.connected &&
            widget.preferences.calendarHideWatched &&
            progressFailed &&
            (show.traktId == null || !progress.containsKey(show.traktId))) {
          continue;
        }
        var hasTmdbEpisodes = false;
        var tmdbError = false;
        if (_tmdb.isConfigured) {
          try {
            final cacheKey = '${show.tmdbId}:${start.toIso8601String()}';
            final episodes = await (_tmdbCalendarCache[cacheKey] ??= _tmdb
                .calendarEpisodesForShow(show.tmdbId, start, end));
            hasTmdbEpisodes = episodes.isNotEmpty;
            for (final item in episodes) {
              final key =
                  '${show.tmdbId}:${item.season}:${item.episode.number}';
              if (!existing.add(key)) continue;
              supplements.add(
                TraktCalendarEntry(
                  progress: show.traktId == null
                      ? null
                      : progress[show.traktId],
                  episode: TraktEpisode(
                    showId: show.tmdbId,
                    showTraktId: show.traktId,
                    showTitle: item.showTitle.isEmpty
                        ? show.title
                        : item.showTitle,
                    showYear: show.year,
                    overview: item.episode.overview ?? '',
                    rating: item.episode.rating,
                    title: item.episode.name,
                    season: item.season,
                    number: item.episode.number,
                    firstAired: item.day,
                    episodeType: '',
                    source: 'TMDB',
                    hasExactAirTime: false,
                  ),
                ),
              );
            }
          } on Object {
            tmdbError = true;
          }
        }
        if (hasTmdbEpisodes || show.tvdbId == null) {
          if (tmdbError) tmdbFailed++;
          continue;
        }
        try {
          final episodes = await (_tvmazeCalendarCache[show.tvdbId!] ??= _tvmaze
              .episodesForTvdb(show.tvdbId!));
          for (final item in episodes) {
            if (item.firstAired.isBefore(start) ||
                !item.firstAired.isBefore(end.add(const Duration(days: 1)))) {
              continue;
            }
            final key = '${show.tmdbId}:${item.season}:${item.number}';
            if (!existing.add(key)) continue;
            supplements.add(
              TraktCalendarEntry(
                progress: show.traktId == null ? null : progress[show.traktId],
                episode: TraktEpisode(
                  showId: show.tmdbId,
                  showTraktId: show.traktId,
                  showTitle: show.title,
                  showYear: show.year,
                  overview: '',
                  rating: null,
                  title: item.title,
                  season: item.season,
                  number: item.number,
                  firstAired: item.firstAired,
                  episodeType: '',
                  source: 'TVmaze',
                  hasExactAirTime: item.hasExactAirTime,
                ),
              ),
            );
          }
        } on Object {
          tvmazeFailed++;
          if (tmdbError) tmdbFailed++;
        }
      }
    }

    await Future.wait(
      List.generate(tracked.length.clamp(0, 4), (_) => loadNext()),
    );
    var bangumiFailed = 0;
    final datedSubjects = <int>{};
    final selectedDay = _selectedDate;
    if (widget.preferences.calendarBangumiEnabled &&
        _sameDay(start, _startOfWeek(DateTime.now()))) {
      try {
        final schedule = await _bangumiRequest!;
        final subjects = schedule[selectedDay.weekday] ?? const [];
        var subjectIndex = 0;
        Future<void> loadBangumi() async {
          while (subjectIndex < subjects.length) {
            final subject = subjects[subjectIndex++];
            try {
              final episodes = await (_bangumiEpisodeCache[subject.id] ??=
                  _loadBangumiEpisodes(subject));
              for (final episode in episodes) {
                if (!_sameDay(episode.firstAired, selectedDay)) continue;
                datedSubjects.add(subject.id);
                supplements.add(TraktCalendarEntry(episode: episode));
              }
            } on Object {
              _bangumiEpisodeCache.remove(subject.id);
              bangumiFailed++;
            }
          }
        }

        await Future.wait(
          List.generate(subjects.length.clamp(0, 3), (_) => loadBangumi()),
        );
      } on Object {
        bangumiFailed++;
      }
    }
    if (mounted && generation == _calendarGeneration) {
      setState(() {
        _tmdbFailures = tmdbFailed;
        _tvmazeFailures = tvmazeFailed;
        _bangumiFailures = bangumiFailed;
        _bangumiDatedSubjects = datedSubjects;
        _traktListUnavailable = traktUnavailable;
        _serverSourceFailures = serverFailures;
        _watchedProgressUnavailable =
            progressFailed && widget.preferences.calendarHideWatched;
      });
    }
    return [...entries, ...supplements]..sort(
      (left, right) =>
          left.episode.firstAired.compareTo(right.episode.firstAired),
    );
  }

  Future<void> _openTraktAccount() async {
    await Navigator.of(context).pushNamed(AppRoutes.traktAccount);
    if (mounted) setState(_reload);
  }

  Future<List<TraktCalendarEntry>> _localize(
    Future<List<TraktCalendarEntry>> request, {
    required DateTime date,
    required String language,
  }) async {
    final entries = await request;
    if (language.startsWith('en')) return entries;

    final targets = <int, _CalendarLocalizationTarget>{};
    for (final entry in entries) {
      final episode = entry.episode;
      if (episode.source != 'Trakt') continue;
      if (!_sameDay(episode.firstAired, date)) continue;
      final traktId = episode.showTraktId;
      if (traktId == null) continue;
      targets
          .putIfAbsent(
            traktId,
            () => _CalendarLocalizationTarget(tmdbId: episode.showId),
          )
          .seasons
          .add(episode.season);
    }

    final shows = targets.entries.toList(growable: false);
    final showValues = <int, TraktLocalizedText?>{};
    final seasonValues = <String, Map<int, TmdbLocalizedText>>{};
    var nextShow = 0;
    Future<void> localizeNext() async {
      while (nextShow < shows.length) {
        final show = shows[nextShow++];
        try {
          showValues[show.key] = await widget.trakt.localizedShow(
            show.key,
            language: 'zh',
            country: 'cn',
          );
        } on Object {
          showValues[show.key] = null;
        }
        final tmdbId = show.value.tmdbId;
        if (!_tmdb.isConfigured || tmdbId == null) continue;
        for (final season in show.value.seasons) {
          try {
            seasonValues['$tmdbId:$season'] = await _tmdb.localizedSeason(
              tmdbId,
              season,
              language: language,
            );
          } on Object {
            seasonValues['$tmdbId:$season'] = const {};
          }
        }
      }
    }

    final workerCount = shows.length < 4 ? shows.length : 4;
    await Future.wait(List.generate(workerCount, (_) => localizeNext()));

    return entries
        .map((entry) {
          final episode = entry.episode;
          if (episode.source != 'Trakt' ||
              !_sameDay(episode.firstAired, date)) {
            return entry;
          }
          final tmdbId = episode.showId;
          final localizedEpisode = tmdbId == null
              ? null
              : seasonValues['$tmdbId:${episode.season}']?[episode.number];
          final localizedShow = episode.showTraktId == null
              ? null
              : showValues[episode.showTraktId];
          final localized = episode.copyWithLocalized(
            showTitle: _preferred(localizedShow?.title, episode.showTitle),
            title: _preferred(localizedEpisode?.title, '第 ${episode.number} 集'),
            overview: _preferred(
              localizedEpisode?.overview,
              localizedShow?.overview ?? '',
            ),
          );
          return TraktCalendarEntry(
            progress: entry.progress,
            episode: localized,
          );
        })
        .toList(growable: false);
  }

  String _preferred(String? localized, String fallback) {
    final value = localized?.trim();
    return value == null || value.isEmpty ? fallback : value;
  }

  Future<void> refresh() async {
    if (widget.preferences.calendarBangumiEnabled) _reloadBangumi();
    if (!_storageReady) {
      await _initialize();
      return;
    }
    setState(() => _reload(forceRefresh: true));
    try {
      await _request;
    } on Object {
      // 错误由当前页面的错误状态显示。
    }
  }

  void _selectDate(DateTime value) {
    final next = _dateOnly(value);
    if (!_dateInRange(next)) return;
    if (_sameDay(next, _selectedDate)) return;
    final sameWeek = _sameDay(_startOfWeek(next), _startOfWeek(_selectedDate));
    setState(() {
      _selectedDate = next;
      if (sameWeek &&
          _request != null &&
          !widget.preferences.calendarHideWatched &&
          !widget.preferences.calendarBangumiEnabled) {
        _localizedRequest = _localize(
          _request!,
          date: next,
          language: _language,
        );
      } else {
        _reload();
      }
    });
  }

  void _shiftPeriod(int direction) {
    _selectDate(
      _expanded
          ? _shiftMonth(_selectedDate, direction)
          : _selectedDate.add(Duration(days: 7 * direction)),
    );
  }

  @override
  void dispose() {
    widget.trakt.removeListener(_onTraktChanged);
    widget.preferences.removeListener(_onCalendarPreferencesChanged);
    _tmdb.dispose();
    _tvmaze.dispose();
    _bangumiClient.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragEnd: (details) {
          final velocity = details.primaryVelocity ?? 0;
          if (velocity.abs() < 180) return;
          _shiftPeriod(velocity < 0 ? 1 : -1);
        },
        child: _calendarSurface(context),
      ),
      const SizedBox(height: 24),
      if (widget.preferences.calendarBangumiEnabled) ...[
        _bangumiContent(context),
        const SizedBox(height: 24),
      ],
      _content(context),
    ],
  );

  Widget _calendarSurface(BuildContext context) {
    final surface = CupertinoColors.secondarySystemGroupedBackground
        .resolveFrom(context);
    final visibleDates = _expanded
        ? _monthDates(_selectedDate)
        : List.generate(
            7,
            (index) => _startOfWeek(_selectedDate).add(Duration(days: index)),
          );
    return AnimatedContainer(
      duration: CoveCupertinoTokens.transitionDuration,
      curve: Curves.easeInOutCubic,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0F000000),
            blurRadius: 14,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        children: [
          SizedBox(
            height: 34,
            child: Row(
              children: [
                Text(
                  _monthLabel(_selectedDate),
                  style: TextStyle(
                    color: CupertinoColors.label.resolveFrom(context),
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0,
                  ),
                ),
                const Spacer(),
                CupertinoButton(
                  minimumSize: const Size.square(34),
                  padding: EdgeInsets.zero,
                  onPressed: () => setState(() => _expanded = !_expanded),
                  child: Icon(
                    _expanded
                        ? CupertinoIcons.chevron_up
                        : CupertinoIcons.chevron_down,
                    size: 21,
                    color: CupertinoColors.systemGrey.resolveFrom(context),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 5),
          Row(
            children: [
              for (final weekday in const [
                '周一',
                '周二',
                '周三',
                '周四',
                '周五',
                '周六',
                '周日',
              ])
                Expanded(
                  child: Center(
                    child: Text(
                      weekday,
                      style: TextStyle(
                        color: CupertinoColors.systemGrey2.resolveFrom(context),
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          GridView.builder(
            padding: EdgeInsets.zero,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              mainAxisExtent: 47,
            ),
            itemCount: visibleDates.length,
            itemBuilder: (context, index) => _dayButton(
              context,
              visibleDates[index],
              dimmed:
                  _expanded && visibleDates[index].month != _selectedDate.month,
            ),
          ),
        ],
      ),
    );
  }

  Widget _dayButton(
    BuildContext context,
    DateTime date, {
    required bool dimmed,
  }) {
    final selected = _sameDay(date, _selectedDate);
    final available = _dateInRange(date);
    return CupertinoButton(
      minimumSize: const Size.square(44),
      padding: const EdgeInsets.all(3),
      onPressed: available ? () => _selectDate(date) : null,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: selected
              ? CupertinoColors.systemBackground.resolveFrom(context)
              : const Color(0x00000000),
          shape: BoxShape.circle,
        ),
        child: SizedBox.expand(
          child: Center(
            child: Text(
              '${date.day}',
              style: TextStyle(
                color: !available
                    ? CupertinoColors.systemGrey4.resolveFrom(context)
                    : selected
                    ? CoveCupertinoColors.selectionAccent(context)
                    : dimmed
                    ? CupertinoColors.systemGrey3.resolveFrom(context)
                    : CupertinoColors.label.resolveFrom(context),
                fontSize: 18,
                fontWeight: FontWeight.w600,
                letterSpacing: 0,
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _reloadBangumi() {
    _bangumiRequest = _loadBangumiSchedule();
    _bangumiRequest!.ignore();
  }

  Future<Map<int, List<_BangumiScheduleItem>>> _loadBangumiSchedule() async {
    final response = await _bangumiClient
        .get(
          Uri.parse('https://api.bgm.tv/calendar'),
          headers: withCovePlayerUserAgent(),
        )
        .timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw StateError('Bangumi 返回 HTTP ${response.statusCode}');
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! List) throw const FormatException('Bangumi 日历响应无效');
    final schedule = <int, List<_BangumiScheduleItem>>{};
    for (final day in decoded) {
      if (day is! Map || day['weekday'] is! Map || day['items'] is! List) {
        throw const FormatException('Bangumi 日历响应无效');
      }
      final weekday = (day['weekday'] as Map)['id'];
      if (weekday is! int || weekday < 1 || weekday > 7) {
        throw const FormatException('Bangumi 日历星期无效');
      }
      final items = <_BangumiScheduleItem>[];
      for (final raw in day['items'] as List) {
        if (raw is! Map || raw['id'] is! int) continue;
        final title = (raw['name_cn'] as String?)?.trim();
        final fallback = (raw['name'] as String?)?.trim();
        final name = title?.isNotEmpty == true ? title! : fallback ?? '';
        if (name.isNotEmpty) {
          items.add(_BangumiScheduleItem(raw['id'] as int, name));
        }
      }
      schedule[weekday] = List.unmodifiable(items);
    }
    return Map.unmodifiable(schedule);
  }

  Future<List<TraktEpisode>> _loadBangumiEpisodes(
    _BangumiScheduleItem subject,
  ) async {
    final episodes = <TraktEpisode>[];
    var offset = 0;
    while (true) {
      final slot = _bangumiRequestSlot;
      _bangumiRequestSlot = slot.then(
        (_) => Future<void>.delayed(const Duration(milliseconds: 550)),
      );
      await slot;
      final response = await _bangumiClient
          .get(
            Uri.https('api.bgm.tv', '/v0/episodes', {
              'subject_id': '${subject.id}',
              'limit': '100',
              'offset': '$offset',
            }),
            headers: withCovePlayerUserAgent(),
          )
          .timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) {
        throw StateError('Bangumi 分集返回 HTTP ${response.statusCode}');
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! Map ||
          decoded['data'] is! List ||
          decoded['total'] is! int) {
        throw const FormatException('Bangumi 分集响应无效');
      }
      final page = decoded['data'] as List;
      for (final raw in page) {
        if (raw is! Map || raw['type'] != 0) continue;
        final date = DateTime.tryParse(raw['airdate'] as String? ?? '');
        final number =
            (raw['ep'] as num?)?.toInt() ?? (raw['sort'] as num?)?.toInt();
        if (date == null || number == null || number <= 0) continue;
        final chinese = (raw['name_cn'] as String?)?.trim() ?? '';
        final original = (raw['name'] as String?)?.trim() ?? '';
        episodes.add(
          TraktEpisode(
            showId: null,
            showTraktId: null,
            showTitle: subject.title,
            showYear: date.year,
            overview: '',
            rating: null,
            title: chinese.isNotEmpty ? chinese : original,
            season: 1,
            number: number,
            firstAired: date,
            episodeType: '',
            source: 'Bangumi',
            sourceItemId: subject.id,
            hasExactAirTime: false,
          ),
        );
      }
      offset += page.length;
      if (page.isEmpty || offset >= (decoded['total'] as int)) break;
    }
    return List.unmodifiable(episodes);
  }

  Widget _bangumiContent(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        'Bangumi 周播节目',
        style: CoveCupertinoTypography.body(context)
            .copyWith(fontSize: 18, fontWeight: FontWeight.w600),
      ),
      const SizedBox(height: 4),
      Text('未核实具体分集日期的节目', style: CoveCupertinoTypography.metadata(context)),
      const SizedBox(height: 10),
      if (!_sameDay(_startOfWeek(_selectedDate), _startOfWeek(DateTime.now())))
        const Text('Bangumi 仅提供本周节目表')
      else
        FutureBuilder<Map<int, List<_BangumiScheduleItem>>>(
          future: _bangumiRequest,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(
                child: CupertinoActivityIndicator(radius: 12),
              );
            }
            if (snapshot.hasError) {
              return CupertinoButton(
                padding: EdgeInsets.zero,
                onPressed: () => setState(() {
                  _reloadBangumi();
                  _reload(forceRefresh: true);
                }),
                child: const Text('Bangumi 放送表加载失败，重试'),
              );
            }
            final items = (snapshot.data?[_selectedDate.weekday] ?? const [])
                .where((item) => !_bangumiDatedSubjects.contains(item.id))
                .toList(growable: false);
            if (items.isEmpty) {
              return Text(
                (snapshot.data?[_selectedDate.weekday] ?? const []).isEmpty
                    ? '这一天没有放送节目'
                    : '这一天的分集已显示在时间线',
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final item in items)
                  CupertinoButton(
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    onPressed: () => _openBangumiSubject(item.id),
                    child: Text(
                      item.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
            );
          },
        ),
    ],
  );

  Future<void> _openBangumiSubject(int subjectId) async {
    try {
      final opened = await launchUrl(
        Uri.parse('https://bgm.tv/subject/$subjectId'),
        mode: LaunchMode.externalApplication,
      );
      if (!opened && mounted) showCoveFeedback(context, '无法打开 Bangumi 节目详情');
    } on Object {
      if (mounted) showCoveFeedback(context, '无法打开 Bangumi 节目详情');
    }
  }

  Widget _content(BuildContext context) {
    final hasServerSource =
        widget.serverShows != null &&
        widget.preferences.calendarServerSources.isNotEmpty;
    if (widget.trakt.config.traktClientId.isEmpty &&
        !hasServerSource &&
        !widget.preferences.calendarBangumiEnabled) {
      return _status(
        context,
        icon: CupertinoIcons.exclamationmark_triangle,
        message: '当前构建未配置 Trakt',
      );
    }
    if (_storageError != null) {
      return _status(
        context,
        icon: CupertinoIcons.exclamationmark_circle,
        message: 'Trakt 数据读取失败',
        detail: _errorText(_storageError!),
        onRetry: _initialize,
      );
    }
    if (!_storageReady) {
      return const SizedBox(
        height: 260,
        child: Center(child: CupertinoActivityIndicator(radius: 14)),
      );
    }
    if (!widget.trakt.connected &&
        widget.preferences.calendarPublicTraktUsername.isEmpty &&
        !hasServerSource &&
        !widget.preferences.calendarBangumiEnabled) {
      return _status(
        context,
        icon: CupertinoIcons.person_crop_circle_badge_plus,
        message: '连接 Trakt 后查看追更',
        detail: '这里只显示你在 Trakt 关注的剧集与播出日历',
        onRetry: _openTraktAccount,
        actionLabel: '连接 Trakt',
      );
    }
    if (_calendarLoadError != null) {
      return _status(
        context,
        icon: CupertinoIcons.exclamationmark_circle,
        message: '公开 Trakt 列表加载失败',
        detail: _errorText(_calendarLoadError!),
        onRetry: refresh,
      );
    }
    if (_request == null) {
      return const SizedBox(
        height: 260,
        child: Center(child: CupertinoActivityIndicator(radius: 14)),
      );
    }
    return FutureBuilder<List<TraktCalendarEntry>>(
      future: _localizedRequest ?? _request,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const SizedBox(
            height: 260,
            child: Center(child: CupertinoActivityIndicator(radius: 14)),
          );
        }
        if (snapshot.hasError) {
          return _status(
            context,
            icon: CupertinoIcons.exclamationmark_circle,
            message: '日历加载失败',
            detail: _errorText(snapshot.error!),
            onRetry: refresh,
          );
        }
        final dailyEntries = (snapshot.data ?? const <TraktCalendarEntry>[])
            .where((item) => _sameDay(item.episode.firstAired, _selectedDate))
            .toList(growable: false);
        final episodes = dailyEntries
            .where(
              (item) => !widget.preferences.calendarHiddenShows.containsKey(
                item.episode.showTraktId,
              ),
            )
            .where(
              (item) =>
                  !widget.preferences.calendarHideWatched || !item.isWatched,
            )
            .toList(growable: false);
        if (episodes.isEmpty) {
          return _status(
            context,
            icon: CupertinoIcons.doc_text,
            message: dailyEntries.isEmpty ? '暂无内容' : '这一天没有符合筛选的剧集',
            detail: _enrichingCalendar ? '正在核对播出日期' : _calendarWarningText,
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_enrichingCalendar)
              Text(
                '正在核对播出日期',
                style: CoveCupertinoTypography.metadata(context),
              ),
            if (_calendarWarningText != null)
              Text(
                _calendarWarningText!,
                style: CoveCupertinoTypography.metadata(context),
              ),
            _timeline(context, episodes),
          ],
        );
      },
    );
  }

  Widget _timeline(BuildContext context, List<TraktCalendarEntry> episodes) {
    final groups = <String, List<TraktCalendarEntry>>{};
    for (final entry in episodes) {
      final time = entry.episode.hasExactAirTime
          ? _timeLabel(entry.episode.firstAired)
          : '时间待定 · ${entry.episode.source}';
      groups.putIfAbsent(time, () => []).add(entry);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final group in groups.entries) ...[
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              group.key,
              style: TextStyle(
                color: CupertinoColors.secondaryLabel.resolveFrom(context),
                fontSize: 13,
                fontWeight: FontWeight.w600,
                letterSpacing: 0,
              ),
            ),
          ),
          for (var index = 0; index < group.value.length; index++)
            _episodeRow(
              context,
              group.value[index],
              last: index == group.value.length - 1,
            ),
          const SizedBox(height: 14),
        ],
      ],
    );
  }

  String? get _calendarWarningText {
    final issues = <String>[
      if (_tmdbFailures < 0) '播出日期补充失败，请重试',
      if (_tmdbFailures > 0) 'TMDB 有 $_tmdbFailures 部剧集未能核实日期',
      if (_traktListUnavailable) 'Trakt 追看列表读取失败',
      if (_tvmazeFailures > 0) 'TVmaze 有 $_tvmazeFailures 部剧集未能核实日期',
      if (_bangumiFailures > 0) 'Bangumi 有 $_bangumiFailures 部番剧未能核实分集日期',
      if (_serverSourceFailures > 0) '有 $_serverSourceFailures 个服务器来源未能读取',
      if (_watchedProgressUnavailable) '观看状态读取失败，未纳入状态未知的 TMDB 分集',
      if (!widget.trakt.connected &&
          widget.preferences.calendarPublicTraktUsername.isNotEmpty &&
          widget.preferences.calendarHideWatched)
        '公开 Trakt 用户名无法判断逐集已看状态',
    ];
    return issues.isEmpty ? null : issues.join('；');
  }

  Widget _episodeRow(
    BuildContext context,
    TraktCalendarEntry entry, {
    required bool last,
  }) {
    final episode = entry.episode;
    final metadata = [
      if (episode.source == 'Bangumi')
        '第 ${episode.number} 集'
      else
        'S${episode.season.toString().padLeft(2, '0')}E${episode.number.toString().padLeft(2, '0')}',
      if (episode.title.isNotEmpty) episode.title,
      if (episode.showYear != null) '${episode.showYear}',
      if (episode.rating != null) episode.rating!.toStringAsFixed(1),
    ].join('  ·  ');
    final progress = entry.progress;
    final canFindLibraryEpisode = widget.playLibraryEpisode != null &&
        episode.showId != null &&
        episode.showId! > 0 &&
        episode.number > 0;
    return GestureDetector(
      onTap: episode.source == 'Bangumi' && episode.sourceItemId != null
          ? () => _openBangumiSubject(episode.sourceItemId!)
          : null,
      onLongPress: episode.showTraktId == null
          ? null
          : () => _hideShow(episode.showTraktId!, episode.showTitle),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 22,
              child: Column(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: CoveCupertinoColors.selectionAccent(context),
                      shape: BoxShape.circle,
                    ),
                  ),
                  if (!last)
                    Expanded(
                      child: Container(
                        width: 1,
                        color: CupertinoColors.separator.resolveFrom(context),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 15),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            episode.showTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: CoveCupertinoTypography.body(context)
                                .copyWith(fontSize: 16),
                          ),
                        ),
                        if (entry.isNextEpisode)
                          _badge(
                            context,
                            '下一集未看',
                            CoveCupertinoColors.selectionAccent(context),
                          ),
                        if (episode.hasExactAirTime &&
                            !entry.isNextEpisode &&
                            entry.isUpcoming)
                          _badge(context, '待播', CupertinoColors.systemOrange),
                        if (episode.isPremiere)
                          _badge(context, '新剧', CupertinoColors.systemGreen),
                        if (episode.isSeasonFinale)
                          _badge(context, '季终', CupertinoColors.systemOrange),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      metadata,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: CoveCupertinoTypography.metadata(context)
                          .copyWith(fontSize: 13),
                    ),
                    if (canFindLibraryEpisode)
                      CupertinoButton(
                        padding: EdgeInsets.zero,
                        sizeStyle: CupertinoButtonSize.small,
                        onPressed: _openingLibraryEpisode == null
                            ? () => _openLibraryEpisode(episode)
                            : null,
                        child: Text(context.l10n.text(
                          identical(_openingLibraryEpisode, episode)
                              ? '正在查找本集…'
                              : '播放库内分集',
                        )),
                      ),
                    if (progress != null && progress.aired > 0) ...[
                      const SizedBox(height: 5),
                      Text(
                        '${entry.isCaughtUp ? '已追平' : '已看至'} ${progress.completed}/${progress.aired} · ${(progress.completion * 100).round()}%',
                        style: CoveCupertinoTypography.metadata(context),
                      ),
                      const SizedBox(height: 5),
                      _progressBar(context, progress.completion),
                    ],
                    if (episode.overview.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Text(
                        episode.overview,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: CoveCupertinoTypography.metadata(context),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _hideShow(int traktId, String title) async {
    final confirmed = CoveCupertinoLayout.usesAndroidStyle(context)
        ? await showCoveConfirmationDialog(
            context,
            title: context.l10n.text('从追剧日历隐藏'),
            message: title,
            confirmLabel: context.l10n.text('隐藏'),
            destructive: true,
          )
        : await _showHideSheet(title);
    if (confirmed != true || !mounted) return;
    try {
      await widget.preferences.hideCalendarShow(traktId, title);
    } on Object {
      if (mounted) {
        showCoveFeedback(
          context,
          '无法保存隐藏的剧集',
          severity: CoveFeedbackSeverity.error,
        );
      }
    }
  }

  Future<bool?> _showHideSheet(String title) => showCupertinoModalPopup<bool>(
      context: context,
      builder: (sheetContext) => CupertinoActionSheet(
        title: Text(title),
        actions: [
          CupertinoActionSheetAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.pop(sheetContext, true),
            child: const Text('从追剧日历隐藏'),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.pop(sheetContext, false),
          child: const Text('取消'),
        ),
      ),
    );

  Widget _badge(BuildContext context, String label, Color color) {
    final resolvedColor = color is CupertinoDynamicColor
        ? color.resolveFrom(context)
        : color;
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: resolvedColor.withValues(alpha: .12),
          borderRadius: BorderRadius.circular(5),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
          child: Text(
            label,
            style: TextStyle(
              color: resolvedColor,
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 0,
            ),
          ),
        ),
      ),
    );
  }

  Widget _progressBar(BuildContext context, double value) => ClipRSuperellipse(
    borderRadius: BorderRadius.circular(2),
    child: SizedBox(
      height: 4,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(color: CupertinoColors.systemGrey5.resolveFrom(context)),
          FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: value,
            child: ColoredBox(
              color: CoveCupertinoColors.selectionAccent(context),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _status(
    BuildContext context, {
    required IconData icon,
    required String message,
    String? detail,
    Future<void> Function()? onRetry,
    String actionLabel = '重试',
  }) => SizedBox(
    height: 360,
    child: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 58,
            color: CupertinoColors.systemGrey.resolveFrom(context),
          ),
          const SizedBox(height: 14),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: CupertinoColors.label.resolveFrom(context),
              fontSize: 18,
              fontWeight: FontWeight.w700,
              letterSpacing: 0,
            ),
          ),
          if (detail != null) ...[
            const SizedBox(height: 7),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text(
                detail,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: CoveCupertinoTypography.status(context),
              ),
            ),
          ],
          if (onRetry != null)
            CupertinoButton(onPressed: onRetry, child: Text(actionLabel)),
        ],
      ),
    ),
  );

  static DateTime _dateOnly(DateTime value) =>
      DateTime(value.year, value.month, value.day);

  static DateTime _startOfWeek(DateTime value) => _dateOnly(
    value.subtract(Duration(days: value.weekday - DateTime.monday)),
  );

  static bool _sameDay(DateTime left, DateTime right) =>
      left.year == right.year &&
      left.month == right.month &&
      left.day == right.day;

  static List<DateTime> _monthDates(DateTime selected) {
    final first = DateTime(selected.year, selected.month);
    final last = DateTime(selected.year, selected.month + 1, 0);
    final start = _startOfWeek(first);
    final end = _startOfWeek(last).add(const Duration(days: 6));
    return List.generate(
      end.difference(start).inDays + 1,
      (index) => start.add(Duration(days: index)),
    );
  }

  static DateTime _shiftMonth(DateTime value, int offset) {
    final month = DateTime(value.year, value.month + offset);
    final lastDay = DateTime(month.year, month.month + 1, 0).day;
    return DateTime(
      month.year,
      month.month,
      value.day > lastDay ? lastDay : value.day,
    );
  }

  static String _monthLabel(DateTime value) {
    const months = [
      '一月',
      '二月',
      '三月',
      '四月',
      '五月',
      '六月',
      '七月',
      '八月',
      '九月',
      '十月',
      '十一月',
      '十二月',
    ];
    return '${months[value.month - 1]} ${value.year}';
  }

  static String _timeLabel(DateTime value) =>
      '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';

  static String _errorText(Object error) => error
      .toString()
      .replaceFirst('Exception: ', '')
      .replaceFirst('Bad state: ', '');
}

class _BangumiScheduleItem {
  const _BangumiScheduleItem(this.id, this.title);

  final int id;
  final String title;
}

class _CalendarLocalizationTarget {
  _CalendarLocalizationTarget({required this.tmdbId});

  final int? tmdbId;
  final Set<int> seasons = {};
}
