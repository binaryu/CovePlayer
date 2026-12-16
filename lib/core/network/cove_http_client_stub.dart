import 'package:http/http.dart' as http;

import 'cove_proxy_route.dart';

http.Client createClient(bool Function() _, CoveProxyRoute Function() route) =>
    http.Client();
