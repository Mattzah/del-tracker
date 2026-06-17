import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/settings_service.dart';
import '../services/sheets_service.dart';

class _TzOption {
  final String label;
  final String description;
  final int offsetMinutes;
  const _TzOption(this.label, this.description, this.offsetMinutes);
}

const _tzOptions = [
  _TzOption('NDT', 'Newfoundland Daylight (UTC−2:30)', -150),
  _TzOption('NST', 'Newfoundland Standard (UTC−3:30)', -210),
  _TzOption('ADT', 'Atlantic Daylight (UTC−3)', -180),
  _TzOption('AST', 'Atlantic Standard (UTC−4)', -240),
  _TzOption('EDT', 'Eastern Daylight (UTC−4)', -240),
  _TzOption('EST', 'Eastern Standard (UTC−5)', -300),
  _TzOption('CDT', 'Central Daylight (UTC−5)', -300),
  _TzOption('CST', 'Central Standard (UTC−6)', -360),
  _TzOption('MDT', 'Mountain Daylight (UTC−6)', -360),
  _TzOption('MST', 'Mountain Standard (UTC−7)', -420),
  _TzOption('PDT', 'Pacific Daylight (UTC−7)', -420),
  _TzOption('PST', 'Pacific Standard (UTC−8)', -480),
];

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _jan1Ctrl = TextEditingController();
  final _dec31Ctrl = TextEditingController();
  final _sheetIdCtrl = TextEditingController();
  final _purposeCtrl = TextEditingController();
  final _destCtrl = TextEditingController();
  final _odoFormKey = GlobalKey<FormState>();

  StreamSubscription<dynamic>? _authSub;
  int? _annualKms;
  String _tzLabel = 'PDT';
  bool _savingOdo = false;
  bool _savingSheet = false;
  bool _savingDefaults = false;
  bool _signedIn = false;
  String? _userEmail;

  @override
  void initState() {
    super.initState();
    _loadSettings();

    final current = SheetsService.instance.currentUser;
    _signedIn = current != null;
    _userEmail = current?.email;

    _authSub =
        SheetsService.instance.onCurrentUserChanged.listen((user) {
      if (mounted) {
        setState(() {
          _signedIn = user != null;
          _userEmail = user?.email;
        });
      }
    });

    SheetsService.instance.silentSignIn();
  }

  @override
  void dispose() {
    _authSub?.cancel();
    _jan1Ctrl.dispose();
    _dec31Ctrl.dispose();
    _sheetIdCtrl.dispose();
    _purposeCtrl.dispose();
    _destCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadSettings() async {
    final s = SettingsService.instance;
    final jan1 = await s.getOdometerJan1();
    final dec31 = await s.getOdometerDec31();
    final sheetId = await s.getSpreadsheetId();
    final annual = await s.getTotalAnnualKms();
    final tzLabel = await s.getTimezoneLabel();
    final purpose = await s.getPurpose();
    final dest = await s.getLastDestination();

    if (!mounted) return;
    setState(() {
      _jan1Ctrl.text = jan1?.toString() ?? '';
      _dec31Ctrl.text = dec31?.toString() ?? '';
      _sheetIdCtrl.text = sheetId ?? '';
      _annualKms = annual;
      _tzLabel = tzLabel;
      _purposeCtrl.text = purpose;
      _destCtrl.text = dest;
    });
  }

  void _updateAnnualPreview() {
    final jan1 = int.tryParse(_jan1Ctrl.text.trim());
    final dec31 = int.tryParse(_dec31Ctrl.text.trim());
    setState(() {
      _annualKms =
          (jan1 != null && dec31 != null && dec31 > jan1) ? dec31 - jan1 : null;
    });
  }

  Future<void> _saveOdometer() async {
    if (!_odoFormKey.currentState!.validate()) return;
    setState(() => _savingOdo = true);

    final jan1 = int.parse(_jan1Ctrl.text.trim());
    final dec31 = int.parse(_dec31Ctrl.text.trim());
    await SettingsService.instance.setOdometerJan1(jan1);
    await SettingsService.instance.setOdometerDec31(dec31);

    if (!mounted) return;
    setState(() {
      _savingOdo = false;
      _annualKms = dec31 - jan1;
    });
    _snack('Odometer settings saved.');
  }

  Future<void> _saveSheetId() async {
    final id = _sheetIdCtrl.text.trim();
    if (id.isEmpty) {
      _snack('Please enter a spreadsheet ID.');
      return;
    }
    setState(() => _savingSheet = true);
    await SettingsService.instance.setSpreadsheetId(id);
    if (!mounted) return;
    setState(() => _savingSheet = false);
    _snack('Spreadsheet ID saved.');
  }

  Future<void> _saveDefaults() async {
    setState(() => _savingDefaults = true);
    await SettingsService.instance.setPurpose(_purposeCtrl.text.trim());
    await SettingsService.instance.setLastDestination(_destCtrl.text.trim());
    if (!mounted) return;
    setState(() => _savingDefaults = false);
    _snack('Shift defaults saved.');
  }

  Future<void> _signIn() async {
    final account = await SheetsService.instance.signIn();
    if (mounted && account == null) _snack('Sign-in was cancelled or failed.');
  }

  Future<void> _signOut() async {
    await SheetsService.instance.signOut();
    if (mounted) _snack('Signed out of Google.');
  }

  Future<void> _writeHeaders() async {
    final id = _sheetIdCtrl.text.trim();
    if (id.isEmpty) return _snack('Save a spreadsheet ID first.');
    if (!_signedIn) return _snack('Sign in to Google first.');
    final result =
        await SheetsService.instance.writeHeaders(id, tzLabel: _tzLabel);
    if (!mounted) return;
    _snack(_sheetsMsg(result,
        success: 'Header row written to Sheet1, row 1.'));
  }

  Future<void> _testConnection() async {
    final id = _sheetIdCtrl.text.trim();
    if (id.isEmpty) return _snack('Enter a spreadsheet ID first.');
    if (!_signedIn) return _snack('Sign in to Google first.');
    final result = await SheetsService.instance.testConnection(id);
    if (!mounted) return;
    _snack(_sheetsMsg(result, success: 'Connection successful!'));
  }

  String _sheetsMsg(SheetsResult r, {required String success}) =>
      switch (r) {
        SheetsResult.success => success,
        SheetsResult.notSignedIn => 'Sign in to Google first.',
        SheetsResult.notFound =>
          'Spreadsheet not found — check the ID.',
        SheetsResult.forbidden =>
          'Access denied — make sure you have edit access.',
        SheetsResult.error =>
          'Failed. Check your internet connection and try again.',
      };

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildTimezoneSection(),
              const SizedBox(height: 28),
              _buildShiftDefaultsSection(),
              const SizedBox(height: 28),
              _buildOdometerSection(),
              const SizedBox(height: 28),
              _buildSheetsSection(),
              const SizedBox(height: 28),
              _buildSetupGuide(),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTimezoneSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('Timezone', Icons.access_time_rounded),
        const SizedBox(height: 6),
        const Text(
          'All shift timestamps use this timezone. Switch between PDT and PST when daylight saving time changes.',
          style: TextStyle(
              color: Color(0xFF6B7280), fontSize: 12, height: 1.5),
        ),
        const SizedBox(height: 16),
        DropdownButtonFormField<String>(
          value: _tzLabel,
          decoration: const InputDecoration(labelText: 'Timezone'),
          dropdownColor: const Color(0xFF1A1D2E),
          style: const TextStyle(color: Colors.white, fontSize: 14),
          items: _tzOptions
              .map((opt) => DropdownMenuItem(
                    value: opt.label,
                    child: Text(
                      '${opt.label}  —  ${opt.description}',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13),
                    ),
                  ))
              .toList(),
          onChanged: (val) async {
            if (val == null) return;
            final opt =
                _tzOptions.firstWhere((o) => o.label == val);
            await SettingsService.instance
                .setTimezone(opt.label, opt.offsetMinutes);
            if (mounted) setState(() => _tzLabel = opt.label);
          },
        ),
      ],
    );
  }

  Widget _buildShiftDefaultsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('Shift Defaults', Icons.tune_rounded),
        const SizedBox(height: 6),
        const Text(
          'Purpose and area used for every shift. Update here when your work area changes.',
          style: TextStyle(
              color: Color(0xFF6B7280), fontSize: 12, height: 1.5),
        ),
        const SizedBox(height: 16),
        TextFormField(
          controller: _purposeCtrl,
          decoration: const InputDecoration(labelText: 'Purpose'),
        ),
        const SizedBox(height: 10),
        TextFormField(
          controller: _destCtrl,
          decoration: const InputDecoration(
            labelText: 'Area / Destination',
            hintText: 'e.g. Victoria BC Downtown & Suburban Core',
          ),
        ),
        const SizedBox(height: 12),
        ElevatedButton(
          onPressed: _savingDefaults ? null : _saveDefaults,
          child: _savingDefaults
              ? const _Spinner()
              : const Text('Save Shift Defaults'),
        ),
      ],
    );
  }

  Widget _buildOdometerSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('Annual Odometer', Icons.speed_rounded),
        const SizedBox(height: 6),
        const Text(
          'Enter your vehicle\'s odometer reading at the start and end of the tax year.',
          style: TextStyle(
              color: Color(0xFF6B7280), fontSize: 12, height: 1.5),
        ),
        const SizedBox(height: 16),
        Form(
          key: _odoFormKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _jan1Ctrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly
                      ],
                      decoration: const InputDecoration(
                          labelText: 'Jan 1 (km)'),
                      onChanged: (_) => _updateAnnualPreview(),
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
                      controller: _dec31Ctrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly
                      ],
                      decoration: const InputDecoration(
                          labelText: 'Dec 31 (km)'),
                      onChanged: (_) => _updateAnnualPreview(),
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) {
                          return 'Required';
                        }
                        final n = int.tryParse(v.trim());
                        final jan1 =
                            int.tryParse(_jan1Ctrl.text.trim());
                        if (n != null && jan1 != null && n <= jan1) {
                          return 'Must exceed Jan 1';
                        }
                        return null;
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFF1A1D2E),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFF2D3252)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Total Annual KMs',
                        style: TextStyle(
                            color: Color(0xFF9CA3AF), fontSize: 14)),
                    Text(
                      _annualKms != null
                          ? '${_fmtNum(_annualKms!)} km'
                          : '—',
                      style: TextStyle(
                        color: _annualKms != null
                            ? const Color(0xFF22C55E)
                            : const Color(0xFF6B7280),
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: _savingOdo ? null : _saveOdometer,
                child: _savingOdo
                    ? const _Spinner()
                    : const Text('Save Odometer Settings'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSheetsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('Google Sheets', Icons.table_chart_rounded),
        const SizedBox(height: 6),
        const Text(
          'Connect to a Google Sheets spreadsheet to automatically sync every shift you log.',
          style: TextStyle(
              color: Color(0xFF6B7280), fontSize: 12, height: 1.5),
        ),
        const SizedBox(height: 16),
        // Sign-in card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(
                  _signedIn
                      ? Icons.check_circle_rounded
                      : Icons.account_circle_outlined,
                  color: _signedIn
                      ? const Color(0xFF22C55E)
                      : const Color(0xFF6B7280),
                  size: 38,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _signedIn ? 'Google Account' : 'Not signed in',
                        style: const TextStyle(
                            fontWeight: FontWeight.w600, fontSize: 14),
                      ),
                      if (_signedIn && _userEmail != null)
                        Text(_userEmail!,
                            style: const TextStyle(
                                color: Color(0xFF9CA3AF), fontSize: 12)),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: _signedIn ? _signOut : _signIn,
                  child: Text(_signedIn ? 'Sign Out' : 'Sign In'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        TextFormField(
          controller: _sheetIdCtrl,
          decoration: const InputDecoration(
            labelText: 'Spreadsheet ID',
            hintText: 'Paste from the spreadsheet URL',
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'The ID is the string between /d/ and /edit in the spreadsheet URL.',
          style: TextStyle(
              color: Color(0xFF4B5563), fontSize: 11, height: 1.5),
        ),
        const SizedBox(height: 12),
        ElevatedButton(
          onPressed: _savingSheet ? null : _saveSheetId,
          child: _savingSheet
              ? const _Spinner()
              : const Text('Save Spreadsheet ID'),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _writeHeaders,
                child: const Text('Write Headers'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton(
                onPressed: _testConnection,
                child: const Text('Test Connection'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSetupGuide() {
    return Card(
      color: const Color(0xFF1A1D2E),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Google Sheets Setup',
                style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                    color: Colors.white)),
            const SizedBox(height: 12),
            _step('1',
                'Create a Google Sheets spreadsheet named "Del Tracker Data".'),
            _step('2',
                'Copy the spreadsheet ID from its URL (between /d/ and /edit).'),
            _step('3',
                'Sign in above with the Google account that owns the spreadsheet.'),
            _step('4', 'Paste the spreadsheet ID and tap Save.'),
            _step('5',
                'Tap "Write Headers" to add column labels to row 1 of Sheet1.'),
            _step('6', 'From now on, every saved shift appends a row automatically.'),
          ],
        ),
      ),
    );
  }

  Widget _sectionTitle(String title, IconData icon) {
    return Row(
      children: [
        Icon(icon, size: 20, color: Theme.of(context).colorScheme.primary),
        const SizedBox(width: 8),
        Text(title,
            style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Colors.white)),
      ],
    );
  }

  Widget _step(String n, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 20,
            height: 20,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primary,
              borderRadius: BorderRadius.circular(10),
            ),
            alignment: Alignment.center,
            child: Text(n,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.bold)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text,
                style: const TextStyle(
                    color: Color(0xFF9CA3AF), fontSize: 12, height: 1.5)),
          ),
        ],
      ),
    );
  }

  static String _fmtNum(int n) => n
      .toString()
      .replaceAllMapped(
          RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (m) => '${m[1]},');
}

class _Spinner extends StatelessWidget {
  const _Spinner();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      height: 20,
      width: 20,
      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
    );
  }
}
