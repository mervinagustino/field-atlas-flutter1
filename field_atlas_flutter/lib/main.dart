// ignore_for_file: deprecated_member_use

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import 'models/survey_repository.dart';
import 'models/telemetry.dart';
import 'services/spp_client.dart';
import 'widgets/field_painters.dart';

const _background = Color(0xFF0B1516);
const _panel = Color(0xFF142324);
const _teal = Color(0xFF42D6C3);
const _copper = Color(0xFFE39A62);

const _profiles = <({String name, String category, Color color})>[
  (name: 'Gold', category: 'NON-FERROUS', color: Color(0xFFFFD700)),
  (name: 'Silver', category: 'NON-FERROUS', color: Color(0xFFE0E6ED)),
  (name: 'Brass / Bronze', category: 'NON-FERROUS', color: Color(0xFFCD7F32)),
  (name: 'Copper', category: 'NON-FERROUS', color: Color(0xFFE87A3E)),
  (name: 'Platinum', category: 'NON-FERROUS', color: Color(0xFFA8DADC)),
  (name: 'Rhodium', category: 'NON-FERROUS', color: Color(0xFFC77DFF)),
  (name: 'Palladium', category: 'NON-FERROUS', color: Color(0xFF72EFDD)),
  (name: 'Iron', category: 'FERROUS', color: Color(0xFFFF3B30)),
  (name: 'Steel', category: 'FERROUS', color: Color(0xFFFF7A00)),
  (name: 'Nickel', category: 'FERROUS', color: Color(0xFFFFBE0B)),
  (name: 'Chromium', category: 'FERROUS', color: Color(0xFF4CC9F0)),
  (name: 'Sand dry', category: 'GROUND', color: Color(0xFFF4A261)),
  (name: 'Soil moist', category: 'GROUND', color: Color(0xFF2EC4B6)),
  (name: 'Void: water test', category: 'VOID TEST', color: Color(0xFF00B4D8)),
  (name: 'Void: air test', category: 'VOID TEST', color: Color(0xFFF1FAEE)),
  (name: 'Void: filled test', category: 'VOID TEST', color: Color(0xFFB5179E)),
];

void main() => runApp(const FieldAtlasApp());

class FieldAtlasApp extends StatelessWidget {
  const FieldAtlasApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Field Atlas',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          brightness: Brightness.dark,
          scaffoldBackgroundColor: _background,
          colorScheme: ColorScheme.fromSeed(
              seedColor: _teal, brightness: Brightness.dark),
          sliderTheme: const SliderThemeData(
              showValueIndicator: ShowValueIndicator.onDrag),
        ),
        home: const ScannerHome(),
      );
}

class ScannerHome extends StatefulWidget {
  const ScannerHome({super.key});
  @override
  State<ScannerHome> createState() => _ScannerHomeState();
}

class _ScannerHomeState extends State<ScannerHome> {
  final _client = SppClient();
  final _repository = SurveyRepository();
  final _gridKey = GlobalKey();
  final List<double> _signalHistory = [];
  final List<double> _grid = List<double>.filled(64, 0);
  final List<bool> _occupied = List<bool>.filled(64, false);
  final List<SurveySession> _sessions = [];
  StreamSubscription<ScannerTelemetry>? _telemetrySubscription;
  List<Map<String, String>> _paired = [];
  ScannerTelemetry? _state;
  int _tab = 0, _selectedCell = 0;
  String? _selectedAddress, _activeSessionId;
  String _connectionLabel =
      'Pair the ESP32 in Android Bluetooth settings first';
  double _gain = 1;
  int _threshold = 60;
  bool _busy = false, _bars = false, _surface = false, _settingsSeen = false;

  bool get _connected => _client.isConnected;
  Color get _profileColor {
    final parsed = int.tryParse(
        (_state?.profileColor ?? '').replaceFirst('#', ''),
        radix: 16);
    return parsed == null ? _teal : Color(0xFF000000 | parsed);
  }

