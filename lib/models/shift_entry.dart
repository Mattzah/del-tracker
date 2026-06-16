class ShiftEntry {
  final String tripId;
  final String date;
  final String startTime;
  final String endTime;
  final int startOdometer;
  final int endOdometer;
  final int distanceKms;
  final String purpose;
  final String destinationDescription;
  final String createdAt;

  const ShiftEntry({
    required this.tripId,
    required this.date,
    required this.startTime,
    required this.endTime,
    required this.startOdometer,
    required this.endOdometer,
    required this.distanceKms,
    required this.purpose,
    required this.destinationDescription,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() => {
        'trip_id': tripId,
        'date': date,
        'start_time': startTime,
        'end_time': endTime,
        'start_odometer': startOdometer,
        'end_odometer': endOdometer,
        'distance_kms': distanceKms,
        'purpose': purpose,
        'destination_description': destinationDescription,
        'created_at': createdAt,
      };

  factory ShiftEntry.fromMap(Map<String, dynamic> map) => ShiftEntry(
        tripId: map['trip_id'] as String,
        date: map['date'] as String,
        startTime: map['start_time'] as String,
        endTime: map['end_time'] as String,
        startOdometer: map['start_odometer'] as int,
        endOdometer: map['end_odometer'] as int,
        distanceKms: map['distance_kms'] as int,
        purpose: map['purpose'] as String,
        destinationDescription: map['destination_description'] as String,
        createdAt: map['created_at'] as String,
      );

  List<Object?> toSheetRow() => [
        tripId,
        date,
        startTime,
        endTime,
        startOdometer,
        endOdometer,
        distanceKms,
        purpose,
        destinationDescription,
        createdAt,
      ];

  static List<String> sheetHeaders({String tzLabel = 'UTC'}) => [
        'Trip ID',
        'Date',
        'Start Time',
        'End Time',
        'Start Odometer (km)',
        'End Odometer (km)',
        'Distance (km)',
        'Purpose',
        'Area / Destination',
        'Created At ($tzLabel)',
      ];
}
