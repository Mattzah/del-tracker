import 'package:flutter/material.dart';
import '../app_state.dart';
import '../database/database_helper.dart';
import '../services/settings_service.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeData {
  final int businessKms;
  final int? annualKms;

  _HomeData(this.businessKms, this.annualKms);

  double? get percentage =>
      annualKms != null && annualKms! > 0
          ? (businessKms / annualKms!) * 100
          : null;
}

class _HomeScreenState extends State<HomeScreen> {
  late Future<_HomeData> _future;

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

  Future<_HomeData> _fetch() async {
    final businessKms = await DatabaseHelper.instance.getTotalBusinessKms();
    final annualKms = await SettingsService.instance.getTotalAnnualKms();
    return _HomeData(businessKms, annualKms);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Del Tracker'),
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
      body: FutureBuilder<_HomeData>(
        future: _future,
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          return _Body(data: snapshot.data!);
        },
      ),
    );
  }
}

class _Body extends StatelessWidget {
  final _HomeData data;
  const _Body({required this.data});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final pct = data.percentage;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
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
            const SizedBox(height: 16),
            if (data.annualKms == null)
              const _Banner(
                message:
                    'Set up your annual odometer readings in Settings to enable the tax dashboard.',
                icon: Icons.info_outline_rounded,
              ),
            if (data.businessKms == 0 && data.annualKms != null)
              const _Banner(
                message:
                    'No shifts logged yet. Tap "Log Shift" below to record your first drive.',
                icon: Icons.directions_car_outlined,
              ),
            const SizedBox(height: 16),
            const _CraNote(),
          ],
        ),
      ),
    );
  }

  static String _fmt(int n) => n
      .toString()
      .replaceAllMapped(RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
          (m) => '${m[1]},');
}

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
                    style:
                        TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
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
                valueColor: AlwaysStoppedAnimation<Color>(colors.primary),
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
            Icon(Icons.shield_outlined,
                color: Color(0xFF6B7280), size: 18),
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
