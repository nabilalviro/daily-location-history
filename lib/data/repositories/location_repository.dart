import '../datasources/database_helper.dart';
import '../models/location_model.dart';

class LocationRepository {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  Future<void> saveLocation(LocationModel location) async {
    await _dbHelper.insertLocation(location);
  }

  Future<List<LocationModel>> getLocationHistory() async {
    return await _dbHelper.getAllLocations();
  }

  Future<void> clearHistory() async {
    await _dbHelper.deleteAllLocations();
  }

  Future<void> deleteLocation(int id) async {
    await _dbHelper.deleteLocation(id);
  }
}
