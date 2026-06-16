import 'package:flutter/material.dart';
import '../app_state.dart';
import '../database/database_helper.dart';
import '../models/shift_entry.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  late Future<List<ShiftEntry>> _future;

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
    final future = DatabaseHelper.instance.getAllShifts();
    setState(() { _future = future; });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Shift History')),
      body: FutureBuilder<List<ShiftEntry>>(
        future: _future,
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final shifts = snapshot.data!;
          if (shifts.isEmpty) {
            return const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.directions_car_outlined,
                      size: 64, color: Color(0xFF374151)),
                  SizedBox(height: 16),
                  Text('No shifts logged yet',
                      style:
                          TextStyle(color: Color(0xFF6B7280), fontSize: 16)),
                  SizedBox(height: 6),
                  Text('Tap "Log Shift" to add your first entry.',
                      style:
                          TextStyle(color: Color(0xFF4B5563), fontSize: 13)),
                ],
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: shifts.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, i) => _ShiftCard(shift: shifts[i]),
          );
        },
      ),
    );
  }

}

class _ShiftCard extends StatelessWidget {
  final ShiftEntry shift;
  const _ShiftCard({required this.shift});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  _fmtDate(shift.date),
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: 15),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 10, vertical: 4),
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
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(Icons.schedule_rounded,
                    size: 14, color: colors.primary),
                const SizedBox(width: 6),
                Text(
                  '${shift.startTime} – ${shift.endTime}',
                  style: const TextStyle(
                      color: Color(0xFF9CA3AF), fontSize: 13),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                const Icon(Icons.speed_rounded,
                    size: 14, color: Color(0xFF4B5563)),
                const SizedBox(width: 6),
                Text(
                  '${_fmtNum(shift.startOdometer)} → ${_fmtNum(shift.endOdometer)} km',
                  style: const TextStyle(
                      color: Color(0xFF6B7280), fontSize: 13),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.location_on_outlined,
                    size: 14, color: Color(0xFF4B5563)),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    shift.destinationDescription,
                    style: const TextStyle(
                        color: Color(0xFF9CA3AF), fontSize: 13),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            if (shift.purpose != 'Food Delivery Shift') ...[
              const SizedBox(height: 4),
              Text(
                shift.purpose,
                style: const TextStyle(
                    color: Color(0xFF6B7280), fontSize: 12),
              ),
            ],
          ],
        ),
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

  static String _fmtNum(int n) => n
      .toString()
      .replaceAllMapped(
          RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (m) => '${m[1]},');
}
