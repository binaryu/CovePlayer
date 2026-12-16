import 'package:flutter/foundation.dart';

class LanRemoteService extends ChangeNotifier {
  LanRemoteService._();

  static final shared = LanRemoteService._();

  bool get isSupported => false;
  bool get isRunning => false;
  Uri? get pairingUri => null;
  int get connectedClients => 0;
  String? get lastError => null;

  Future<void> start() =>
      Future<void>.error(UnsupportedError('浏览器无法托管局域网遥控服务'));

  Future<void> stop() async {}
}
