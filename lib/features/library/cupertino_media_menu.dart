import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import '../../app/cove_cupertino_design.dart';
import '../../app/cove_feedback.dart';
import '../../app/cove_localizations.dart';
import '../../app/router.dart';
import '../servers/server.dart';
import 'media_item.dart';
import 'media_server_repository.dart';

enum _MediaAction { play, detail, favorite, played, remove }

class CupertinoMediaMenu extends StatefulWidget {
  const CupertinoMediaMenu({
    super.key,
    required this.server,
    required this.item,
    required this.child,
    this.resume = false,
    this.onChanged,
    this.onOpen,
    this.onPlay,
    this.favorite,
    this.played,
    this.onFavorite,
    this.onPlayed,
    this.onOtherPlatformLongPress,
  });

  final Server server;
  final MediaItem item;
  final Widget child;
  final bool resume;
  final VoidCallback? onChanged;
  final VoidCallback? onOpen;
  final VoidCallback? onPlay;
  final bool? favorite;
  final bool? played;
  final ValueChanged<bool>? onFavorite;
  final ValueChanged<bool>? onPlayed;
  final VoidCallback? onOtherPlatformLongPress;

  @override
  State<CupertinoMediaMenu> createState() => _CupertinoMediaMenuState();
}

class _CupertinoMediaMenuState extends State<CupertinoMediaMenu> {
  bool? _favorite;
  bool? _played;
  bool _busy = false;

  @override
  void didUpdateWidget(CupertinoMediaMenu oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.server.id != widget.server.id || oldWidget.item != widget.item) {
      _favorite = null;
      _played = null;
    }
  }

  Future<void> _show() async {
    if (_busy) return;
    final item = widget.item;
    final server = widget.server;
    final favorite = widget.favorite ?? _favorite ?? item.isFavorite;
    final played = widget.played ?? _played ?? item.isPlayed;
    final strings = context.l10n;
    HapticFeedback.selectionClick();
    final action = await showCoveCupertinoAnchoredMenu<_MediaAction>(
      context,
      anchorContext: context,
      barrierLabel: strings.text('关闭媒体操作'),
      items: [
        if (item.isPlayable)
          CoveCupertinoAnchoredMenuItem(
            value: _MediaAction.play,
            icon: CupertinoIcons.play_fill,
            label: strings.text(item.hasResume ? '继续播放' : '播放'),
          ),
        CoveCupertinoAnchoredMenuItem(
          value: _MediaAction.detail,
          icon: CupertinoIcons.info_circle,
          label: strings.text('查看详情'),
        ),
        CoveCupertinoAnchoredMenuItem(
          value: _MediaAction.favorite,
          separatorBefore: true,
          icon: favorite ? CupertinoIcons.heart_slash : CupertinoIcons.heart,
          label: strings.text(favorite ? '取消收藏' : '收藏'),
        ),
        CoveCupertinoAnchoredMenuItem(
          value: _MediaAction.played,
          icon: played ? CupertinoIcons.arrow_counterclockwise : CupertinoIcons.check_mark_circled,
          label: strings.text(played ? '标记为未看' : '标记为已看'),
        ),
        if (widget.resume)
          CoveCupertinoAnchoredMenuItem(
            value: _MediaAction.remove,
            separatorBefore: true,
            destructive: true,
            icon: CupertinoIcons.clear_circled,
            label: strings.text('移出继续观看'),
          ),
      ],
    );
    if (!mounted || action == null || widget.item.id != item.id ||
        widget.server.id != server.id) {
      return;
    }
    if (action == _MediaAction.play || action == _MediaAction.detail) {
      final play = action == _MediaAction.play;
      final callback = play ? widget.onPlay : widget.onOpen;
      if (callback != null) {
        callback();
      } else {
        Navigator.of(context).pushNamed(
          AppRoutes.detail,
          arguments: ServerMediaItemArguments(server: server, item: item, autoplay: play),
        );
      }
      return;
    }
    if (action == _MediaAction.favorite && widget.onFavorite != null) {
      widget.onFavorite!(!favorite);
      return;
    }
    if (action == _MediaAction.played && widget.onPlayed != null) {
      widget.onPlayed!(!played);
      return;
    }
    _busy = true;
    final repository = MediaServerRepository();
    final refresh = widget.onChanged;
    try {
      final String message;
      switch (action) {
        case _MediaAction.favorite:
          await repository.setFavorite(server, item.id, !favorite);
          message = favorite ? '已取消收藏' : '已收藏';
          if (mounted && widget.item.id == item.id && widget.server.id == server.id) {
            _favorite = !favorite;
          }
        case _MediaAction.played:
          await repository.setPlayed(server, item.id, !played);
          message = played ? '已标为未看' : '已标为已看';
          if (mounted && widget.item.id == item.id && widget.server.id == server.id) {
            _played = !played;
          }
        case _MediaAction.remove:
          await repository.hideFromResume(server, item.id);
          message = '已移出继续观看';
        default:
          return;
      }
      if (mounted) showCoveFeedback(context, strings.text(message));
      refresh?.call();
    } on MediaServerException catch (error) {
      if (mounted) {
        showCoveFeedback(context, error.message, severity: CoveFeedbackSeverity.error);
      }
    } finally {
      repository.dispose();
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final enabled = CoveCupertinoLayout.usesAndroidStyle(context) &&
        widget.item.type != 'Folder';
    final callback = enabled ? _show : widget.onOtherPlatformLongPress;
    if (callback == null) return widget.child;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onLongPress: callback,
      child: widget.child,
    );
  }
}
