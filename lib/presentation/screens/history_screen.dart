import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:permission_handler/permission_handler.dart';
import '../providers/location_provider.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  String _timeRemaining = "00:00:00";
  String _currentAddress = "Mencari lokasi...";
  String _currentCoords = "-";

  @override
  void initState() {
    super.initState();
    Future.microtask(
      () => context.read<LocationProvider>().fetchHistory(),
    );
    _setupTimerListener();
  }

  void _setupTimerListener() {
    final service = FlutterBackgroundService();

    service.on('timerUpdate').listen((event) {
      if (mounted) {
        setState(() {
          final h = event!['hours'].toString().padLeft(2, '0');
          final m = event['minutes'].toString().padLeft(2, '0');
          final s = event['seconds'].toString().padLeft(2, '0');
          _timeRemaining = "$h:$m:$s";
        });
      }
    });

    // Mendengarkan update lokasi terkini untuk ditampilkan di panel
    service.on('locationPreview').listen((event) {
      if (mounted) {
        setState(() {
          _currentAddress = event!['address'] ?? "Alamat tidak ditemukan";
          _currentCoords = "Lat: ${event['lat']}, Lng: ${event['lng']}";
        });
      }
    });

    // Pesan status proses (GPS, Geocoding)
    service.on('recordStatus').listen((event) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(event!['message']),
            duration: const Duration(seconds: 1),
          ),
        );
      }
    });

    // Error handling
    service.on('recordError').listen((event) {
      if (mounted) {
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Error Pencatatan'),
            content: Text(event!['message']),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Tutup'),
              ),
            ],
          ),
        );
      }
    });

    // Dialog Konfirmasi Simpan Lokasi
    service.on('showConfirmDialog').listen((event) {
      if (mounted) {
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (context) => AlertDialog(
            title: const Text('Simpan Lokasi?'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Apakah Anda ingin menyimpan lokasi ini ke histori?'),
                const SizedBox(height: 16),
                Text('Alamat: ${event!['address']}', style: const TextStyle(fontSize: 13)),
                const SizedBox(height: 8),
                Text('Lat: ${event['lat']}, Lng: ${event['lng']}', style: const TextStyle(fontSize: 11, color: Colors.grey)),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Pencatatan dibatalkan')),
                  );
                },
                child: const Text('Batal', style: TextStyle(color: Colors.grey)),
              ),
              ElevatedButton(
                onPressed: () {
                  service.invoke('confirmSave', event);
                  Navigator.pop(context);
                },
                child: const Text('Simpan Histori'),
              ),
            ],
          ),
        );
      }
    });

    // Mendengarkan event ketika data berhasil disimpan di background
    service.on('locationSaved').listen((event) {
      if (mounted) {
        context.read<LocationProvider>().fetchHistory();
      }
    });
  }

  void _showPermissionDialog() {
    // ...existing code
  }

  void _confirmClearHistory() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus Semua Riwayat?'),
        content: const Text('Tindakan ini akan menghapus seluruh data lokasi yang tersimpan secara permanen.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () {
              context.read<LocationProvider>().clearHistory();
              Navigator.pop(context);
            },
            child: const Text('Hapus Semua', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }

  Future<bool> _confirmDeleteSingle(int? id, String date) async {
    if (id == null) return false;
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus Item?'),
        content: Text('Hapus catatan lokasi pada ${_formatDate(date)}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Hapus', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  void _copyToClipboard(item) {
    final dateFormatted = _formatDate(item.date);
    final textToCopy = """
📅 Waktu: $dateFormatted
📍 Alamat: ${item.address ?? "Alamat tidak tersedia"}
🌐 Koordinat: ${item.latitude}, ${item.longitude}
""".trim();

    Clipboard.setData(ClipboardData(text: textToCopy)).then((_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Informasi lokasi disalin ke clipboard'),
            duration: Duration(seconds: 2),
          ),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Histori Lokasi Harian'),
        actions: [
          IconButton(
            icon: const Icon(Icons.delete_sweep, color: Colors.red),
            onPressed: () => _confirmClearHistory(),
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => context.read<LocationProvider>().fetchHistory(),
          ),
        ],
      ),
      body: Column(
        children: [
          _buildInfoPanel(),
          Expanded(
            child: Consumer<LocationProvider>(
              builder: (context, provider, child) {
                if (provider.isLoading) {
                  return const Center(child: CircularProgressIndicator());
                }

                if (provider.history.isEmpty) {
                  return const Center(
                    child: Text('Belum ada histori lokasi.'),
                  );
                }

                return ListView.builder(
                  itemCount: provider.history.length,
                  itemBuilder: (context, index) {
                    final item = provider.history[index];
                    return Dismissible(
                      key: Key(item.id.toString()),
                      direction: DismissDirection.endToStart,
                      confirmDismiss: (direction) => _confirmDeleteSingle(item.id, item.date),
                      background: Container(
                        margin: const EdgeInsets.symmetric(vertical: 8),
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.only(right: 32),
                        color: Colors.red,
                        child: const Icon(Icons.delete, color: Colors.white),
                      ),
                      onDismissed: (direction) {
                        context.read<LocationProvider>().deleteItem(item.id);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Item berhasil dihapus')),
                        );
                      },
                      child: Card(
                        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        child: ListTile(
                          onTap: () => _copyToClipboard(item),
                          leading: const CircleAvatar(
                            child: Icon(Icons.location_on),
                          ),
                          title: Text(
                            _formatDate(item.date),
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(item.address ?? "Alamat tidak tersedia"),
                              const SizedBox(height: 4),
                              Text(
                                "Lat: ${item.latitude}, Lng: ${item.longitude}",
                                style: const TextStyle(fontSize: 12, color: Colors.grey),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          debugPrint("UI: Triggering recordNow...");
          FlutterBackgroundService().invoke("recordNow");
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Memulai pencatatan lokasi...'),
              duration: Duration(seconds: 2),
            ),
          );
        },
        label: const Text('Catat Sekarang'),
        icon: const Icon(Icons.my_location),
      ),
    );
  }

  Widget _buildInfoPanel() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      margin: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.blue.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.blue.shade200),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Otomatis Berikutnya:',
                style: TextStyle(color: Colors.blueGrey, fontSize: 12),
              ),
              GestureDetector(
                onTap: () => _checkPermissionsManually(),
                child: const Text(
                  'Cek Izin ⚙️',
                  style: TextStyle(color: Colors.blue, fontSize: 12, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            _timeRemaining,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: Colors.blue,
              fontFamily: 'monospace',
            ),
          ),
          const Divider(height: 20),
          const Text(
            'Lokasi Terkini Anda:',
            style: TextStyle(color: Colors.blueGrey, fontSize: 12),
          ),
          const SizedBox(height: 4),
          Text(
            _currentAddress,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: Colors.black87,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            _currentCoords,
            style: TextStyle(
              fontSize: 10,
              color: Colors.grey.shade600,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _checkPermissionsManually() async {
    final status = await Permission.locationAlways.status;
    if (!status.isGranted) {
      if (mounted) {
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Status Izin Lokasi'),
            content: Text('Status: ${status.toString()}\n\nUntuk fitur background, izin harus "Allow all the time".'),
            actions: [
              TextButton(onPressed: () => openAppSettings(), child: const Text('Pengaturan')),
              TextButton(onPressed: () => Navigator.pop(context), child: const Text('Tutup')),
            ],
          ),
        );
      }
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Izin Lokasi OK (Always)')),
      );
    }
  }

  String _formatDate(String dateStr) {
    try {
      // Mencoba parsing format lengkap YYYY-MM-DD HH:mm:ss
      DateTime date;
      if (dateStr.length > 10) {
        date = DateFormat('yyyy-MM-dd HH:mm:ss').parse(dateStr);
      } else {
        date = DateTime.parse(dateStr);
      }
      return DateFormat('EEEE, d MMMM yyyy HH:mm', 'id_ID').format(date);
    } catch (e) {
      return dateStr;
    }
  }
}
