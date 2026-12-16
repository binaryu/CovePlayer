import 'package:flutter/foundation.dart';

import 'batch_server_import.dart';
import 'server.dart';
import 'server_discovery.dart';
import 'server_setup_models.dart';

typedef ServerSetupImporter = Future<List<BatchServerImportResult>> Function(
  List<BatchServerDraft> drafts,
);
typedef ServerSessionSetupImporter = Future<List<ServerSetupResult>> Function(
  List<Server> servers,
);

class ServerSetupService extends ChangeNotifier {
  ServerSetupService._();

  static final shared = ServerSetupService._();
  static const sessionLifetime = Duration(minutes: 5);

  bool get isSupported => false;
  Uri? get pairingUri => null;
  DateTime? get expiresAt => null;
  ServerSetupStatus get status => ServerSetupStatus.idle;
  String? get lastError => null;
  List<ServerSetupResult> get results => const [];
  List<DiscoveredMediaServer> get discoveredServers => const [];

  Future<void> start(
    ServerSetupImporter importer,
    ServerSessionSetupImporter sessionImporter,
  ) async {}

  Future<void> stop() async {}
}
