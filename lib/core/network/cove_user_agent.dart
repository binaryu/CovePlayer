/// The public client identity used by every CovePlayer HTTP request.
const covePlayerUserAgent = 'CovePlayer/0.1';

/// Returns headers with any caller-supplied User-Agent replaced by CovePlayer.
///
/// A case-insensitive replacement prevents a provider or persisted request
/// header from changing the application's network identity.
Map<String, String> withCovePlayerUserAgent([
  Map<String, String> headers = const {},
]) {
  final result = <String, String>{
    for (final entry in headers.entries)
      if (entry.key.toLowerCase() != 'user-agent') entry.key: entry.value,
  };
  result['User-Agent'] = covePlayerUserAgent;
  return result;
}
