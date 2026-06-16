import 'package:flutter/foundation.dart';

// Incremented whenever shift data is added or deleted.
// HomeScreen and HistoryScreen listen to this to refresh their data.
final dataRefreshNotifier = ValueNotifier<int>(0);
