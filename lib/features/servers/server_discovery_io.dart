import 'dart:async';
import 'dart:convert';
import 'dart:io';

class DiscoveredMediaServer {
  const DiscoveredMediaServer({required this.name, required this.address});

  final String name;
  final String address;

  Map<String, String> toJson() => {'name': name, 'address': address};
}

Future<List<DiscoveredMediaServer>> discoverMediaServers() async {
  RawDatagramSocket? socket;
  StreamSubscription<RawSocketEvent>? subscription;
  final found = <String, DiscoveredMediaServer>{};
  try {
    socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    socket.broadcastEnabled = true;
    final done = Completer<void>();
    subscription = socket.listen((event) {
      if (event != RawSocketEvent.read) return;
      Datagram? datagram;
      while ((datagram = socket?.receive()) != null) {
        try {
          final decoded = jsonDecode(utf8.decode(datagram!.data));
          if (decoded is! Map) continue;
          final address = decoded['Address'];
          final name = decoded['Name'];
          if (address is! String || name is! String) continue;
          final uri = Uri.tryParse(address.trim());
          if (uri == null ||
              uri.host.isEmpty ||
              (uri.scheme != 'http' && uri.scheme != 'https')) {
            continue;
          }
          final normalized = uri.toString().replaceFirst(RegExp(r'/$'), '');
          found[normalized] = DiscoveredMediaServer(
            name: name.trim().isEmpty ? uri.host : name.trim(),
            address: normalized,
          );
        } on FormatException {
          // Other UDP services may answer on the same socket.
        }
      }
    }, onDone: () => done.complete());
    for (final query in const [
      'who is EmbyServer?',
      'Who is JellyfinServer?',
    ]) {
      socket.send(utf8.encode(query), InternetAddress('255.255.255.255'), 7359);
    }
    await Future.any<void>([
      done.future,
      Future<void>.delayed(const Duration(milliseconds: 1600)),
    ]);
  } on SocketException {
    return const [];
  } finally {
    await subscription?.cancel();
    socket?.close();
  }
  final result = found.values.toList()
    ..sort((left, right) => left.name.compareTo(right.name));
  return List<DiscoveredMediaServer>.unmodifiable(result);
}
