import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:xml/xml.dart';
import 'package:flutter/services.dart';

import '../../player/platform_channel_contract.dart';

import 'windows_dlna_cast_models.dart';

const _ssdpAddress = '239.255.255.250';
const _ssdpPort = 1900;
const _searchTarget = 'urn:schemas-upnp-org:device:MediaRenderer:1';

Future<List<WindowsDlnaDevice>> discover() async {
  if (!Platform.isWindows && !Platform.isLinux && !Platform.isAndroid) {
    return const [];
  }
  const multicast = MethodChannel(CovePlatformChannels.dlnaMulticast);
  if (Platform.isAndroid) await multicast.invokeMethod<void>('acquire');
  try {
    final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    final locations = <String>{};
    final subscription = socket.listen((event) {
      if (event != RawSocketEvent.read) return;
      final datagram = socket.receive();
      if (datagram == null) return;
      final headers = _parseHeaders(
        utf8.decode(datagram.data, allowMalformed: true),
      );
      final location = headers['location'];
      if (location != null && location.isNotEmpty) locations.add(location);
    });
    const request =
        'M-SEARCH * HTTP/1.1\r\n'
        'HOST: 239.255.255.250:1900\r\n'
        'MAN: "ssdp:discover"\r\n'
        'MX: 2\r\n'
        'ST: $_searchTarget\r\n\r\n';
    socket.send(utf8.encode(request), InternetAddress(_ssdpAddress), _ssdpPort);
    await Future<void>.delayed(const Duration(seconds: 2));
    await subscription.cancel();
    socket.close();

    final devices = <WindowsDlnaDevice>[];
    for (final rawLocation in locations) {
      final location = Uri.tryParse(rawLocation);
      if (location == null || !location.hasScheme) continue;
      try {
        final device = await _readDevice(location);
        if (device != null && devices.every((item) => item.id != device.id)) {
          devices.add(device);
        }
      } on Object {
        // A stale SSDP response must not prevent other renderers from appearing.
      }
    }
    devices.sort((left, right) => left.name.compareTo(right.name));
    return List.unmodifiable(devices);
  } finally {
    if (Platform.isAndroid) {
      await multicast.invokeMethod<void>('release');
    }
  }
}

Future<WindowsDlnaDevice?> _readDevice(Uri location) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 3);
  try {
    final request = await client
        .getUrl(location)
        .timeout(const Duration(seconds: 3));
    final response = await request.close().timeout(const Duration(seconds: 4));
    if (response.statusCode < 200 || response.statusCode >= 300) return null;
    final document = XmlDocument.parse(
      await response.transform(utf8.decoder).join(),
    );
    final root = document.descendants.whereType<XmlElement>().firstWhere(
      (element) => element.name.local == 'device',
      orElse: () => throw const FormatException('Missing UPnP device'),
    );
    final name = _childText(root, 'friendlyName') ?? 'DLNA 播放器';
    final id = _childText(root, 'UDN') ?? location.toString();
    final service = root.descendants.whereType<XmlElement>().firstWhere(
      (element) =>
          element.name.local == 'service' &&
          (_childText(element, 'serviceType') ?? '').contains('AVTransport'),
      orElse: () => throw const FormatException('Missing AVTransport'),
    );
    final controlPath = _childText(service, 'controlURL');
    if (controlPath == null || controlPath.isEmpty) return null;
    final renderingService = root.descendants
        .whereType<XmlElement>()
        .where(
          (element) =>
              element.name.local == 'service' &&
              (_childText(element, 'serviceType') ?? '').contains(
                'RenderingControl',
              ),
        )
        .firstOrNull;
    final renderingControlPath = renderingService == null
        ? null
        : _childText(renderingService, 'controlURL');
    return WindowsDlnaDevice(
      id: id,
      name: name,
      location: location,
      controlUri: location.resolve(controlPath),
      renderingControlUri: renderingControlPath == null
          ? null
          : location.resolve(renderingControlPath),
      renderingControlServiceType: renderingService == null
          ? null
          : _childText(renderingService, 'serviceType'),
    );
  } finally {
    client.close(force: true);
  }
}

Future<void> play({
  required WindowsDlnaDevice device,
  required Uri source,
  required String title,
  String? subtitle,
  Duration startPosition = Duration.zero,
}) async {
  if (!Platform.isWindows && !Platform.isLinux && !Platform.isAndroid) {
    throw UnsupportedError('DLNA casting is unavailable on this platform');
  }
  final metadata = _didlMetadata(title: title, subtitle: subtitle);
  await _soap(
    device.controlUri,
    action: 'SetAVTransportURI',
    body:
        '''
<InstanceID>0</InstanceID>
<CurrentURI>${_xmlEscape(source.toString())}</CurrentURI>
<CurrentURIMetaData>${_xmlEscape(metadata)}</CurrentURIMetaData>''',
  );
  await _soap(
    device.controlUri,
    action: 'Play',
    body: '<InstanceID>0</InstanceID><Speed>1</Speed>',
  );
  if (startPosition > Duration.zero) {
    await _soap(
      device.controlUri,
      action: 'Seek',
      body:
          '<InstanceID>0</InstanceID><Unit>REL_TIME</Unit><Target>${_formatTime(startPosition)}</Target>',
    );
  }
}

Future<void> resume(WindowsDlnaDevice device) => _transport(
  device,
  action: 'Play',
  body: '<InstanceID>0</InstanceID><Speed>1</Speed>',
);

Future<void> pause(WindowsDlnaDevice device) =>
    _transport(device, action: 'Pause', body: '<InstanceID>0</InstanceID>');

Future<void> stop(WindowsDlnaDevice device) =>
    _transport(device, action: 'Stop', body: '<InstanceID>0</InstanceID>');

