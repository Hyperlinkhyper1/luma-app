import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../sync/server_access.dart';
import '../../../sync/sync_service.dart';

class AssistantRoutinesSnapshot {
  const AssistantRoutinesSnapshot({
    required this.routines,
    required this.timeZones,
    required this.webSearchAvailable,
  });

  final List<AssistantRoutine> routines;
  final List<String> timeZones;
  final bool webSearchAvailable;
}

class AssistantRoutine {
  const AssistantRoutine({
    required this.id,
    required this.title,
    required this.prompt,
    required this.hour,
    required this.minute,
    required this.timeZone,
    this.weekday,
    required this.enabled,
    this.searchQuery,
    this.searchPastDay = false,
    this.nextRunAt,
    this.runs = const [],
  });

  factory AssistantRoutine.fromJson(Map<String, dynamic> json) =>
      AssistantRoutine(
        id: json['id'] as String,
        title: json['title'] as String,
        prompt: json['prompt'] as String,
        hour: json['hour'] as int,
        minute: json['minute'] as int,
        timeZone: json['timeZone'] as String,
        weekday: json['weekday'] as int?,
        enabled: json['enabled'] as bool,
        searchQuery: json['searchQuery'] as String?,
        searchPastDay: json['searchPastDay'] as bool? ?? false,
        nextRunAt: _utcTime(json['nextRunAtMs'] as int?),
        runs: [
          for (final run in json['runs'] as List)
            AssistantRoutineRun.fromJson(run as Map<String, dynamic>),
        ],
      );

  final String id;
  final String title;
  final String prompt;
  final int hour;
  final int minute;
  final String timeZone;
  final int? weekday;
  final bool enabled;
  final String? searchQuery;
  final bool searchPastDay;
  final DateTime? nextRunAt;
  final List<AssistantRoutineRun> runs;
}

class AssistantRoutineRun {
  const AssistantRoutineRun({
    required this.scheduledAt,
    required this.completedAt,
    this.text,
    this.error,
  });

  factory AssistantRoutineRun.fromJson(Map<String, dynamic> json) =>
      AssistantRoutineRun(
        scheduledAt: _utcTime(json['scheduledAtMs'] as int)!,
        completedAt: _utcTime(json['completedAtMs'] as int)!,
        text: json['text'] as String?,
        error: json['error'] as String?,
      );

  final DateTime scheduledAt;
  final DateTime completedAt;
  final String? text;
  final String? error;
}

DateTime? _utcTime(int? milliseconds) => milliseconds == null
    ? null
    : DateTime.fromMillisecondsSinceEpoch(milliseconds, isUtc: true);

class AssistantRoutinesException implements Exception {
  const AssistantRoutinesException({this.code, this.message});

  final String? code;
  final String? message;
}

class AssistantRoutinesApi {
  AssistantRoutinesApi({required SyncService syncService, this._createClient})
    : _sync = syncService,
      _serverUrl = syncService.serverUrl,
      _token = syncService.authToken;

  final SyncService _sync;
  final String? _serverUrl;
  final String? _token;
  final http.Client Function()? _createClient;

  bool get belongsToCurrentSession =>
      _sync.serverReady &&
      _serverUrl != null &&
      _serverUrl == _sync.serverUrl &&
      _token != null &&
      _token == _sync.authToken;

  Future<AssistantRoutinesSnapshot> list() async {
    final json = await _request('GET');
    return AssistantRoutinesSnapshot(
      routines: [
        for (final routine in json['routines'] as List)
          AssistantRoutine.fromJson(routine as Map<String, dynamic>),
      ],
      timeZones: List<String>.from(json['timeZones'] as List),
      webSearchAvailable: json['webSearchAvailable'] as bool,
    );
  }

  Future<AssistantRoutine> save({
    String? id,
    required String title,
    required String prompt,
    required int hour,
    required int minute,
    required String timeZone,
    int? weekday,
    required bool enabled,
    String? searchQuery,
    bool searchPastDay = false,
  }) async {
    final json = await _request(
      id == null ? 'POST' : 'PUT',
      id: id,
      body: {
        'title': title,
        'prompt': prompt,
        'hour': hour,
        'minute': minute,
        'timeZone': timeZone,
        'weekday': weekday,
        'enabled': enabled,
        'searchQuery': searchQuery,
        'searchPastDay': searchPastDay,
      },
    );
    return AssistantRoutine.fromJson(json);
  }

  Future<void> delete(String id) async {
    await _request('DELETE', id: id);
  }

  Future<Map<String, dynamic>> _request(
    String method, {
    String? id,
    Map<String, dynamic>? body,
  }) async {
    if (!belongsToCurrentSession) {
      throw const AssistantRoutinesException(code: 'account_not_approved');
    }
    final base = Uri.parse(_serverUrl!);
    final url = base.replace(
      pathSegments: [
        ...base.pathSegments.where((segment) => segment.isNotEmpty),
        'api',
        'v1',
        'ai',
        'routines',
        ?id,
      ],
    );
    final request = http.Request(method, url)
      ..headers['Authorization'] = 'Bearer $_token';
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    final client = GatedServerClient(inner: _createClient?.call());
    try {
      final response = await client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 15));
      if (!belongsToCurrentSession) {
        throw const AssistantRoutinesException(code: 'account_not_approved');
      }
      if (response.statusCode == 204) return const {};
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      if (response.statusCode >= 200 &&
          response.statusCode < 300 &&
          data is Map<String, dynamic>) {
        return data;
      }
      throw AssistantRoutinesException(
        code: data is Map ? data['error'] as String? : null,
        message: data is Map ? data['message'] as String? : null,
      );
    } finally {
      client.close();
    }
  }
}
