import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../../../l10n/current_l.dart';
import '../../../../security/secure_secret_store.dart';
import '../../../plugins/installed/calendar/calendar_repository.dart';
import '../../../plugins/installed/mail/mail_transport.dart';
import '../../../plugins/installed/mail/microsoft_mail_auth.dart';
import 'ical.dart';

enum CalendarConnectionKind {
  /// A private iCal link, as Google Calendar gives for every calendar.
  link,

  /// The calendars of a Microsoft account, through Microsoft Graph.
  outlook,
}

/// A calendar outside luma that the Assistant may read.
class CalendarConnection {
  const CalendarConnection({
    required this.id,
    required this.kind,
    required this.name,
    required this.secret,
  });

  factory CalendarConnection.fromJson(Map<String, dynamic> json) =>
      CalendarConnection(
        id: json['id'] as String,
        kind: CalendarConnectionKind.values.byName(json['kind'] as String),
        name: json['name'] as String,
        secret: json['secret'] as String,
      );

  final String id;
  final CalendarConnectionKind kind;
  final String name;

  /// The private link, or the Microsoft refresh token. Either opens the
  /// calendar for whoever has it.
  final String secret;

  CalendarConnection copyWith({String? name, String? secret}) =>
      CalendarConnection(
        id: id,
        kind: kind,
        name: name ?? this.name,
        secret: secret ?? this.secret,
      );

  Map<String, dynamic> toJson() => {
    'id': id,
    'kind': kind.name,
    'name': name,
    'secret': secret,
  };
}

/// Why a calendar could not be added or read, ready to be shown.
class CalendarConnectionException implements Exception {
  const CalendarConnectionException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Where the connections are kept: this device's secure storage, because a
/// private link is as good as a password. Never synced.
class CalendarConnectionStore {
  const CalendarConnectionStore();

  static const _name = 'agent.calendars';

  Future<String?> read() => SecureSecretStore.instance.read(_name);
  Future<void> write(String? value) => value == null
      ? SecureSecretStore.instance.delete(_name)
      : SecureSecretStore.instance.write(_name, value);
}

/// Google and Outlook calendars, read straight from their provider. Events
/// are held in memory only; nothing here can change a calendar.
class CalendarConnections extends ChangeNotifier {
  CalendarConnections({
    this._store = const CalendarConnectionStore(),
    http.Client? client,
    MicrosoftMailAuth? microsoft,
    this._clock = DateTime.now,
  }) : _client = client ?? http.Client(),
       microsoft =
           microsoft ??
           MicrosoftMailAuth(scopes: outlookScopes, client: client);

  /// Reading calendars, and nothing else in the account.
  static const outlookScopes =
      'https://graph.microsoft.com/Calendars.Read offline_access';

  static const _googleColor = 0xFF4285F4;
  static const _outlookColor = 0xFF0078D4;
  static const _fresh = Duration(minutes: 15);
  static const _maxBytes = 20 * 1024 * 1024;
  static const _timeout = Duration(seconds: 30);

  /// How far ahead calendars are read, matching what the Assistant can ask
  /// for.
  static const _ahead = Duration(days: 92);

  final CalendarConnectionStore _store;
  final http.Client _client;
  final MicrosoftMailAuth microsoft;
  final DateTime Function() _clock;

  List<CalendarConnection> _connections = const [];
  final _events = <String, List<EventRecord>>{};
  final _errors = <String, String>{};
  final _tokens = <String, MicrosoftMailTokens>{};
  DateTime? _readAt;
  Future<void>? _loading;
  Future<void>? _refreshing;
  bool _disposed = false;

  List<CalendarConnection> get connections => _connections;

  /// Why [id] could not be read last time, or null.
  String? errorOf(String id) => _errors[id];

  List<EventRecord> get events => [
    for (final connection in _connections) ...?_events[connection.id],
  ];

  Future<void> load() => _loading ??= () async {
    try {
      final raw = await _store.read();
      if (raw != null) {
        _connections = [
          for (final item in jsonDecode(raw) as List)
            CalendarConnection.fromJson(item as Map<String, dynamic>),
        ];
      }
    } catch (_) {}
    _changed();
  }();

