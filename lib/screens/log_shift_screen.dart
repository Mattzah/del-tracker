import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';
import '../app_state.dart';
import '../models/shift_entry.dart';
import '../database/database_helper.dart';
import '../services/settings_service.dart';
import '../services/sheets_service.dart';

class LogShiftScreen extends StatefulWidget {
  const LogShiftScreen({super.key});

  @override
  State<LogShiftScreen> createState() => _LogShiftScreenState();
}

class _LogShiftScreenState extends State<LogShiftScreen> {
  final _odoCtrl = TextEditingController();
  bool _shiftActive = false;
  bool _busy = false;

  // Persisted state for the in-progress shift
  String _activeTripId = '';
  String _activeDate = '';
  String _activeStartTime = '';
  int _activeStartOdo = 0;

  @override
  void initState() {
    super.initState();
    _loadState();
  }

  @override
  void dispose() {
    _odoCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadState() async {
    final tripId = await SettingsService.instance.getActiveTripId();
    if (tripId != null && tripId.isNotEmpty) {
      final date = await SettingsService.instance.getActiveDate() ?? '';
      final startTime =
          await SettingsService.instance.getActiveStartTime() ?? '';
      final startOdo =
          await SettingsService.instance.getActiveStartOdometer() ?? 0;
      if (mounted) {
        setState(() {
          _shiftActive = true;
          _activeTripId = tripId;
          _activeDate = date;
          _activeStartTime = startTime;
          _activeStartOdo = startOdo;
        });
      }
    }
  }

  Future<void> _startShift() async {
    final startOdo = int.tryParse(_odoCtrl.text.trim());
    if (startOdo == null) {
      _snack('Enter a valid odometer reading.', isError: true);
      return;
    }

    setState(() => _busy = true);

    final sheetId = await SettingsService.instance.getSpreadsheetId();
    if (sheetId == null || sheetId.isEmpty) {
      setState(() => _busy = false);
      _snack('No spreadsheet ID — configure it in Settings.', isError: true);
      return;
    }
    if (!SheetsService.instance.isSignedIn) {
      setState(() => _busy = false);
      _snack('Sign in to Google in Settings first.', isError: true);
      return;
    }

    final tzOffset =
        await SettingsService.instance.getTimezoneOffsetMinutes();
    final nowLocal = _localNow(tzOffset);
    final date = _isoDate(nowLocal);
    final startTime = _hhmm(nowLocal);
    final createdAt = _timestampWithOffset(tzOffset);
    final tripId = const Uuid().v4();
    final purpose = await SettingsService.instance.getPurpose();
    final destination = await SettingsService.instance.getLastDestination();

    final result = await SheetsService.instance.startShift(
      tripId: tripId,
      date: date,
      startTime: startTime,
      startOdometer: startOdo,
      purpose: purpose,
      destination: destination,
      createdAt: createdAt,
      spreadsheetId: sheetId,
    );

    if (!mounted) return;
    setState(() => _busy = false);

    if (result != SheetsResult.success) {
      _snack(_sheetsError(result), isError: true);
      return;
    }

    await SettingsService.instance.saveActiveShift(
      tripId: tripId,
      date: date,
      startTime: startTime,
      startOdometer: startOdo,
    );

    if (!mounted) return;
    setState(() {
      _shiftActive = true;
      _activeTripId = tripId;
      _activeDate = date;
      _activeStartTime = startTime;
      _activeStartOdo = startOdo;
      _odoCtrl.clear();
    });

    _snack('Shift started — $startTime, ${_fmtNum(startOdo)} km');
  }

  Future<void> _endShift() async {
    final endOdo = int.tryParse(_odoCtrl.text.trim());
    if (endOdo == null) {
      _snack('Enter a valid odometer reading.', isError: true);
      return;
    }
    if (endOdo <= _activeStartOdo) {
      _snack(
        'End odometer must be greater than start (${_fmtNum(_activeStartOdo)} km).',
        isError: true,
      );
      return;
    }

    setState(() => _busy = true);

    final sheetId = await SettingsService.instance.getSpreadsheetId();
    if (sheetId == null || sheetId.isEmpty) {
      setState(() => _busy = false);
      _snack('No spreadsheet ID — configure it in Settings.', isError: true);
      return;
    }

    final tzOffset =
        await SettingsService.instance.getTimezoneOffsetMinutes();
    final nowLocal = _localNow(tzOffset);
    final endTime = _hhmm(nowLocal);
    final createdAt = _timestampWithOffset(tzOffset);
    final distanceKms = endOdo - _activeStartOdo;

    final result = await SheetsService.instance.endShift(
      tripId: _activeTripId,
      endTime: endTime,
      endOdometer: endOdo,
      distanceKms: distanceKms,
      createdAt: createdAt,
      spreadsheetId: sheetId,
    );

    if (!mounted) return;

    if (result != SheetsResult.success) {
      setState(() => _busy = false);
      _snack(_sheetsError(result), isError: true);
      return;
    }

    final purpose = await SettingsService.instance.getPurpose();
    final destination = await SettingsService.instance.getLastDestination();

    final shift = ShiftEntry(
      tripId: _activeTripId,
      date: _activeDate,
      startTime: _activeStartTime,
      endTime: endTime,
      startOdometer: _activeStartOdo,
      endOdometer: endOdo,
      distanceKms: distanceKms,
      purpose: purpose,
      destinationDescription: destination,
      createdAt: createdAt,
    );

    await DatabaseHelper.instance.insertShift(shift);
    await SettingsService.instance.clearActiveShift();
    dataRefreshNotifier.value++;

    if (!mounted) return;
    setState(() {
      _busy = false;
      _shiftActive = false;
      _activeTripId = '';
      _activeDate = '';
      _activeStartTime = '';
      _activeStartOdo = 0;
      _odoCtrl.clear();
    });

    _snack('Shift ended — $distanceKms km logged!');
  }

  void _snack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor:
            isError ? Theme.of(context).colorScheme.error : null,
        duration: const Duration(seconds: 4),
      ),
    );
  }

  static String _sheetsError(SheetsResult r) => switch (r) {
        SheetsResult.notSignedIn => 'Sign in to Google in Settings.',
        SheetsResult.notFound =>
          'Spreadsheet not found — check the ID in Settings.',
        SheetsResult.forbidden =>
          'No access to spreadsheet — check sharing permissions.',
        SheetsResult.error =>
          'Sheets sync failed — check your internet connection.',
        SheetsResult.success => '',
      };

  static DateTime _localNow(int offsetMinutes) =>
      DateTime.now().toUtc().add(Duration(minutes: offsetMinutes));

  static String _timestampWithOffset(int offsetMinutes) {
    final utc = DateTime.now().toUtc();
    final local = utc.add(Duration(minutes: offsetMinutes));
    final sign = offsetMinutes <= 0 ? '-' : '+';
    final absMin = offsetMinutes.abs();
    final hh = (absMin ~/ 60).toString().padLeft(2, '0');
    final mm = (absMin % 60).toString().padLeft(2, '0');
    final dt = local.toIso8601String().split('.').first;
    return '$dt$sign$hh:$mm';
  }

  static String _isoDate(DateTime d) =>
      '${d.year}-${_p(d.month)}-${_p(d.day)}';

  static String _hhmm(DateTime d) => '${_p(d.hour)}:${_p(d.minute)}';

  static String _p(int n) => n.toString().padLeft(2, '0');

  static String _fmtNum(int n) => n.toString().replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (m) => '${m[1]},');

  @override
  Widget build(BuildContext context) {
    final isEnd = _shiftActive;

    return Scaffold(
      appBar: AppBar(title: const Text('Log Shift')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ── Status card ───────────────────────────────────────────────
              _StatusCard(
                active: isEnd,
                date: _activeDate,
                startTime: _activeStartTime,
                startOdo: _activeStartOdo,
              ),
              const SizedBox(height: 24),

              // ── Odometer field ────────────────────────────────────────────
              const Text(
                'ODOMETER',
                style: TextStyle(
                  color: Color(0xFF6B7280),
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.2,
                ),
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _odoCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  labelText: isEnd ? 'End (km)' : 'Start (km)',
                ),
                autofocus: true,
              ),
              const SizedBox(height: 28),

              // ── Action button ─────────────────────────────────────────────
              ElevatedButton(
                style: isEnd
                    ? ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFDC2626),
                        foregroundColor: Colors.white,
                      )
                    : null,
                onPressed: _busy
                    ? null
                    : (isEnd ? _endShift : _startShift),
                child: _busy
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      )
                    : Text(isEnd ? 'End Shift' : 'Start Shift'),
              ),

              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Status card ───────────────────────────────────────────────────────────────

