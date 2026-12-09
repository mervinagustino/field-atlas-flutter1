import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class SurveyPoint {
  const SurveyPoint(
      {required this.cell,
      required this.value,
      required this.profile,
      required this.sensor,
      required this.time});
  final int cell, value;
  final String profile, sensor;
  final DateTime time;
  Map<String, Object?> toJson() => {
        'cell': cell,
        'value': value,
        'profile': profile,
        'sensor': sensor,
        'time': time.toIso8601String()
      };
  factory SurveyPoint.fromJson(Map<String, dynamic> j) => SurveyPoint(
      cell: (j['cell'] as num).toInt(),
      value: (j['value'] as num).toInt(),
      profile: '${j['profile']}',
      sensor: '${j['sensor']}',
      time: DateTime.tryParse('${j['time']}') ??
          DateTime.fromMillisecondsSinceEpoch(0));
}

class SurveySession {
  SurveySession(
      {required this.id,
      required this.name,
      required this.startedAt,
      this.points = const []});
  final String id, name;
  final DateTime startedAt;
  final List<SurveyPoint> points;
  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'startedAt': startedAt.toIso8601String(),
        'points': points.map((p) => p.toJson()).toList()
      };
  factory SurveySession.fromJson(Map<String, dynamic> j) => SurveySession(
      id: '${j['id']}',
      name: '${j['name']}',
      startedAt: DateTime.tryParse('${j['startedAt']}') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      points: (j['points'] as List? ?? [])
          .map((p) => SurveyPoint.fromJson(Map<String, dynamic>.from(p as Map)))
          .toList());
}

class SurveyRepository {
  static const _key = 'field_atlas_survey_sessions_v1';
  Future<List<SurveySession>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List)
          .map((x) =>
              SurveySession.fromJson(Map<String, dynamic>.from(x as Map)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> save(List<SurveySession> sessions) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        _key, jsonEncode(sessions.map((s) => s.toJson()).toList()));
  }

  String toCsv(SurveySession session) {
    final rows = <List<Object?>>[
      ['session', session.name],
      ['started_at', session.startedAt.toIso8601String()],
      ['cell_1_to_64', 'signal_pct', 'profile', 'sensor', 'sampled_at'],
      ...session.points.map((p) =>
          [p.cell, p.value, p.profile, p.sensor, p.time.toIso8601String()]),
    ];
    String esc(Object? value) {
      final s = '$value';
      return '"${s.replaceAll('"', '""')}"';
    }

    return rows.map((r) => r.map(esc).join(',')).join('\r\n');
  }
}