  Future<void> _save() async {
    try {
      await _store.write(
        _connections.isEmpty
            ? null
            : jsonEncode([for (final c in _connections) c.toJson()]),
      );
    } catch (_) {}
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  /// Adds the calendar behind a private iCal [link] once it has been read.
  Future<void> addLink(String link) async {
    await load();
    final uri = _linkUri(link);
    if (_connections.any((c) => c.secret == '$uri')) return;
    final result = await _readLink(uri);
    await _add(
      CalendarConnectionKind.link,
      name: result.name?.trim().isNotEmpty ?? false
          ? result.name!.trim()
          : uri.host,
      secret: '$uri',
      events: result.events,
    );
  }

  /// Adds the calendars of the Microsoft account that approved luma.
  Future<void> addOutlook(MicrosoftMailTokens tokens) async {
    await load();
    final events = await _readOutlook(tokens.accessToken);
    final name = tokens.username ?? 'Outlook';
    final known = _connections
        .where(
          (c) => c.kind == CalendarConnectionKind.outlook && c.name == name,
        )
        .firstOrNull;
    if (known != null) await remove(known.id);
    await _add(
      CalendarConnectionKind.outlook,
      name: name,
      secret: tokens.refreshToken,
      events: events,
      tokens: tokens,
    );
  }

  Future<void> _add(
    CalendarConnectionKind kind, {
    required String name,
    required String secret,
    required List<EventRecord> events,
    MicrosoftMailTokens? tokens,
  }) async {
    final id = '${_clock().microsecondsSinceEpoch}';
    _connections = [
      ..._connections,
      CalendarConnection(id: id, kind: kind, name: name, secret: secret),
    ];
    _events[id] = events;
    if (tokens != null) _tokens[id] = tokens;
    await _save();
    _changed();
  }

  Future<void> remove(String id) async {
    _connections = [
      for (final c in _connections)
        if (c.id != id) c,
    ];
    _events.remove(id);
    _errors.remove(id);
    _tokens.remove(id);
    await _save();
    _changed();
  }

  /// Reads every calendar again unless that was done a moment ago. What was
  /// read before stays when a calendar can't be reached.
  Future<void> refresh({bool force = false}) async {
    await load();
    if (_connections.isEmpty) return;
    final readAt = _readAt;
    if (!force && readAt != null && _clock().difference(readAt) < _fresh) {
      return;
    }
    await (_refreshing ??= _readAll().whenComplete(() => _refreshing = null));
  }

  Future<void> _readAll() async {
    _readAt = _clock();
    for (final connection in [..._connections]) {
      try {
        final events = switch (connection.kind) {
          CalendarConnectionKind.link => (await _readLink(
            Uri.parse(connection.secret),
          )).events,
          CalendarConnectionKind.outlook => await _readOutlook(
            await _accessTokenFor(connection),
          ),
        };
        if (!_connections.any((c) => c.id == connection.id)) continue;
        _events[connection.id] = events;
        _errors.remove(connection.id);
      } on CalendarConnectionException catch (error) {
        _errors[connection.id] = error.message;
      } on MailAuthException {
        _errors[connection.id] = currentL.connectOutlookExpired;
      } catch (_) {
        _errors[connection.id] = currentL.connectCalendarUnreachable;
      }
    }
    _changed();
  }

  static Uri _linkUri(String link) {
    final text = link.trim().replaceFirst(
      RegExp('^webcals?://', caseSensitive: false),
      'https://',
    );
    final uri = Uri.tryParse(text);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      throw CalendarConnectionException(currentL.connectCalendarBadLink);
    }
    return uri;
  }

  DateTime get _from {
    final now = _clock();
    return DateTime(now.year, now.month, now.day - 1);
  }

  Future<ICalResult> _readLink(Uri uri) async {
    final http.StreamedResponse response;
    final bytes = BytesBuilder(copy: false);
    try {
      response = await _client.send(http.Request('GET', uri)).timeout(_timeout);
      if (response.statusCode != 200) {
        throw CalendarConnectionException(currentL.connectCalendarRefused);
      }
      await for (final chunk in response.stream.timeout(_timeout)) {
        bytes.add(chunk);
        if (bytes.length > _maxBytes) {
          throw CalendarConnectionException(currentL.connectCalendarTooBig);
        }
      }
    } on SocketException {
      throw CalendarConnectionException(currentL.connectCalendarUnreachable);
    } on TimeoutException {
      throw CalendarConnectionException(currentL.connectCalendarUnreachable);
    } on http.ClientException {
      throw CalendarConnectionException(currentL.connectCalendarUnreachable);
    }
    final data = bytes.takeBytes();
    final from = _from;
    final to = from.add(_ahead);
    try {
      return await Isolate.run(
        () => readICal(
          utf8.decode(data, allowMalformed: true),
          from: from,
          to: to,
          color: _googleColor,
        ),
      );
    } on FormatException {
      throw CalendarConnectionException(currentL.connectCalendarNotCalendar);
    }
  }