class _StatusCard extends StatelessWidget {
  final bool active;
  final String date;
  final String startTime;
  final int startOdo;

  const _StatusCard({
    required this.active,
    required this.date,
    required this.startTime,
    required this.startOdo,
  });

  @override
  Widget build(BuildContext context) {
    if (!active) {
      return Card(
        color: const Color(0xFF1A1D2E),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: const Color(0xFF0D2818),
                  borderRadius: BorderRadius.circular(22),
                ),
                child: const Icon(Icons.directions_car_outlined,
                    color: Color(0xFF22C55E), size: 22),
              ),
              const SizedBox(width: 16),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Ready to start',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w600)),
                    SizedBox(height: 4),
                    Text('Enter your odometer reading and tap Start Shift.',
                        style: TextStyle(
                            color: Color(0xFF6B7280),
                            fontSize: 12,
                            height: 1.4)),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    final displayDate =
        date.isNotEmpty ? _displayDate(date) : '—';

    return Card(
      color: const Color(0xFF2D1515),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: const Color(0xFF450A0A),
                borderRadius: BorderRadius.circular(22),
              ),
              child: const Icon(Icons.timer_outlined,
                  color: Color(0xFFEF4444), size: 22),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Shift in progress',
                      style: TextStyle(
                          color: Color(0xFFEF4444),
                          fontSize: 16,
                          fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  _InfoRow(
                      label: 'Started',
                      value: '$displayDate at $startTime'),
                  const SizedBox(height: 2),
                  _InfoRow(
                      label: 'Start odo',
                      value: '${_fmtNum(startOdo)} km'),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _displayDate(String isoDate) {
    final d = DateTime.parse(isoDate);
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    return '${months[d.month - 1]} ${d.day}, ${d.year}';
  }

  static String _fmtNum(int n) => n.toString().replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (m) => '${m[1]},');
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;
  const _InfoRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text('$label: ',
            style: const TextStyle(
                color: Color(0xFF9CA3AF), fontSize: 12)),
        Text(value,
            style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w500)),
      ],
    );
  }
}
