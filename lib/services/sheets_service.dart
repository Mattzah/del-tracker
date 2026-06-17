import 'package:google_sign_in/google_sign_in.dart';
import 'package:extension_google_sign_in_as_googleapis_auth/extension_google_sign_in_as_googleapis_auth.dart';
import 'package:googleapis/sheets/v4.dart' as sheets;
import '../models/shift_entry.dart';

enum SheetsResult { success, notSignedIn, notFound, forbidden, error }

class SheetsService {
  static final SheetsService instance = SheetsService._();

  // ── iOS Setup ─────────────────────────────────────────────────────────────
  // Replace this with your iOS OAuth 2.0 Client ID from Google Cloud Console,
  // then uncomment the `clientId` line in the GoogleSignIn constructor below.
  // Android does NOT need this — it uses the SHA-1 fingerprint you registered.
  // static const _iosClientId = 'YOUR_IOS_CLIENT_ID.apps.googleusercontent.com';
  // ──────────────────────────────────────────────────────────────────────────

  late final GoogleSignIn _gsi;

  SheetsService._() {
    _gsi = GoogleSignIn(
      scopes: [sheets.SheetsApi.spreadsheetsScope],
      // clientId: _iosClientId, // ← uncomment for iOS builds
    );
  }

  GoogleSignInAccount? get currentUser => _gsi.currentUser;
  bool get isSignedIn => _gsi.currentUser != null;
  Stream<GoogleSignInAccount?> get onCurrentUserChanged =>
      _gsi.onCurrentUserChanged;

  Future<GoogleSignInAccount?> signIn() async {
    try {
      return await _gsi.signIn();
    } catch (_) {
      return null;
    }
  }

  Future<void> signOut() async => _gsi.signOut();

  Future<void> silentSignIn() async {
    try {
      await _gsi.signInSilently();
    } catch (_) {}
  }

  Future<SheetsResult> appendShift(
      ShiftEntry shift, String spreadsheetId) async {
    return _run((api) async {
      await api.spreadsheets.values.append(
        sheets.ValueRange(values: [shift.toSheetRow()]),
        spreadsheetId,
        'Sheet1!A:J',
        valueInputOption: 'USER_ENTERED',
        insertDataOption: 'INSERT_ROWS',
      );
    });
  }

  // Appends a partial row when a shift starts (end fields left blank).
  Future<SheetsResult> startShift({
    required String tripId,
    required String date,
    required String startTime,
    required int startOdometer,
    required String purpose,
    required String destination,
    required String createdAt,
    required String spreadsheetId,
  }) async {
    return _run((api) async {
      await api.spreadsheets.values.append(
        sheets.ValueRange(values: [
          [tripId, date, startTime, '', startOdometer, '', '', purpose, destination, createdAt]
        ]),
        spreadsheetId,
        'Sheet1!A:J',
        valueInputOption: 'USER_ENTERED',
        insertDataOption: 'INSERT_ROWS',
      );
    });
  }

  // Finds the row with the given tripId and fills in the end-of-shift columns.
  Future<SheetsResult> endShift({
    required String tripId,
    required String endTime,
    required int endOdometer,
    required int distanceKms,
    required String createdAt,
    required String spreadsheetId,
  }) async {
    try {
      final client = await _gsi.authenticatedClient();
      if (client == null) return SheetsResult.notSignedIn;
      final api = sheets.SheetsApi(client);

      // Locate the row by scanning column A for the trip_id.
      final colA = await api.spreadsheets.values.get(spreadsheetId, 'Sheet1!A2:A');
      final rows = colA.values ?? [];
      int? rowNum;
      for (int i = 0; i < rows.length; i++) {
        if (rows[i].isNotEmpty && rows[i][0]?.toString() == tripId) {
          rowNum = i + 2; // +1 for 1-based index, +1 for header row
          break;
        }
      }
      if (rowNum == null) return SheetsResult.notFound;

      // Update D (end time), F:G (end odo + distance), J (created_at).
      await api.spreadsheets.values.update(
        sheets.ValueRange(values: [[endTime]]),
        spreadsheetId, 'Sheet1!D$rowNum',
        valueInputOption: 'USER_ENTERED',
      );
      await api.spreadsheets.values.update(
        sheets.ValueRange(values: [[endOdometer, distanceKms]]),
        spreadsheetId, 'Sheet1!F$rowNum:G$rowNum',
        valueInputOption: 'USER_ENTERED',
      );
      await api.spreadsheets.values.update(
        sheets.ValueRange(values: [[createdAt]]),
        spreadsheetId, 'Sheet1!J$rowNum',
        valueInputOption: 'USER_ENTERED',
      );
      return SheetsResult.success;
    } on sheets.DetailedApiRequestError catch (e) {
      if (e.status == 404) return SheetsResult.notFound;
      if (e.status == 403) return SheetsResult.forbidden;
      return SheetsResult.error;
    } catch (_) {
      return SheetsResult.error;
    }
  }

  Future<SheetsResult> writeHeaders(String spreadsheetId,
      {String tzLabel = 'UTC'}) async {
    return _run((api) async {
      await api.spreadsheets.values.update(
        sheets.ValueRange(values: [ShiftEntry.sheetHeaders(tzLabel: tzLabel)]),
        spreadsheetId,
        'Sheet1!A1:J1',
        valueInputOption: 'USER_ENTERED',
      );
    });
  }

  // Returns all data rows from the sheet as ShiftEntry objects.
  // Returns null on auth failure or network error; returns [] if sheet is empty.
  Future<List<ShiftEntry>?> readAllShifts(String spreadsheetId) async {
    try {
      final client = await _gsi.authenticatedClient();
      if (client == null) return null;
      final api = sheets.SheetsApi(client);
      final response = await api.spreadsheets.values.get(
        spreadsheetId,
        'Sheet1!A2:J',
      );
      final rows = response.values ?? [];
      final parsed = rows.map(_rowToShift).whereType<ShiftEntry>().toList();
      return parsed;
    } catch (e) {
      return null;
    }
  }

  ShiftEntry? _rowToShift(List<Object?> row) {
    try {
      if (row.length < 7) return null;
      final tripId = row[0]?.toString() ?? '';
      if (tripId.isEmpty) return null;
      return ShiftEntry(
        tripId: tripId,
        date: row[1].toString(),
        startTime: row[2].toString(),
        endTime: row[3].toString(),
        startOdometer: _parseInt(row[4]),
        endOdometer: _parseInt(row[5]),
        distanceKms: _parseInt(row[6]),
        purpose: row.length > 7 ? row[7].toString() : '',
        destinationDescription: row.length > 8 ? row[8].toString() : '',
        createdAt: row.length > 9 ? row[9].toString() : '',
      );
    } catch (e) {
      return null;
    }
  }

  static int _parseInt(Object? v) {
    if (v == null) return 0;
    final s = v.toString().trim().replaceAll(',', '');
    return double.parse(s).round();
  }

  Future<SheetsResult> testConnection(String spreadsheetId) async {
    return _run((api) async {
      await api.spreadsheets.get(spreadsheetId);
    });
  }

  Future<SheetsResult> _run(
      Future<void> Function(sheets.SheetsApi api) fn) async {
    try {
      final client = await _gsi.authenticatedClient();
      if (client == null) return SheetsResult.notSignedIn;
      await fn(sheets.SheetsApi(client));
      return SheetsResult.success;
    } on sheets.DetailedApiRequestError catch (e) {
      if (e.status == 404) return SheetsResult.notFound;
      if (e.status == 403) return SheetsResult.forbidden;
      return SheetsResult.error;
    } catch (_) {
      return SheetsResult.error;
    }
  }
}
