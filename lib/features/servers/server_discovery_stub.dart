class DiscoveredMediaServer {
  const DiscoveredMediaServer({required this.name, required this.address});

  final String name;
  final String address;

  Map<String, String> toJson() => {'name': name, 'address': address};
}

Future<List<DiscoveredMediaServer>> discoverMediaServers() async => const [];
