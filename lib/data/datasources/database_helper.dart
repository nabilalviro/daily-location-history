import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import '../models/location_model.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  static Database? _database;

  DatabaseHelper._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('location_history.db');
    return _database!;
  }

  Future<Database> _initDB(String filePath) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, filePath);

    return await openDatabase(
      path,
      version: 1,
      onCreate: _createDB,
    );
  }

  Future _createDB(Database db, int version) async {
    await db.execute('''
      CREATE TABLE location_history (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        date TEXT NOT NULL,
        latitude REAL NOT NULL,
        longitude REAL NOT NULL,
        address TEXT
      )
    ''');
  }

  Future<int> insertLocation(LocationModel location) async {
    final db = await instance.database;
    return await db.insert('location_history', location.toMap());
  }

  Future<List<LocationModel>> getAllLocations() async {
    final db = await instance.database;
    final result = await db.query('location_history', orderBy: 'date DESC');
    return result.map((json) => LocationModel.fromMap(json)).toList();
  }

  Future<int> deleteAllLocations() async {
    final db = await instance.database;
    return await db.delete('location_history');
  }

  Future<int> deleteLocation(int id) async {
    final db = await instance.database;
    return await db.delete(
      'location_history',
      where: 'id = ?',
      whereArgs: [id],
    );
  }
}
