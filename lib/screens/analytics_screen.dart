import 'dart:math';
import 'package:flutter/material.dart';
import '../app_state.dart';
import '../database/database_helper.dart';
import '../models/shift_entry.dart';
import '../services/settings_service.dart';

class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsData {
  final int businessKms;
  final int? annualKms;
  final List<ShiftEntry> shifts;

  _AnalyticsData(this.businessKms, this.annualKms, this.shifts);

  double? get percentage =>
      annualKms != null && annualKms! > 0
          ? (businessKms / annualKms!) * 100
          : null;
}

class _AnalyticsScreenState extends State<AnalyticsScreen> {
  late Future<_AnalyticsData> _future;

  @override
  void initState() {
    super.initState();
    _load();
    dataRefreshNotifier.addListener(_load);
  }

  @override
  void dispose() {
    dataRefreshNotifier.removeListener(_load);
    super.dispose();
  }

  void _load() {
    final future = _fetch();
    setState(() { _future = future; });
  }

  Future<_AnalyticsData> _fetch() async {
    final shifts = await DatabaseHelper.instance.getAllShifts();
    final businessKms = shifts.fold(0, (sum, s) => sum + s.distanceKms);

    // Try saved odometer settings first; fall back to shift data range.
    int? annualKms = await SettingsService.instance.getTotalAnnualKms();
    if (annualKms == null && shifts.isNotEmpty) {
      final minStart = shifts.map((s) => s.startOdometer).reduce(min);
      final maxEnd = shifts.map((s) => s.endOdometer).reduce(max);
      if (maxEnd > minStart) annualKms = maxEnd - minStart;
    }

    return _AnalyticsData(businessKms, annualKms, shifts);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Analytics'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surface,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${DateTime.now().year}',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.primary,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      body: FutureBuilder<_AnalyticsData>(
        future: _future,
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          return _AnalyticsBody(data: snapshot.data!);
        },
      ),
    );
  }
}

// ── Body ─────────────────────────────────────────────────────────────────────

class _AnalyticsBody extends StatelessWidget {
  final _AnalyticsData data;
  const _AnalyticsBody({required this.data});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final pct = data.percentage;

    return CustomScrollView(
      slivers: [
        // ── Dashboard section ──────────────────────────────────────────────
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
          sliver: SliverList(
            delegate: SliverChildListDelegate([
              _PercentageCard(percentage: pct),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _StatCard(
                      label: 'Business KMs',
                      value: _fmt(data.businessKms),
                      unit: 'km',
                      icon: Icons.work_rounded,
                      color: colors.primary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _StatCard(
                      label: 'Annual KMs',
                      value: data.annualKms != null
                          ? _fmt(data.annualKms!)
                          : '—',
                      unit: data.annualKms != null ? 'km' : '',
                      icon: Icons.calendar_today_rounded,
                      color: const Color(0xFF10B981),
                    ),
                  ),
                ],
              ),
              if (pct != null) ...[
                const SizedBox(height: 16),
                _ProgressCard(percentage: pct),
              ],
              if (data.businessKms == 0) ...[
                const SizedBox(height: 16),
                const _Banner(
                  message:
                      'No shifts logged yet. Tap "Log Shift" to record your first drive.',
                  icon: Icons.directions_car_outlined,
                ),
              ],
              const SizedBox(height: 16),
              const _CraNote(),
              const SizedBox(height: 24),
              // ── History header ──────────────────────────────────────────
              if (data.shifts.isNotEmpty) ...[
                const Text(
                  'SHIFT HISTORY',
                  style: TextStyle(
                    color: Color(0xFF6B7280),
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.5,
                  ),
                ),
                const SizedBox(height: 10),
              ],
            ]),
          ),
        ),

        // ── Shift cards ────────────────────────────────────────────────────
        if (data.shifts.isEmpty)
          const SliverToBoxAdapter(child: SizedBox.shrink())
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
            sliver: SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, i) {
                  if (i.isOdd) return const SizedBox(height: 10);
                  return _ShiftCard(shift: data.shifts[i ~/ 2]);
                },
                childCount: data.shifts.length * 2 - 1,
              ),
            ),
          ),
      ],
    );
  }

  static String _fmt(int n) => n.toString().replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (m) => '${m[1]},');
}

// ── Dashboard widgets ─────────────────────────────────────────────────────────

