import 'package:flutter_cache_manager/flutter_cache_manager.dart';

Config createCoveImageCacheConfig({
  required String cacheKey,
  required Duration stalePeriod,
  required int maxNrOfCacheObjects,
}) => Config(
  cacheKey,
  stalePeriod: stalePeriod,
  maxNrOfCacheObjects: maxNrOfCacheObjects,
);
