import 'package:flutter/material.dart';
import '../../data/models/location_model.dart';
import '../../data/repositories/location_repository.dart';

class LocationProvider with ChangeNotifier {
  final LocationRepository _repository = LocationRepository();
  List<LocationModel> _history = [];
  bool _isLoading = false;

  List<LocationModel> get history => _history;
  bool get isLoading => _isLoading;

  Future<void> fetchHistory() async {
    _isLoading = true;
    notifyListeners();

    try {
      _history = await _repository.getLocationHistory();
    } catch (e) {
      debugPrint("Error fetching history: $e");
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> clearHistory() async {
    await _repository.clearHistory();
    _history = [];
    notifyListeners();
  }

  Future<void> deleteItem(int? id) async {
    if (id == null) return;
    try {
      await _repository.deleteLocation(id);
      _history.removeWhere((item) => item.id == id);
      notifyListeners();
    } catch (e) {
      debugPrint("Error deleting item: $e");
    }
  }

  // Helper to group by date if needed, but for now we show all logs
  Map<String, List<LocationModel>> get groupedHistory {
    Map<String, List<LocationModel>> grouped = {};
    for (var loc in _history) {
      if (!grouped.containsKey(loc.date)) {
        grouped[loc.date] = [];
      }
      grouped[loc.date]!.add(loc);
    }
    return grouped;
  }
}