Future<void> seek(WindowsDlnaDevice device, Duration position) => _transport(
  device,
  action: 'Seek',
  body:
      '<InstanceID>0</InstanceID><Unit>REL_TIME</Unit><Target>${_formatTime(position)}</Target>',
);

Future<void> setVolume(WindowsDlnaDevice device, int volume) async {
  final uri = device.renderingControlUri;
  final service = device.renderingControlServiceType;
  if (uri == null || service == null) {
    throw UnsupportedError('This DLNA renderer does not expose volume control');
  }
  await _soap(
    uri,
    serviceType: service,
    action: 'SetVolume',
    body:
        '<InstanceID>0</InstanceID><Channel>Master</Channel><DesiredVolume>${volume.clamp(0, 100)}</DesiredVolume>',
  );
}

Future<DlnaPlaybackStatus> status(WindowsDlnaDevice device) async {
  final positionXml = await _transport(
    device,
    action: 'GetPositionInfo',
    body: '<InstanceID>0</InstanceID>',
  );
  final transportXml = await _transport(
    device,
    action: 'GetTransportInfo',
    body: '<InstanceID>0</InstanceID>',
  );
  int? volume;
  if (device.renderingControlUri != null &&
      device.renderingControlServiceType != null) {
    try {
      final volumeXml = await _soap(
        device.renderingControlUri!,
        serviceType: device.renderingControlServiceType!,
        action: 'GetVolume',
        body: '<InstanceID>0</InstanceID><Channel>Master</Channel>',
      );
      volume = int.tryParse(_descendantText(volumeXml, 'CurrentVolume') ?? '');
    } on Object {
      volume = null;
    }
  }
  final transportState = _descendantText(transportXml, 'CurrentTransportState');
  return DlnaPlaybackStatus(
    position: _parseTime(_descendantText(positionXml, 'RelTime')),
    duration: _parseTime(_descendantText(positionXml, 'TrackDuration')),
    playing: transportState == null
        ? null
        : transportState.toUpperCase() == 'PLAYING',
    volume: volume,
  );
}

Future<XmlDocument> _transport(
  WindowsDlnaDevice device, {
  required String action,
  required String body,
}) => _soap(
  device.controlUri,
  serviceType: 'urn:schemas-upnp-org:service:AVTransport:1',
  action: action,
  body: body,
);

Future<XmlDocument> _soap(
  Uri controlUri, {
  String serviceType = 'urn:schemas-upnp-org:service:AVTransport:1',
  required String action,
  required String body,
}) async {
  final envelope =
      '''<?xml version="1.0" encoding="utf-8"?>
<s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" s:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/">
<s:Body><u:$action xmlns:u="$serviceType">$body</u:$action></s:Body>
</s:Envelope>''';
  final bytes = utf8.encode(envelope);
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 4);
  try {
    final request = await client
        .postUrl(controlUri)
        .timeout(const Duration(seconds: 4));
    request.headers.contentType = ContentType('text', 'xml', charset: 'utf-8');
    request.headers.set('SOAPACTION', '"$serviceType#$action"');
    request.contentLength = bytes.length;
    request.add(bytes);
    final response = await request.close().timeout(const Duration(seconds: 8));
    final responseBody = await response.transform(utf8.decoder).join();
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw HttpException('DLNA $action failed: ${response.statusCode}');
    }
    return XmlDocument.parse(responseBody);
  } finally {
    client.close(force: true);
  }
}

String? _descendantText(XmlDocument document, String name) => document
    .descendants
    .whereType<XmlElement>()
    .where((element) => element.name.local == name)
    .map((element) => element.innerText.trim())
    .firstOrNull;

Duration? _parseTime(String? value) {
  if (value == null || value.isEmpty || value == 'NOT_IMPLEMENTED') return null;
  final parts = value.split(':');
  if (parts.length != 3) return null;
  final hours = int.tryParse(parts[0]);
  final minutes = int.tryParse(parts[1]);
  final seconds = double.tryParse(parts[2]);
  if (hours == null || minutes == null || seconds == null) return null;
  return Duration(
    hours: hours,
    minutes: minutes,
    milliseconds: (seconds * 1000).round(),
  );
}

Map<String, String> _parseHeaders(String value) {
  final result = <String, String>{};
  for (final line in value.split(RegExp(r'\r?\n'))) {
    final separator = line.indexOf(':');
    if (separator <= 0) continue;
    result[line.substring(0, separator).trim().toLowerCase()] = line
        .substring(separator + 1)
        .trim();
  }
  return result;
}

String? _childText(XmlElement parent, String name) => parent.children
    .whereType<XmlElement>()
    .where((element) => element.name.local == name)
    .map((element) => element.innerText.trim())
    .firstOrNull;

String _didlMetadata({required String title, String? subtitle}) =>
    '''<DIDL-Lite xmlns="urn:schemas-upnp-org:metadata-1-0/DIDL-Lite/" xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:upnp="urn:schemas-upnp-org:metadata-1-0/upnp/"><item id="0" parentID="-1" restricted="1"><dc:title>${_xmlEscape(title)}</dc:title><upnp:class>object.item.videoItem</upnp:class>${subtitle == null || subtitle.isEmpty ? '' : '<dc:description>${_xmlEscape(subtitle)}</dc:description>'}</item></DIDL-Lite>''';

String _xmlEscape(String value) => value
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&apos;');

String _formatTime(Duration value) {
  String two(int number) => number.toString().padLeft(2, '0');
  final hours = value.inHours;
  final minutes = value.inMinutes.remainder(60);
  final seconds = value.inSeconds.remainder(60);
  return '${two(hours)}:${two(minutes)}:${two(seconds)}';
}
