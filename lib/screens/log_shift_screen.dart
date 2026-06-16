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
  final _formKey = GlobalKey<FormState>();
  final _startOdoCtrl = TextEditingController();
  final _endOdoCtrl = TextEditingController();
  final _purposeCtrl = TextEditingController(text: 'Food Delivery Shift');
  final _destCtrl = TextEditingController();

  DateTime _date = DateTime.now();
  TimeOfDay _startTime = TimeOfDay.now();
  TimeOfDay _endTime = TimeOfDay.now();
  int? _distance;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _startOdoCtrl.addListener(_recalculate);
    _endOdoCtrl.addListener(_recalculate);
    _loadLastDestination();
  }

  Future<void> _loadLastDestination() async {
    final last = await SettingsService.instance.getLastDestination();
    if (mounted) setState(() => _destCtrl.text = last);
  }

  @override
  void dispose() {
    _startOdoCtrl.dispose();
    _endOdoCtrl.dispose();
    _purposeCtrl.dispose();
    _destCtrl.dispose();
    super.dispose();
  }

  void _recalculate() {
    final start = int.tryParse(_startOdoCtrl.text.trim());
    final end = int.tryParse(_endOdoCtrl.text.trim());
    setState(() {
      _distance = (start != null && end != null) ? end - start : null;
    });
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _pickTime(bool isStart) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: isStart ? _startTime : _endTime,
    );
    if (picked != null) {
      setState(() {
        if (isStart) {
          _startTime = picked;
        } else {
          _endTime = picked;
        }
      });
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    if (_distance == null || _distance! <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('End odometer must be greater than start.'),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
      return;
    }

    setState(() => _saving = true);

    final tzOffset =
        await SettingsService.instance.getTimezoneOffsetMinutes();
    final now = _timestampWithOffset(tzOffset);
    final destination = _destCtrl.text.trim();
    await SettingsService.instance.setLastDestination(destination);

    final shift = ShiftEntry(
      tripId: const Uuid().v4(),
      date: _isoDate(_date),
      startTime: _hhmm(_startTime),
      endTime: _hhmm(_endTime),
      startOdometer: int.parse(_startOdoCtrl.text.trim()),
      endOdometer: int.parse(_endOdoCtrl.text.trim()),
      distanceKms: _distance!,
      purpose: _purposeCtrl.text.trim(),
      destinationDescription: destination,
      createdAt: now,
    );

    await DatabaseHelper.instance.insertShift(shift);
    dataRefreshNotifier.value++;

    String sheetNote = '';
    final sheetId = await SettingsService.instance.getSpreadsheetId();
    if (sheetId != null && sheetId.isNotEmpty) {
      final result =
          await SheetsService.instance.appendShift(shift, sheetId);
      sheetNote = switch (result) {
        SheetsResult.success => ' · Synced to Sheets ✓',
        SheetsResult.notSignedIn => ' · Sign in to sync',
        SheetsResult.notFound => ' · Spreadsheet not found',
        SheetsResult.forbidden => ' · No access to spreadsheet',
        SheetsResult.error => ' · Sheets sync failed',
      };
    }

    if (!mounted) return;
    setState(() => _saving = false);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Shift saved$sheetNote'),
        duration: const Duration(seconds: 3),
      ),
    );

    _reset();
  }

  Future<void> _reset() async {
    final lastDest = await SettingsService.instance.getLastDestination();
    _formKey.currentState?.reset();
    _startOdoCtrl.clear();
    _endOdoCtrl.clear();
    _purposeCtrl.text = 'Food Delivery Shift';
    _destCtrl.text = lastDest;
    setState(() {
      _date = DateTime.now();
      _startTime = TimeOfDay.now();
      _endTime = TimeOfDay.now();
      _distance = null;
    });
  }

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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Log Shift')),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _label('Date & Time'),
                const SizedBox(height: 8),
                _TapField(
                  label: 'Date',
                  value: _displayDate(_date),
                  icon: Icons.calendar_today_rounded,
                  onTap: _pickDate,
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _TapField(
                        label: 'Start Time',
                        value: _hhmm(_startTime),
                        icon: Icons.schedule_rounded,
                        onTap: () => _pickTime(true),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _TapField(
                        label: 'End Time',
                        value: _hhmm(_endTime),
                        icon: Icons.schedule_rounded,
                        onTap: () => _pickTime(false),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                _label('Odometer'),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _startOdoCtrl,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly
                        ],
                        decoration:
                            const InputDecoration(labelText: 'Start (km)'),
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) {
                            return 'Required';
                          }
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _endOdoCtrl,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly
                        ],
                        decoration:
                            const InputDecoration(labelText: 'End (km)'),
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) {
                            return 'Required';
                          }
                          return null;
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _DistanceBadge(distance: _distance),
                const SizedBox(height: 24),
                _label('Details'),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _purposeCtrl,
                  decoration: const InputDecoration(labelText: 'Purpose'),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Required' : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _destCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Area / Destination',
                    hintText: 'e.g. Downtown Toronto, North York',
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Required' : null,
                ),
                const SizedBox(height: 28),
                ElevatedButton(
                  onPressed: _saving ? null : _save,
                  child: _saving
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white),
                        )
                      : const Text('Save Shift'),
                ),
                const SizedBox(height: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _label(String text) => Text(
        text.toUpperCase(),
        style: const TextStyle(
          color: Color(0xFF6B7280),
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.2,
        ),
      );

  static String _isoDate(DateTime d) =>
      '${d.year}-${_p(d.month)}-${_p(d.day)}';

  static String _hhmm(TimeOfDay t) => '${_p(t.hour)}:${_p(t.minute)}';

  static String _p(int n) => n.toString().padLeft(2, '0');

  static String _displayDate(DateTime d) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    return '${months[d.month - 1]} ${d.day}, ${d.year}';
  }
}

class _TapField extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final VoidCallback onTap;

  const _TapField({
    required this.label,
    required this.value,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFF2D3252)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      style: const TextStyle(
                          color: Color(0xFF9CA3AF), fontSize: 12)),
                  const SizedBox(height: 2),
                  Text(value,
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w500)),
                ],
              ),
            ),
            Icon(icon, color: colors.primary, size: 18),
          ],
        ),
      ),
    );
  }
}

class _DistanceBadge extends StatelessWidget {
  final int? distance;
  const _DistanceBadge({required this.distance});

  @override
  Widget build(BuildContext context) {
    final isValid = distance != null && distance! > 0;
    final isInvalid = distance != null && distance! <= 0;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: isValid
            ? const Color(0xFF0D2818)
            : isInvalid
                ? const Color(0xFF2D1515)
                : const Color(0xFF1A1D2E),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isValid
              ? const Color(0xFF22C55E)
              : isInvalid
                  ? const Color(0xFFEF4444)
                  : const Color(0xFF2D3252),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const Text('Distance',
              style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 14)),
          if (distance == null)
            const Text('— km',
                style: TextStyle(color: Color(0xFF4B5563), fontSize: 14))
          else if (isInvalid)
            const Text('End must be greater than start',
                style: TextStyle(color: Color(0xFFEF4444), fontSize: 13))
          else
            Text(
              '$distance km',
              style: const TextStyle(
                  color: Color(0xFF22C55E),
                  fontSize: 20,
                  fontWeight: FontWeight.bold),
            ),
        ],
      ),
    );
  }
}
