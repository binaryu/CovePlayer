import 'package:cove_player/player/anime4k_policy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('fast mode resolves to the lightweight compatibility shader', () {
    final plan = Anime4kPolicy.resolve(Anime4kMode.fast);

    expect(plan.requestedMode, Anime4kMode.fast);
    expect(plan.effectiveMode, Anime4kMode.fast);
    expect(plan.shaderAssets, [Anime4kShaderAsset.clampHighlights]);
    expect(plan.isFallback, isFalse);
  });

  test('balanced and high quality use distinct packaged shader chains', () {
    final balanced = Anime4kPolicy.resolve(Anime4kMode.balanced);
    final highQuality = Anime4kPolicy.resolve(Anime4kMode.highQuality);

    expect(balanced.effectiveMode, Anime4kMode.balanced);
    expect(balanced.shaderAssets, [
      Anime4kShaderAsset.deblurOriginalX2,
      Anime4kShaderAsset.clampHighlights,
    ]);
    expect(balanced.isFallback, isFalse);
    expect(highQuality.effectiveMode, Anime4kMode.highQuality);
    expect(highQuality.shaderAssets, [
      Anime4kShaderAsset.cnnMediumX2,
      Anime4kShaderAsset.clampHighlights,
    ]);
    expect(highQuality.isFallback, isFalse);
  });

  test(
    'quality profiles fall back to fast when their chain is unavailable',
    () {
      final plan = Anime4kPolicy.resolve(
        Anime4kMode.highQuality,
        availableAssets: const {Anime4kShaderAsset.clampHighlights},
      );

      expect(plan.effectiveMode, Anime4kMode.fast);
      expect(plan.shaderAssets, [Anime4kShaderAsset.clampHighlights]);
      expect(
        plan.fallbackReason,
        Anime4kFallbackReason.requestedProfileNotPackaged,
      );
    },
  );

  test('runtime incompatibility disables shaders conservatively', () {
    for (final issue in [
      Anime4kRuntimeIssue.hardwareDecodeIncompatible,
      Anime4kRuntimeIssue.performanceBudgetExceeded,
      Anime4kRuntimeIssue.nativeApplicationFailed,
    ]) {
      final plan = Anime4kPolicy.resolve(
        Anime4kMode.highQuality,
        runtimeIssue: issue,
      );

      expect(plan.effectiveMode, Anime4kMode.off);
      expect(plan.shaderAssets, isEmpty);
      expect(plan.isFallback, isTrue);
    }
  });

  test(
    'a missing packaged shader disables the feature instead of guessing',
    () {
      final plan = Anime4kPolicy.resolve(
        Anime4kMode.fast,
        availableAssets: const {},
      );

      expect(plan.effectiveMode, Anime4kMode.off);
      expect(plan.fallbackReason, Anime4kFallbackReason.shaderAssetUnavailable);
    },
  );

  test('only current profile values are accepted', () {
    expect(anime4kModeFromPersistedValue('clampHighlights'), isNull);
    expect(
      anime4kModeFromPersistedValue('highQuality'),
      Anime4kMode.highQuality,
    );
    expect(anime4kModeFromPersistedValue('unknown'), isNull);
  });

  test('shader metadata points to the packaged attribution material', () {
    final shader = Anime4kShaderAsset.clampHighlights;

    expect(shader.assetPath, 'assets/shaders/Anime4K_Clamp_Highlights.glsl');
    expect(shader.licenseAssetPath, 'assets/shaders/LICENSE');
    expect(shader.sha256, hasLength(64));
    expect(shader.sourceUrl, startsWith('https://github.com/bloc97/Anime4K'));
    expect(
      Anime4kShaderAsset.deblurOriginalX2.sha256,
      '8EEEA23F935D525AB3DCED29C9A44E47C702D0C56C9258D3CDA701285213B15B',
    );
    expect(
      Anime4kShaderAsset.cnnMediumX2.sha256,
      '249DC3BE467F556ED3361DEEA79F42BAC1AE57456C22588C2CC3C2EE8808909C',
    );
  });
}
