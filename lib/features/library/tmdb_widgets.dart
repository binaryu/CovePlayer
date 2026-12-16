import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/cove_design_system.dart';
import '../../app/cove_feedback.dart';
import '../../app/cove_localizations.dart';
import '../../core/cache/cove_image_cache_manager.dart';
import '../../core/network/cove_user_agent.dart';
import 'media_brand_icons.dart';
import 'media_item.dart';
import 'tmdb_api.dart';

Future<void> openTmdbUrl(BuildContext context, Uri url) async {
  final opened = await launchUrl(url, mode: LaunchMode.externalApplication);
  if (!opened && context.mounted) {
    showCoveFeedback(
      context,
      context.l10n.text('无法打开外部链接'),
      severity: CoveFeedbackSeverity.error,
    );
  }
}

class TmdbMediaSection extends StatelessWidget {
  const TmdbMediaSection({super.key, required this.item});

  final MediaItem item;

  @override
  Widget build(BuildContext context) {
    final tmdbUrl = TmdbUrls.forMedia(item);
    final imdbUrl = TmdbUrls.forImdb(item.imdbId);
    if (tmdbUrl == null && imdbUrl == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.l10n.text('外部信息'),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 10),
          _ExternalLinkButtons(tmdbUrl: tmdbUrl, imdbUrl: imdbUrl),
        ],
      ),
    );
  }
}

class TmdbPersonSection extends StatelessWidget {
  const TmdbPersonSection({
    super.key,
    required this.person,
    this.client,
    this.showProfileImage = true,
    this.showCredits = true,
    this.showExternalLinks = true,
    this.compact = false,
  });

