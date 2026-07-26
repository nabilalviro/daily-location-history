import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';
import 'package:intl/intl.dart';
import '../data/models/location_model.dart';
import '../data/repositories/location_repository.dart';

@pragma('vm:entry-point')
class BackgroundServiceInstance {
  @pragma('vm:entry-point')
  static Future<void> initializeService() async {
    final service = FlutterBackgroundService();

    const AndroidNotificationChannel channel = AndroidNotificationChannel(
      'location_history_channel',
      'Location Tracking',
      description: 'Mencatat histori lokasi harian',
      importance: Importance.low,
    );

    final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
        FlutterLocalNotificationsPlugin();

    await flutterLocalNotificationsPlugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(channel);

    await service.configure(
      androidConfiguration: AndroidConfiguration(
        onStart: onStart,
        autoStart: true,
        isForegroundMode: true,
        notificationChannelId: 'location_history_channel',
        initialNotificationTitle: 'Daily Location Tracker',
        initialNotificationContent: 'Menyiapkan pencatatan lokasi...',
        foregroundServiceNotificationId: 888,
      ),
      iosConfiguration: IosConfiguration(
        autoStart: true,
        onForeground: onStart,
        onBackground: onIosBackground,
      ),
    );

    // Explicitly start for iOS if not auto-started
    service.startService();
  }

  @pragma('vm:entry-point')
  static Future<bool> onIosBackground(ServiceInstance service) async {
    WidgetsFlutterBinding.ensureInitialized();
    DartPluginRegistrant.ensureInitialized();
    return true;
  }

  @pragma('vm:entry-point')
  static void onStart(ServiceInstance service) async {
    DartPluginRegistrant.ensureInitialized();
    debugPrint("SERVICE: onStart initiated");

    final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
        FlutterLocalNotificationsPlugin();

    // Listeners for UI interaction
    service.on('stopService').listen((event) {
      service.stopSelf();
    });

    service.on('recordNow').listen((event) {
      debugPrint("SERVICE: recordNow event received");
      _recordLocation(service, flutterLocalNotificationsPlugin, isManual: true);
    });

    service.on('confirmSave').listen((event) {
      debugPrint("SERVICE: confirmSave event received");
      _saveLocationToDatabase(service, notificationsPlugin: flutterLocalNotificationsPlugin, data: event!);
    });

    // Setup Countdown Timer (Set to 24 hours for daily recording)
    const duration = Duration(hours: 24);
    DateTime nextRun = DateTime.now().add(duration);

    Timer.periodic(const Duration(seconds: 1), (timer) {
      final now = DateTime.now();
      final remaining = nextRun.difference(now);
      
      if (remaining.isNegative) {
        debugPrint("SERVICE: Timer triggered automatic recording");
        _recordLocation(service, flutterLocalNotificationsPlugin, isManual: false);
        nextRun = DateTime.now().add(duration);
      }
      
      service.invoke('timerUpdate', {
        "seconds": remaining.inSeconds % 60,
        "minutes": remaining.inMinutes % 60,
        "hours": remaining.inHours,
      });
    });
  }

  @pragma('vm:entry-point')
  static Future<void> _recordLocation(
      ServiceInstance service,
      FlutterLocalNotificationsPlugin notificationsPlugin,
      {required bool isManual}) async {
    debugPrint("--- RECORDING PROCESS START (Manual: $isManual) ---");
    
    try {
      // 1. GPS Status Check
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (isManual) service.invoke('recordError', {"message": "GPS HP Anda dalam keadaan MATI."});
        return;
      }

      // 2. Permission Check inside isolate
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
        if (isManual) service.invoke('recordError', {"message": "Izin lokasi dibatasi."});
        return;
      }

      if (isManual) service.invoke('recordStatus', {"message": "Mengambil koordinat GPS..."});

      // 3. Get Position
      Position? position;
      try {
        position = await Geolocator.getLastKnownPosition();
        position = await Geolocator.getCurrentPosition(
          locationSettings: AndroidSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: const Duration(seconds: 12),
            forceLocationManager: true,
          ),
        ).timeout(const Duration(seconds: 15), onTimeout: () => position!);
      } catch (e) {
        debugPrint("SERVICE: GPS Error: $e");
      }

      if (position == null) {
        if (isManual) service.invoke('recordError', {"message": "Gagal mendapatkan GPS."});
        return;
      }

      // 4. Geocoding
      String address = "Alamat tidak ditemukan";
      try {
        List<Placemark> placemarks = await placemarkFromCoordinates(
          position.latitude,
          position.longitude,
        );
        if (placemarks.isNotEmpty) {
          Placemark p = placemarks[0];
          address = "${p.street}, ${p.subLocality}, ${p.locality}";
        }
      } catch (e) {
        debugPrint("SERVICE: Geocoding Error: $e");
      }

      // Update UI Real-time
      service.invoke('locationPreview', {
        "lat": position.latitude.toStringAsFixed(6),
        "lng": position.longitude.toStringAsFixed(6),
        "address": address,
      });

      if (isManual) {
        // Tampilkan dialog konfirmasi jika pemicunya adalah tombol manual
        service.invoke('showConfirmDialog', {
          "lat": position.latitude,
          "lng": position.longitude,
          "address": address,
        });
        debugPrint("--- WAITING FOR USER CONFIRMATION ---");
      } else {
        // Langsung simpan ke database jika pemicunya adalah timer otomatis
        debugPrint("--- AUTOMATIC SAVE IN PROGRESS ---");
        await _saveLocationToDatabase(
          service, 
          notificationsPlugin: notificationsPlugin, 
          data: {
            "lat": position.latitude,
            "lng": position.longitude,
            "address": address,
          }
        );
      }

    } catch (e) {
      debugPrint("SERVICE: Global Error: $e");
    }
  }

  @pragma('vm:entry-point')
  static Future<void> _saveLocationToDatabase(
      ServiceInstance service, {
      required FlutterLocalNotificationsPlugin notificationsPlugin,
      required Map<String, dynamic> data}) async {
    try {
      final repo = LocationRepository();
      final now = DateTime.now();
      final dateStr = DateFormat('yyyy-MM-dd HH:mm:ss').format(now);

      await repo.saveLocation(LocationModel(
        date: dateStr,
        latitude: data['lat'],
        longitude: data['lng'],
        address: data['address'],
      ));

      service.invoke('locationSaved');
      service.invoke('recordStatus', {"message": "Histori berhasil disimpan!"});

      notificationsPlugin.show(
        888,
        'Daily Location Tracker',
        'Lokasi dicatat pada ${DateFormat('HH:mm').format(now)}',
        const NotificationDetails(
          android: AndroidNotificationDetails(
            'location_history_channel',
            'Location Tracking',
            icon: '@mipmap/ic_launcher',
            ongoing: true,
          ),
        ),
      );
      debugPrint("--- RECORDING PROCESS SUCCESS ---");
    } catch (e) {
      debugPrint("SERVICE: Error saving to DB: $e");
    }
  }
}