class _PercentageCard extends StatelessWidget {
  final double? percentage;
  const _PercentageCard({required this.percentage});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final hasData = percentage != null;
    final pct = percentage ?? 0.0;

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 20),
        child: Column(
          children: [
            Text(
              hasData ? '${pct.toStringAsFixed(1)}%' : '—',
              style: TextStyle(
                fontSize: 60,
                fontWeight: FontWeight.bold,
                color: hasData ? colors.primary : const Color(0xFF4B5563),
                height: 1.0,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'BUSINESS USE PERCENTAGE',
              style: TextStyle(
                color: Color(0xFF6B7280),
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.5,
              ),
            ),
            if (hasData) ...[
              const SizedBox(height: 12),
              Text(
                'Your vehicle currently qualifies for '
                '${pct.toStringAsFixed(1)}% business deductions',
                textAlign: TextAlign.center,
                style: const TextStyle(
                    color: Color(0xFF6B7280), fontSize: 13, height: 1.5),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final String label;
  final String value;
  final String unit;
  final IconData icon;
  final Color color;

  const _StatCard({
    required this.label,
    required this.value,
    required this.unit,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(height: 10),
            RichText(
              text: TextSpan(
                children: [
                  TextSpan(
                    text: value,
                    style: TextStyle(
                      color: color,
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  if (unit.isNotEmpty)
                    TextSpan(
                      text: ' $unit',
                      style: const TextStyle(
                          color: Color(0xFF9CA3AF), fontSize: 13),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            Text(label,
                style: const TextStyle(
                    color: Color(0xFF6B7280), fontSize: 12)),
          ],
        ),
      ),
    );
  }
}

class _ProgressCard extends StatelessWidget {
  final double percentage;
  const _ProgressCard({required this.percentage});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final progress = (percentage / 100).clamp(0.0, 1.0);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Business Use Progress',
                    style: TextStyle(
                        fontWeight: FontWeight.w600, fontSize: 14)),
                Text(
                  '${percentage.toStringAsFixed(1)}%',
                  style: TextStyle(
                      color: colors.primary,
                      fontWeight: FontWeight.bold,
                      fontSize: 14),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 10,
                backgroundColor: const Color(0xFF2D3252),
                valueColor:
                    AlwaysStoppedAnimation<Color>(colors.primary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  final String message;
  final IconData icon;
  const _Banner({required this.message, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Card(
      color: const Color(0xFF1E2A45),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: const Color(0xFF60A5FA), size: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(
                    color: Color(0xFF93C5FD), fontSize: 13, height: 1.5),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CraNote extends StatelessWidget {
  const _CraNote();

  @override
  Widget build(BuildContext context) {
    return const Card(
      child: Padding(
        padding: EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.shield_outlined, color: Color(0xFF6B7280), size: 18),
            SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'CRA Mileage Log',
                    style: TextStyle(
                        color: Color(0xFF9CA3AF),
                        fontSize: 12,
                        fontWeight: FontWeight.w600),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'This log supports your T2125 (business income) or employment expense claim. '
                    'Keep this data for 6 years as required by the CRA.',
                    style: TextStyle(
                        color: Color(0xFF6B7280), fontSize: 11, height: 1.5),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Shift card ────────────────────────────────────────────────────────────────

class _ShiftCard extends StatelessWidget {
  final ShiftEntry shift;
  const _ShiftCard({required this.shift});

  @override
  Widget build(BuildContext context) {
    final duration = _duration(shift.startTime, shift.endTime);

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _showDetail(context),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  _fmtDate(shift.date),
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: 15),
                ),
              ),
              Text(
                duration,
                style: const TextStyle(
                    color: Color(0xFF9CA3AF), fontSize: 13),
              ),
              const SizedBox(width: 12),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF0D2818),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${shift.distanceKms} km',
                  style: const TextStyle(
                      color: Color(0xFF22C55E),
                      fontWeight: FontWeight.bold,
                      fontSize: 13),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showDetail(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final duration = _duration(shift.startTime, shift.endTime);

    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(_fmtDate(shift.date)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _DetailRow(
              icon: Icons.schedule_rounded,
              label: 'Time',
              value: '${shift.startTime} – ${shift.endTime} ($duration)',
              color: colors.primary,
            ),
            const SizedBox(height: 12),
            _DetailRow(
              icon: Icons.straighten_rounded,
              label: 'Distance',
              value: '${shift.distanceKms} km',
              color: const Color(0xFF22C55E),
            ),
            const SizedBox(height: 12),
            _DetailRow(
              icon: Icons.speed_rounded,
              label: 'Odometer',
              value:
                  '${_fmtNum(shift.startOdometer)} → ${_fmtNum(shift.endOdometer)} km',
              color: const Color(0xFF9CA3AF),
            ),
            const SizedBox(height: 12),
            _DetailRow(
              icon: Icons.location_on_outlined,
              label: 'Area / Destination',
              value: shift.destinationDescription,
              color: const Color(0xFF9CA3AF),
            ),
            if (shift.purpose != 'Food Delivery Shift') ...[
              const SizedBox(height: 12),
              _DetailRow(
                icon: Icons.label_outline_rounded,
                label: 'Purpose',
                value: shift.purpose,
                color: const Color(0xFF9CA3AF),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  static String _fmtDate(String dateStr) {
    final d = DateTime.parse(dateStr);
    const m = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    return '${m[d.month - 1]} ${d.day}, ${d.year}';
  }

  static String _fmtNum(int n) => n.toString().replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (m) => '${m[1]},');

  static String _duration(String start, String end) {
    final s = _minsFromTime(start);
    final e = _minsFromTime(end);
    int diff = e - s;
    if (diff < 0) diff += 24 * 60; // overnight shift
    final h = diff ~/ 60;
    final m = diff % 60;
    if (h > 0 && m > 0) return '${h}h ${m}m';
    if (h > 0) return '${h}h';
    return '${m}m';
  }

  static int _minsFromTime(String t) {
    final parts = t.split(':');
    if (parts.length < 2) return 0;
    return (int.tryParse(parts[0]) ?? 0) * 60 + (int.tryParse(parts[1]) ?? 0);
  }
}

class _DetailRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;

  const _DetailRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                    color: Color(0xFF6B7280),
                    fontSize: 11,
                    fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: const TextStyle(
                    color: Color(0xFF9CA3AF), fontSize: 13, height: 1.4),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
