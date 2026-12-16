import 'package:flutter/cupertino.dart';

import '../../app/cove_cupertino_design.dart';
import '../../app/cove_localizations.dart';

class CupertinoServerIconAddPackSheet extends StatelessWidget {
  const CupertinoServerIconAddPackSheet({
    super.key,
    required this.controller,
    required this.recommendations,
  });

  final TextEditingController controller;
  final List<({String name, String url})> recommendations;

  @override
  Widget build(BuildContext context) {
    final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    final screenHeight = MediaQuery.sizeOf(context).height;
    final preferredHeight = (screenHeight * .68).clamp(430.0, 620.0).toDouble();
    final availableHeight = screenHeight - keyboardInset;
    final height = preferredHeight > availableHeight
        ? availableHeight
        : preferredHeight;
    return Padding(
      padding: EdgeInsets.only(bottom: keyboardInset),
      child: DefaultTextStyle(
        style: CupertinoTheme.of(context).textTheme.textStyle
            .copyWith(decoration: TextDecoration.none),
        child: Align(
          alignment: Alignment.bottomCenter,
          child: CoveCupertinoModalSurface(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            child: SizedBox(
              height: height,
              child: SafeArea(
              top: false,
              child: Column(
                children: [
                  SizedBox(
                    height: 64,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Text(
                          context.l10n.text('添加图标包'),
                          style: CoveCupertinoTypography.sectionTitle(context),
                        ),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: CupertinoButton(
                            onPressed: () => Navigator.pop(context),
                            child: Text(
                              context.l10n.text('取消'),
                              style: TextStyle(
                                color: CupertinoColors.secondaryLabel
                                    .resolveFrom(context),
                              ),
                            ),
                          ),
                        ),
                        Align(
                          alignment: Alignment.centerRight,
                          child: CupertinoButton(
                            onPressed: () =>
                                Navigator.pop(context, controller.text.trim()),
                            child: Text(
                              context.l10n.text('添加'),
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
                      children: [
                        Text(
                          context.l10n.text('图标包地址'),
                          style: CoveCupertinoTypography.body(context),
                        ),
                        const SizedBox(height: 10),
                        CupertinoTextField(
                          controller: controller,
                          keyboardType: TextInputType.url,
                          autocorrect: false,
                          clearButtonMode: OverlayVisibilityMode.editing,
                          placeholder: context.l10n.text('输入图标包 JSON 地址'),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 14,
                          ),
                          decoration: BoxDecoration(
                            color: CupertinoColors.secondarySystemBackground
                                .resolveFrom(context),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: CupertinoColors.separator.resolveFrom(
                                context,
                              ),
                              width: .5,
                            ),
                          ),
                          onSubmitted: (value) =>
                              Navigator.pop(context, value.trim()),
                        ),
                        const SizedBox(height: 22),
                        Text(
                          context.l10n.text('推荐'),
                          style: CoveCupertinoTypography.body(context),
                        ),
                        const SizedBox(height: 10),
                        for (final recommendation in recommendations) ...[
                          CupertinoButton(
                            padding: EdgeInsets.zero,
                            onPressed: () {
                              controller.text = recommendation.url;
                              controller.selection = TextSelection.collapsed(
                                offset: controller.text.length,
                              );
                            },
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              decoration: BoxDecoration(
                                color: CupertinoColors.secondarySystemBackground
                                    .resolveFrom(context),
                                borderRadius: BorderRadius.circular(
                                  CoveCupertinoTokens.groupRadius,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 38,
                                    height: 38,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: CupertinoColors.systemGrey6
                                          .resolveFrom(context),
                                    ),
                                    child: Icon(
                                      CupertinoIcons.cube_box,
                                      size: 20,
                                      color: CupertinoColors.secondaryLabel
                                          .resolveFrom(context),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          recommendation.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: CoveCupertinoTypography.body(
                                            context,
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          recommendation.url,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style:
                                              CoveCupertinoTypography.metadata(
                                                context,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Icon(
                                    CupertinoIcons.chevron_forward,
                                    size: 16,
                                    color: CupertinoColors.tertiaryLabel
                                        .resolveFrom(context),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