  Future<String> _accessTokenFor(CalendarConnection connection) async {
    final known = _tokens[connection.id];
    if (known != null && known.expiresAt.isAfter(_clock())) {
      return known.accessToken;
    }
    final tokens = await microsoft.refresh(connection.secret);
    _tokens[connection.id] = tokens;
    if (tokens.refreshToken != connection.secret) {
      _connections = [
        for (final c in _connections)
          c.id == connection.id ? c.copyWith(secret: tokens.refreshToken) : c,
      ];
      await _save();
    }
    return tokens.accessToken;
  }

  Future<List<EventRecord>> _readOutlook(String accessToken) async {
    final from = _from;
    final to = from.add(_ahead);
    final calendars = await _graph(
      Uri.https('graph.microsoft.com', '/v1.0/me/calendars', {
        r'$select': 'id,name',
        r'$top': '20',
      }),
      accessToken,
    );
    final events = <EventRecord>[];
    for (final calendar in calendars) {
      final id = calendar['id'];
      if (id is! String) continue;
      final items = await _graph(
        Uri(
          scheme: 'https',
          host: 'graph.microsoft.com',
          pathSegments: ['v1.0', 'me', 'calendars', id, 'calendarView'],
          queryParameters: {
            'startDateTime': from.toUtc().toIso8601String(),
            'endDateTime': to.toUtc().toIso8601String(),
            r'$select':
                'subject,bodyPreview,location,start,end,isAllDay,isCancelled',
            r'$orderby': 'start/dateTime',
            r'$top': '200',
          },
        ),
        accessToken,
      );
      for (final item in items) {
        final event = _outlookEvent(item);
        if (event != null) events.add(event);
      }
    }
    return events..sort((a, b) => a.start.compareTo(b.start));
  }

  /// Every item of a Graph list, following its pages.
  Future<List<Map<String, dynamic>>> _graph(Uri first, String token) async {
    final items = <Map<String, dynamic>>[];
    Uri? next = first;
    for (var page = 0; next != null && page < 10; page++) {
      final response = await _client
          .get(
            next,
            headers: {
              'authorization': 'Bearer $token',
              'prefer': 'outlook.timezone="UTC"',
            },
          )
          .timeout(_timeout);
      if (response.statusCode == 401 || response.statusCode == 403) {
        throw const MailAuthException('calendar refused');
      }
      if (response.statusCode != 200) {
        throw CalendarConnectionException(currentL.connectCalendarRefused);
      }
      final json = jsonDecode(utf8.decode(response.bodyBytes));
      if (json is! Map) break;
      items.addAll(
        (json['value'] as List? ?? const []).whereType<Map<String, dynamic>>(),
      );
      final link = Uri.tryParse('${json['@odata.nextLink'] ?? ''}');
      // The token only ever goes to Microsoft.
      next =
          link != null &&
              link.scheme == 'https' &&
              link.host == 'graph.microsoft.com'
          ? link
          : null;
    }
    return items;
  }

  static EventRecord? _outlookEvent(Map<String, dynamic> item) {
    DateTime? time(String key) => DateTime.tryParse(
      '${(item[key] as Map?)?['dateTime'] ?? ''}'.replaceFirst(
        RegExp(r'(\.\d+)?Z?$'),
        'Z',
      ),
    );
    final start = time('start');
    final end = time('end');
    if (start == null || end == null || item['isCancelled'] == true) {
      return null;
    }
    final allDay = item['isAllDay'] == true;
    String? text(Object? value) =>
        value is String && value.trim().isNotEmpty ? value.trim() : null;
    final begins = allDay
        ? DateTime(start.year, start.month, start.day)
        : start.toLocal();
    final title = text(item['subject']) ?? '';
    return EventRecord(
      id: Object.hash(title, begins),
      title: title,
      description: text(item['bodyPreview']),
      location: text((item['location'] as Map?)?['displayName']),
      start: begins,
      end: allDay
          ? DateTime(end.year, end.month, end.day - 1, 23, 59)
          : end.toLocal(),
      allDay: allDay,
      color: _outlookColor,
      recurrence: Recurrence.none,
      recurrenceEnd: null,
      reminderMinutes: null,
      createdAt: begins,
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _client.close();
    super.dispose();
  }
}
