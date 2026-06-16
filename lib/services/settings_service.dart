import 'package:shared_preferences/shared_preferences.dart';

class SettingsService {
  static final SettingsService instance = SettingsService._();
  SettingsService._();

  Future<SharedPreferences> get _p => SharedPreferences.getInstance();

  Future<int?> getOdometerJan1() async =>
      (await _p).getInt('odo_jan1');
  Future<void> setOdometerJan1(int v) async =>
      (await _p).setInt('odo_jan1', v);

  Future<int?> getOdometerDec31() async =>
      (await _p).getInt('odo_dec31');
  Future<void> setOdometerDec31(int v) async =>
      (await _p).setInt('odo_dec31', v);

  Future<String?> getSpreadsheetId() async =>
      (await _p).getString('sheet_id');
  Future<void> setSpreadsheetId(String v) async =>
      (await _p).setString('sheet_id', v);

  Future<int?> getTotalAnnualKms() async {
    final jan1 = await getOdometerJan1();
    final dec31 = await getOdometerDec31();
    if (jan1 != null && dec31 != null && dec31 > jan1) return dec31 - jan1;
    return null;
  }

  // Timezone — stored as label (e.g. "PDT") and offset in minutes (e.g. -420)
  Future<String> getTimezoneLabel() async =>
      (await _p).getString('tz_label') ?? 'PDT';
  Future<int> getTimezoneOffsetMinutes() async =>
      (await _p).getInt('tz_offset') ?? -420;
  Future<void> setTimezone(String label, int offsetMinutes) async {
    final p = await _p;
    await p.setString('tz_label', label);
    await p.setInt('tz_offset', offsetMinutes);
  }

  // Last-used destination — pre-populates the form field
  Future<String> getLastDestination() async =>
      (await _p).getString('last_dest') ??
      'Victoria BC Downtown & Suburban Core';
  Future<void> setLastDestination(String v) async =>
      (await _p).setString('last_dest', v);
}
