import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'presentation/providers/location_provider.dart';
import 'presentation/screens/history_screen.dart';
import 'services/background_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // Initialize date formatting
  await initializeDateFormatting('id_ID', null);

  // CRITICAL: Initialize Background Service BEFORE runApp
  debugPrint("MAIN: Initializing Background Service...");
  await BackgroundServiceInstance.initializeService();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => LocationProvider()),
      ],
      child: const MyApp(),
    ),
  );
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  @override
  void initState() {
    super.initState();
    // Request permissions on startup
    _requestPermissions();
  }

  Future<void> _requestPermissions() async {
    debugPrint("MAIN: Requesting permissions...");
    
    // Step 1: Request basic location & notification
    Map<Permission, PermissionStatus> statuses = await [
      Permission.location,
      Permission.notification,
    ].request();

    if (statuses[Permission.location]?.isGranted ?? false) {
      debugPrint("MAIN: Foreground location granted. Requesting Always...");
      
      // Step 2: Request Always (Required for background)
      await Permission.locationAlways.request();
      
      // Step 3: Start/Wake up service
      final service = FlutterBackgroundService();
      if (!(await service.isRunning())) {
        debugPrint("MAIN: Service not running, starting now...");
        await service.startService();
      } else {
        debugPrint("MAIN: Service already running.");
        // REMOVED service.invoke("recordNow") from here to prevent double recording on app startup
      }
    } else {
      debugPrint("MAIN: Basic location permission DENIED");
      _showPermissionDialog();
    }
  }

  void _showPermissionDialog() {
    if (mounted) {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => AlertDialog(
          title: const Text('Izin Lokasi Diperlukan'),
          content: const Text(
            'Aplikasi memerlukan izin "Izinkan Sepanjang Waktu" agar histori lokasi bisa dicatat otomatis di latar belakang.',
          ),
          actions: [
            TextButton(
              onPressed: () => openAppSettings(),
              child: const Text('Buka Pengaturan'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Tutup'),
            ),
          ],
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Daily Location History',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
        useMaterial3: true,
      ),
      home: const HistoryScreen(),
      debugShowCheckedModeBanner: false,
    );
  }
}