  SurveySession? get _activeSession {
    for (final session in _sessions) {
      if (session.id == _activeSessionId) return session;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _telemetrySubscription =
        _client.telemetry.listen(_onTelemetry, onError: (Object e) {
      if (mounted) setState(() => _connectionLabel = 'SPP read error: $e');
    });
    _restoreSessions();
  }

  Future<void> _restoreSessions() async {
    final loaded = await _repository.load();
    if (!mounted) return;
    setState(() => _sessions.addAll(loaded));
  }

  void _onTelemetry(ScannerTelemetry next) {
    if (!mounted) return;
    final signal = next.signalPct ?? next.anomalyPct;
    setState(() {
      _state = next;
      if (!_settingsSeen) {
        _gain = next.digitalGain.clamp(.25, 8);
        _threshold = next.thresholdMv.clamp(1, 3000);
        _settingsSeen = true;
      }
      if (signal != null) {
        _signalHistory.add(signal.toDouble().clamp(0, 100));
        if (_signalHistory.length > 100) _signalHistory.removeAt(0);
      }
      _connectionLabel = 'Connected · ${next.firmwareVersion}';
    });
  }

  Future<void> _loadPairedDevices() async {
    setState(() {
      _busy = true;
      _connectionLabel = 'Requesting Android Bluetooth permission…';
    });
    try {
      final devices = await _client.pairedDevices();
      if (!mounted) return;
      setState(() {
        _paired = devices;
        _connectionLabel = devices.isEmpty
            ? 'Pair FieldAtlas-v8 in Android Bluetooth settings, then reload'
            : 'Select the paired ESP32 scanner';
        _selectedAddress = null;
      });
    } catch (error) {
      if (mounted) setState(() => _connectionLabel = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _connect(String address) async {
    final matches = _paired.where((d) => d['address'] == address);
    final device = matches.isEmpty ? <String, String>{} : matches.first;
    setState(() {
      _busy = true;
      _connectionLabel = 'Connecting over Bluetooth SPP…';
    });
    try {
      final ok = await _client.connect(address);
      if (!ok) {
        throw StateError(
            'Could not connect. Confirm the scanner is powered and paired.');
      }
      if (!mounted) return;
      setState(() {
        _selectedAddress = address;
        _connectionLabel = 'Connected · ${device['name'] ?? address}';
      });
      await _client.ping();
    } catch (error) {
      if (mounted) {
        setState(() {
          _selectedAddress = null;
          _connectionLabel = error.toString();
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _disconnect() async {
    await _client.disconnect();
    if (mounted) {
      setState(() {
        _connectionLabel = 'Disconnected';
        _selectedAddress = null;
      });
    }
  }

  Future<void> _startSession() async {
    final controller = TextEditingController(
        text: 'Survey ${DateTime.now().toLocal().toString().substring(0, 16)}');
    final name = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
              title: const Text('Start survey session'),
              content: TextField(
                  controller: controller,
                  maxLength: 48,
                  decoration: const InputDecoration(labelText: 'Session name')),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('CANCEL')),
                FilledButton(
                    onPressed: () =>
                        Navigator.pop(context, controller.text.trim()),
                    child: const Text('START'))
              ],
            ));
    if (name == null || name.isEmpty) return;
    final session = SurveySession(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        name: name,
        startedAt: DateTime.now());
    setState(() {
      _sessions.insert(0, session);
      _activeSessionId = session.id;
      _grid.fillRange(0, 64, 0);
      _occupied.fillRange(0, 64, false);
    });
    await _persistSessions();
  }

  Future<void> _stopSession() async {
    setState(() => _activeSessionId = null);
    await _persistSessions();
  }

  Future<void> _markSample() async {
    final reading = _state?.signalPct ?? _state?.anomalyPct;
    if (reading == null) {
      _snack('No valid signal measurement is available yet.');
      return;
    }
    if (_activeSession == null) {
      _snack('Start a survey session before marking a reading.');
      return;
    }
    final point = SurveyPoint(
        cell: _selectedCell + 1,
        value: reading,
        profile: _state?.profileName ?? '—',
        sensor: _state?.magSensor ?? 'NONE',
        time: DateTime.now());
    final index = _sessions.indexWhere((s) => s.id == _activeSessionId);
    if (index < 0) return;
    final previous = _sessions[index];
    setState(() {
      _sessions[index] = SurveySession(
          id: previous.id,
          name: previous.name,
          startedAt: previous.startedAt,
          points: [...previous.points, point]);
      _grid[_selectedCell] = reading.toDouble();
      _occupied[_selectedCell] = true;
    });
    await _persistSessions();
  }

  Future<void> _selectSession(SurveySession? session) async {
    if (session == null) return;
    setState(() {
      _activeSessionId = session.id;
      _grid.fillRange(0, 64, 0);
      _occupied.fillRange(0, 64, false);
      for (final point in session.points) {
        if (point.cell >= 1 && point.cell <= 64) {
          _grid[point.cell - 1] = point.value.toDouble();
          _occupied[point.cell - 1] = true;
        }
      }
    });
  }

  Future<void> _clearGrid() async {
    final session = _activeSession;
    if (session == null) {
      setState(() {
        _grid.fillRange(0, 64, 0);
        _occupied.fillRange(0, 64, false);
      });
      return;
    }
    final index = _sessions.indexWhere((s) => s.id == session.id);
    if (index >= 0) {
      setState(() => _sessions[index] = SurveySession(
          id: session.id, name: session.name, startedAt: session.startedAt));
    }
    setState(() {
      _grid.fillRange(0, 64, 0);
      _occupied.fillRange(0, 64, false);
    });
    await _persistSessions();
  }

  Future<void> _exportSession(SurveySession session) async {
    final csv = _repository.toCsv(session);
    final file =
        File('${Directory.systemTemp.path}/field-atlas-${session.id}.csv');
    await file.writeAsBytes(utf8.encode(csv), flush: true);
    await SharePlus.instance.share(ShareParams(
        files: [XFile(file.path, mimeType: 'text/csv')],
        subject: session.name,
        title: 'Export survey CSV'));
  }

  Future<void> _deleteSession(SurveySession session) async {
    setState(() {
      _sessions.removeWhere((s) => s.id == session.id);
      if (_activeSessionId == session.id) _activeSessionId = null;
    });
    await _persistSessions();
  }

  Future<void> _persistSessions() => _repository.save(_sessions);

  Future<void> _sendGain(double value) async {
    setState(() => _gain = value);
    try {
      await _client.setGain(value);
    } catch (error) {
      _snack('$error');
    }
  }

  Future<void> _sendThreshold(double value) async {
    setState(() => _threshold = value.round());
    try {
      await _client.setThreshold(value.round());
    } catch (error) {
      _snack('$error');
    }
  }

  void _selectCell(TapDownDetails details) {
    final render = _gridKey.currentContext?.findRenderObject();
    if (render is! RenderBox) return;
    final local = render.globalToLocal(details.globalPosition);
    final size = render.size;
    final col = (local.dx / size.width * 8).floor().clamp(0, 7);
    final row = (local.dy / size.height * 8).floor().clamp(0, 7);
    setState(() => _selectedCell = row * 8 + col);
  }

  void _snack(String message) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(message)));

  @override
  void dispose() {
    _telemetrySubscription?.cancel();
    unawaited(_client.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      _scanPage(),
      _surveyPage(),
      _sessionsPage(),
      _profilesPage()
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('FIELD ATLAS',
                  style: TextStyle(
                      fontSize: 16,
                      letterSpacing: 1.6,
                      fontWeight: FontWeight.bold)),
              Text('ANDROID COMPANION · v8.0',
                  style: TextStyle(
                      fontSize: 9, color: Colors.white54, letterSpacing: 1))
            ]),
        actions: [
          IconButton(
              tooltip: _connected ? 'Disconnect' : 'Load paired devices',
              onPressed: _busy
                  ? null
                  : (_connected ? _disconnect : _loadPairedDevices),
              icon: Icon(_connected
                  ? Icons.bluetooth_connected
                  : Icons.bluetooth_searching))
        ],
      ),
      body: SafeArea(child: pages[_tab]),
      bottomNavigationBar: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (v) => setState(() => _tab = v),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.radar), label: 'SCAN'),
            NavigationDestination(icon: Icon(Icons.grid_on), label: 'SURVEY'),
            NavigationDestination(
                icon: Icon(Icons.folder_open), label: 'SESSIONS'),
            NavigationDestination(
                icon: Icon(Icons.palette_outlined), label: 'PROFILES'),
          ]),
    );
  }

  Widget _scanPage() => ListView(padding: const EdgeInsets.all(16), children: [
        _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.circle, size: 10, color: _connected ? _teal : _copper),
            const SizedBox(width: 8),
            Expanded(
                child: Text(_connectionLabel,
                    style: const TextStyle(fontWeight: FontWeight.w600))),
            if (_busy)
              const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2))
          ]),
          if (!_connected) ...[
            if (_paired.isEmpty)
              Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                      onPressed: _busy ? null : _loadPairedDevices,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Load paired ESP32 devices')))
            else
              DropdownButton<String>(
                  isExpanded: true,
                  hint: const Text('Select paired scanner'),
                  value: _selectedAddress,
                  items: _paired
                      .map((d) => DropdownMenuItem(
                          value: d['address'],
                          child: Text(
                              '${d['name'] ?? 'Bluetooth device'} · ${d['address'] ?? ''}')))
                      .toList(),
                  onChanged: (address) {
                    if (address != null) _connect(address);
                  }),
          ],
          Text(
              'Device ${_state?.deviceId ?? '—'}   ·   firmware ${_state?.firmwareVersion ?? '—'}   ·   sensor ${_state?.magSensor ?? '—'}',
              style: const TextStyle(color: Colors.white60, fontSize: 11)),
        ])),
        const SizedBox(height: 12),
        _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Expanded(
                child: Text('LIVE RESPONSE',
                    style: TextStyle(
                        letterSpacing: 1.3, fontWeight: FontWeight.bold))),
            SegmentedButton<bool>(segments: const [
              ButtonSegment(value: false, label: Text('WAVE')),
              ButtonSegment(value: true, label: Text('BARS'))
            ], selected: {
              _bars
            }, onSelectionChanged: (s) => setState(() => _bars = s.first))
          ]),
          SizedBox(
              height: 150,
              child: CustomPaint(
                  painter: SignalPainter(_signalHistory,
                      bars: _bars, color: _profileColor),
                  child: const SizedBox.expand())),
          Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 14,
              runSpacing: 8,
              children: [
                Text(
                    'Signal ${_state?.signalPct == null ? '—' : '${_state!.signalPct}%'}'),
                Text(
                    'Anomaly ${_state?.anomalyPct == null ? '—' : '${_state!.anomalyPct}%'}'),
                Text(_state?.targetHit == true ? 'TARGET RESPONSE' : 'SCANNING',
                    style: TextStyle(
                        color: _state?.targetHit == true
                            ? _profileColor
                            : Colors.white60))
              ]),
        ])),
        const SizedBox(height: 12),
        _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('SCANNER CONTROLS',
              style:
                  TextStyle(letterSpacing: 1.2, fontWeight: FontWeight.bold)),
          Row(children: [
            const SizedBox(width: 56, child: Text('Gain')),
            Expanded(
                child: Slider(
                    value: _gain.clamp(.25, 8),
                    min: .25,
                    max: 8,
                    divisions: 31,
                    label: '${_gain.toStringAsFixed(2)}×',
                    onChanged: (v) => setState(() => _gain = v),
                    onChangeEnd: _sendGain)),
            Text('${_gain.toStringAsFixed(2)}×')
          ]),
          Row(children: [
            const SizedBox(width: 56, child: Text('RX mV')),
            Expanded(
                child: Slider(
                    value: _threshold.toDouble().clamp(1, 3000),
                    min: 1,
                    max: 3000,
                    divisions: 2999,
                    label: '$_threshold',
                    onChanged: (v) => setState(() => _threshold = v.round()),
                    onChangeEnd: _sendThreshold)),
            Text('$_threshold')
          ]),
          const Text(
              'Digital response scaling is separate from analog MCP600 gain. Threshold is bounded by firmware.',
              style: TextStyle(color: Colors.white54, fontSize: 11)),
        ])),
        const SizedBox(height: 12),
        _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('CURRENT PROFILE RESPONSE',
              style:
                  TextStyle(letterSpacing: 1.1, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Row(children: [
            Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                    color: _profileColor, shape: BoxShape.circle)),
            const SizedBox(width: 8),
            Expanded(
                child: Text(
                    '${_state?.profileName ?? '—'} · ${_state?.mode ?? '—'}')),
            Text(
                '${_state?.similarityPct == null ? '—' : '${_state!.similarityPct}%'} match')
          ]),
          const SizedBox(height: 4),
          Text(
              'Experimental signature match · not verified metal identification',
              style: TextStyle(color: _copper.withOpacity(.9), fontSize: 11))
        ])),
        const SizedBox(height: 12),
        _card(Wrap(spacing: 18, runSpacing: 8, children: [
          Text('RX ${_state?.rxEnvelopeMv.toStringAsFixed(1) ?? '—'} mV'),
          Text('ΔRX ${_state?.rxExcessMv?.toStringAsFixed(1) ?? '—'} mV'),
          Text('ΔB ${_state?.magDeltaG?.toStringAsFixed(5) ?? '—'} G'),
          Text(
              'TX ${_state?.txEnabled == true ? 'ON' : 'OFF'} · ${_state?.frequencyHz ?? 0} Hz')
        ])),
        const Padding(
            padding: EdgeInsets.only(top: 12),
            child: Text(
                'Response values are measurements from one selected sensor source. The app does not infer target shape, depth, distance, or probability.',
                style: TextStyle(color: Colors.white54, fontSize: 11))),
      ]);

  Widget _surveyPage() {
    final session = _activeSession;
    return ListView(padding: const EdgeInsets.all(16), children: [
      _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Expanded(
            child: Text('MANUAL SURVEY',
                style:
                    TextStyle(letterSpacing: 1.3, fontWeight: FontWeight.bold)),
          ),
          SegmentedButton<bool>(segments: const [
            ButtonSegment(value: false, label: Text('2D')),
            ButtonSegment(value: true, label: Text('3D'))
          ], selected: {
            _surface
          }, onSelectionChanged: (s) => setState(() => _surface = s.first))
        ]),
        const SizedBox(height: 5),
        Text(
            session?.name ??
                'No session selected · positions are marked manually',
            style: const TextStyle(color: Colors.white60, fontSize: 12)),
        const SizedBox(height: 12),
        SizedBox(
            height: _surface ? 300 : 300,
            child: GestureDetector(
                key: _gridKey,
                onTapDown: _selectCell,
                child: CustomPaint(
                    painter: SurveyPainter(_grid, _profileColor, _selectedCell,
                        surface: _surface),
                    child: const SizedBox.expand()))),
        const SizedBox(height: 8),
        Text(
            'Cell ${_selectedCell + 1} · ${_occupied[_selectedCell] ? '${_grid[_selectedCell].toStringAsFixed(0)}% response' : 'no saved reading'}',
            style: const TextStyle(color: Colors.white70)),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          FilledButton.icon(
              onPressed: session == null ? _startSession : _markSample,
              icon: Icon(
                  session == null ? Icons.play_arrow : Icons.add_location_alt),
              label: Text(
                  session == null ? 'START SESSION' : 'MARK LIVE READING')),
          if (session != null)
            OutlinedButton.icon(
                onPressed: _stopSession,
                icon: const Icon(Icons.stop),
                label: const Text('STOP')),
          OutlinedButton.icon(
              onPressed: _clearGrid,
              icon: const Icon(Icons.delete_outline),
              label: const Text('CLEAR GRID')),
          if (session != null)
            OutlinedButton.icon(
                onPressed: () => _exportSession(session),
                icon: const Icon(Icons.ios_share),
                label: const Text('EXPORT CSV')),
        ]),
      ])),
      const SizedBox(height: 12),
      _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('LIVE SAMPLE',
            style: TextStyle(letterSpacing: 1.2, fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        Text(
            'Signal ${_state?.signalPct == null ? '—' : '${_state!.signalPct}%'} · ${_state?.profileName ?? 'no profile'} · ${_state?.magSensor ?? 'sensor unavailable'}'),
        const SizedBox(height: 6),
        const Text(
            'The app stores a reading only when you choose a grid cell and press MARK LIVE READING. There is no GPS or position encoder.',
            style: TextStyle(color: Colors.white54, fontSize: 11))
      ])),
      const Padding(
          padding: EdgeInsets.only(top: 12),
          child: Text(
              'The 3D-style surface lifts cells by relative measured response. It is a map view, not a model of a buried object.',
              style: TextStyle(color: Colors.white54, fontSize: 11))),
    ]);
  }

  Widget _sessionsPage() {
    if (_sessions.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.folder_open, size: 42, color: _teal),
            const SizedBox(height: 12),
            const Text('No saved survey sessions'),
            const SizedBox(height: 12),
            FilledButton.icon(
                onPressed: _startSession,
                icon: const Icon(Icons.add),
                label: const Text('START A SURVEY')),
          ]),
        ),
      );
    }
    return ListView(padding: const EdgeInsets.all(16), children: [
      Row(children: [
        const Expanded(
            child: Text('SAVED ON THIS PHONE',
                style: TextStyle(
                    letterSpacing: 1.2, fontWeight: FontWeight.bold))),
        TextButton.icon(
            onPressed: _startSession,
            icon: const Icon(Icons.add),
            label: const Text('NEW')),
      ]),
      const Text(
          'Sessions are stored locally in app preferences and are not uploaded.',
          style: TextStyle(color: Colors.white54, fontSize: 11)),
      const SizedBox(height: 10),
      for (final session in _sessions)
        _card(ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(session.name),
          subtitle: Text(
              '${session.points.length} manual samples · ${session.startedAt.toLocal()}'),
          onTap: () {
            setState(() => _tab = 1);
            _selectSession(session);
          },
          trailing: PopupMenuButton<String>(
            onSelected: (value) {
              if (value == 'export') _exportSession(session);
              if (value == 'delete') _deleteSession(session);
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'export', child: Text('Export CSV')),
              PopupMenuItem(value: 'delete', child: Text('Delete session')),
            ],
            child: const Icon(Icons.more_vert),
          ),
        )),
    ]);
  }

  Widget _profilesPage() =>
      ListView(padding: const EdgeInsets.all(16), children: [
        _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('REGISTERED PROFILE PALETTE',
              style:
                  TextStyle(letterSpacing: 1.2, fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          const Text(
              'The current firmware selects one profile at a time. Colors identify the configured profile or experimental match; they do not confirm material identity.',
              style: TextStyle(color: Colors.white54, fontSize: 11)),
          const SizedBox(height: 12),
          for (final group in [
            'NON-FERROUS',
            'FERROUS',
            'GROUND',
            'VOID TEST'
          ]) ...[
            Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Text(group,
                    style: const TextStyle(
                        color: _teal,
                        fontSize: 11,
                        letterSpacing: 1.4,
                        fontWeight: FontWeight.bold))),
            for (var i = 0; i < _profiles.length; i++)
              if (_profiles[i].category == group) _profileRow(i),
          ]
        ]))
      ]);

  Widget _profileRow(int index) {
    final profile = _profiles[index];
    final active =
        _state?.profileName.toLowerCase() == profile.name.toLowerCase();
    return Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
            color: active
                ? profile.color.withOpacity(.16)
                : Colors.white.withOpacity(.025),
            borderRadius: BorderRadius.circular(9),
            border: Border.all(
                color:
                    active ? profile.color.withOpacity(.6) : Colors.white10)),
        child: Row(children: [
          Container(
              width: 13,
              height: 13,
              decoration:
                  BoxDecoration(color: profile.color, shape: BoxShape.circle)),
          const SizedBox(width: 10),
          Expanded(child: Text(profile.name)),
          if (active)
            const Text('ACTIVE',
                style: TextStyle(color: _teal, fontSize: 10, letterSpacing: 1)),
          if (_state?.classifiedProfileId == index)
            const Text('MATCH',
                style:
                    TextStyle(color: _copper, fontSize: 10, letterSpacing: 1))
        ]));
  }

  Widget _card(Widget child) => Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
          color: _panel,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white10)),
      child: child);
}
