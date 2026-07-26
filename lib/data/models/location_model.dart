class LocationModel {
  final int? id;
  final String date; // YYYY-MM-DD
  final double latitude;
  final double longitude;
  final String? address;

  LocationModel({
    this.id,
    required this.date,
    required this.latitude,
    required this.longitude,
    this.address,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'date': date,
      'latitude': latitude,
      'longitude': longitude,
      'address': address,
    };
  }

  factory LocationModel.fromMap(Map<String, dynamic> map) {
    return LocationModel(
      id: map['id'],
      date: map['date'],
      latitude: map['latitude'],
      longitude: map['longitude'],
      address: map['address'],
    );
  }
}