  final MediaPerson person;
  final TmdbClient? client;
  final bool showProfileImage;
  final bool showCredits;
  final bool showExternalLinks;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final tmdbUrl = TmdbUrls.forPerson(person);
    final imdbUrl = TmdbUrls.forPersonImdb(person.imdbId);
    if (tmdbUrl == null &&
        imdbUrl == null &&
        client?.isConfigured != true &&
        !person.hasProfileDetails) {
      return const SizedBox.shrink();
    }
    final future = client?.isConfigured == true ? client!.person(person) : null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      child: Align(
        alignment: AlignmentDirectional.topStart,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: FutureBuilder<TmdbPersonDetail?>(
            future: future,
            builder: (context, snapshot) {
              final detail = snapshot.data;
              final resolvedImdbUrl =
                  TmdbUrls.forPersonImdb(person.imdbId) ??
                  TmdbUrls.forPersonImdb(detail?.imdbId);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if ((detail != null && !snapshot.hasError) ||
                      person.hasProfileDetails)
                    _TmdbPersonDetails(
                      person: person,
                      detail: detail,
                      client: client,
                      showProfileImage: showProfileImage,
                      showCredits: showCredits,
                      compact: compact,
                    ),
                  if (showExternalLinks && detail != null && !snapshot.hasError)
                    const SizedBox(height: 24),
                  if (showExternalLinks)
                    _ExternalLinkButtons(
                      tmdbUrl: tmdbUrl,
                      imdbUrl: resolvedImdbUrl ?? imdbUrl,
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class TmdbPersonLinks extends StatelessWidget {
  const TmdbPersonLinks({super.key, required this.person, this.client});

  final MediaPerson person;
  final TmdbClient? client;

  @override
  Widget build(BuildContext context) {
    final tmdbUrl = TmdbUrls.forPerson(person);
    final imdbUrl = TmdbUrls.forPersonImdb(person.imdbId);
    if (tmdbUrl == null && imdbUrl == null) return const SizedBox.shrink();
    final future = client?.isConfigured == true ? client!.person(person) : null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 28, 20, 0),
      child: Align(
        alignment: AlignmentDirectional.topStart,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: FutureBuilder<TmdbPersonDetail?>(
            future: future,
            builder: (context, snapshot) => _ExternalLinkButtons(
              tmdbUrl: tmdbUrl,
              imdbUrl: TmdbUrls.forPersonImdb(snapshot.data?.imdbId) ?? imdbUrl,
            ),
          ),
        ),
      ),
    );
  }
}

class _TmdbPersonDetails extends StatelessWidget {
  const _TmdbPersonDetails({
    required this.person,
    required this.detail,
    this.client,
    required this.showProfileImage,
    required this.showCredits,
    required this.compact,
  });

  final MediaPerson person;
  final TmdbPersonDetail? detail;
  final TmdbClient? client;
  final bool showProfileImage;
  final bool showCredits;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    String? firstText(String? primary, String? fallback) {
      final primaryValue = primary?.trim();
      if (primaryValue?.isNotEmpty == true) return primaryValue;
      final fallbackValue = fallback?.trim();
      return fallbackValue?.isNotEmpty == true ? fallbackValue : null;
    }

    final birthday = _displayPersonDate(
      firstText(detail?.birthday, person.birthday),
    );
    final deathday = _displayPersonDate(
      firstText(detail?.deathday, person.deathday),
    );
    final placeOfBirth = firstText(detail?.placeOfBirth, person.placeOfBirth);
    final biography = firstText(detail?.biography, person.overview);
    final knownForDepartment = detail?.knownForDepartment?.trim();
    final profilePath = detail?.profilePath;
    final facts = <(String, String)>[
      if (birthday != null) (context.l10n.text('出生日期'), birthday),
      if (placeOfBirth != null) (context.l10n.text('出生地'), placeOfBirth),
      if (deathday != null) (context.l10n.text('去世日期'), deathday),
      if (knownForDepartment?.isNotEmpty == true)
        (context.l10n.text('职业'), knownForDepartment!),
    ];
    final movieCredits = (detail?.credits ?? const <TmdbCredit>[])
        .where((credit) => credit.mediaType == 'movie')
        .take(20)
        .toList(growable: false);
    final tvCredits = (detail?.credits ?? const <TmdbCredit>[])
        .where((credit) => credit.mediaType == 'tv')
        .take(20)
        .toList(growable: false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showProfileImage && profilePath != null)
          ClipRSuperellipse(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              width: double.infinity,
              height: 260,
              child: CachedNetworkImage(
                imageUrl: client?.imageUrl(profilePath) ?? tmdbImageUrl(profilePath)!,
                httpHeaders: withCovePlayerUserAgent(),
                cacheManager: CoveImageCacheManager.instance,
                fit: BoxFit.cover,
                alignment: Alignment.topCenter,
                placeholder: (_, _) => ColoredBox(
                  color: theme.colorScheme.surfaceContainerHighest,
                ),
                errorWidget: (_, _, _) => ColoredBox(
                  color: theme.colorScheme.surfaceContainerHighest,
                  child: const Icon(Icons.person_outline_rounded, size: 48),
                ),
              ),
            ),
          ),
        if (compact) ...[
          if (birthday != null || placeOfBirth != null) ...[
            const SizedBox(height: 14),
            _PersonCompactBirth(birthday: birthday, placeOfBirth: placeOfBirth),
          ],
          if (biography != null) ...[
            const SizedBox(height: 14),
            Text(
              biography,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyLarge?.copyWith(height: 1.55),
            ),
          ],
        ] else ...[
          if (facts.isNotEmpty) ...[
            const SizedBox(height: 14),
            _PersonFacts(facts: facts),
          ],
          if (biography != null) ...[
            const SizedBox(height: 22),
            Text(
              context.l10n.text('简介'),
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              biography,
              style: theme.textTheme.bodyLarge?.copyWith(height: 1.55),
            ),
          ],
        ],
        if (showCredits && movieCredits.isNotEmpty)
          _TmdbCreditRail(
            title: context.l10n.text('电影'),
            credits: movieCredits,
            client: client,
          ),
        if (showCredits && tvCredits.isNotEmpty)
          _TmdbCreditRail(
            title: context.l10n.text('剧'),
            credits: tvCredits,
            client: client,
          ),
      ],
    );
  }
}

class _PersonCompactBirth extends StatelessWidget {
  const _PersonCompactBirth({this.birthday, this.placeOfBirth});

  final String? birthday;
  final String? placeOfBirth;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text.rich(
      TextSpan(
        style: theme.textTheme.bodyLarge?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
          height: 1.4,
        ),
        children: [
          TextSpan(
            text: '${context.l10n.text('出生')}：',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          if (birthday != null) TextSpan(text: birthday),
          if (birthday != null && placeOfBirth != null)
            TextSpan(text: ' ${context.l10n.text('在')} '),
          if (placeOfBirth != null) TextSpan(text: placeOfBirth),
        ],
      ),
    );
  }
}

class _PersonFacts extends StatelessWidget {
  const _PersonFacts({required this.facts});

  final List<(String, String)> facts;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final columns = constraints.maxWidth >= 640 ? 2 : 1;
      final width = columns == 1
          ? constraints.maxWidth
          : (constraints.maxWidth - 24) / 2;
      return Wrap(
        spacing: 24,
        runSpacing: 12,
        children: [
          for (final fact in facts)
            SizedBox(
              width: width,
              child: _PersonFact(label: fact.$1, value: fact.$2),
            ),
        ],
      );
    },
  );
}

class _PersonFact extends StatelessWidget {
  const _PersonFact({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text.rich(
      TextSpan(
        style: theme.textTheme.bodyLarge?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
          height: 1.4,
        ),
        children: [
          TextSpan(
            text: '$label：',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          TextSpan(text: value),
        ],
      ),
    );
  }
}

String? _displayPersonDate(String? value) {
  final text = value?.trim();
  if (text == null || text.isEmpty) return null;
  final separator = text.indexOf('T');
  return separator > 0 ? text.substring(0, separator) : text;
}

class _TmdbCreditRail extends StatelessWidget {
  const _TmdbCreditRail({
    required this.title,
    required this.credits,
    this.client,
  });

  final String title;
  final List<TmdbCredit> credits;
  final TmdbClient? client;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 10),
        SizedBox(
          height: 252,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: credits.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final credit = credits[index];
              return SizedBox(
                width: 136,
                child: InkWell(
                  onTap: () => openTmdbUrl(context, credit.url),
                  borderRadius: BorderRadius.circular(8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: ClipRSuperellipse(
                          borderRadius: BorderRadius.circular(8),
                          child: credit.posterPath == null
                              ? ColoredBox(
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.surfaceContainerHighest,
                                  child: const Center(
                                    child: Icon(Icons.movie_outlined),
                                  ),
                                )
                              : CachedNetworkImage(
                                  imageUrl: client?.imageUrl(credit.posterPath) ??
                                      tmdbImageUrl(credit.posterPath)!,
                                  httpHeaders: withCovePlayerUserAgent(),
                                  cacheManager: CoveImageCacheManager.instance,
                                  fit: BoxFit.cover,
                                  width: double.infinity,
                                ),
                        ),
                      ),
                      const SizedBox(height: 7),
                      Text(
                        credit.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      if (credit.releaseDate?.trim().isNotEmpty == true)
                        Text(
                          credit.releaseDate!.trim().split('-').first,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    ),
  );
}

class _ExternalLinkButtons extends StatelessWidget {
  const _ExternalLinkButtons({this.tmdbUrl, this.imdbUrl});

  final Uri? tmdbUrl;
  final Uri? imdbUrl;

  @override
  Widget build(BuildContext context) {
    final labelStyle = TextStyle(color: Theme.of(context).colorScheme.onSurface);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        if (tmdbUrl != null)
          CoveButton(
            tone: CoveButtonTone.outlined,
            icon: const MediaBrandIcon(providerKey: 'tmdb', size: 18),
            onPressed: () => openTmdbUrl(context, tmdbUrl!),
            child: Text('TMDB', style: labelStyle),
          ),
        if (imdbUrl != null)
          CoveButton(
            tone: CoveButtonTone.outlined,
            icon: const MediaBrandIcon(providerKey: 'imdb', size: 18),
            onPressed: () => openTmdbUrl(context, imdbUrl!),
            child: Text('IMDb', style: labelStyle),
          ),
      ],
    );
  }
}
