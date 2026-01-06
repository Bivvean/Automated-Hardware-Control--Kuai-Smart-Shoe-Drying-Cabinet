import 'package:flutter/material.dart';
import 'dart:async';
import 'package:firebase_database/firebase_database.dart';
import 'layer_detail_screen.dart';
import 'package:firebase_core/firebase_core.dart';

// Definisi Warna Global
const Color primaryBlue = Color(0xFF0D47A1);
const Color accentGreen = Color(0xFF4CAF50);
const Color accentRed = Color(0xFFD32F2F);

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  // Inisialisasi Firebase Database
  final DatabaseReference _dbRef = FirebaseDatabase.instanceFor(
    app: Firebase.app(),
    databaseURL:
        'https://iot-esp32prokon-f6d17-default-rtdb.asia-southeast1.firebasedatabase.app/',
  ).ref();

  List<Map<String, dynamic>> layers = [
    {'name': 'Fan 1', 'time': 0, 'isOn': false, 'isRunning': false},
    {'name': 'Fan 2', 'time': 0, 'isOn': false, 'isRunning': false},
    {'name': 'Fan 3', 'time': 0, 'isOn': false, 'isRunning': false},
    {'name': 'Fan 4', 'time': 0, 'isOn': false, 'isRunning': false},
    {'name': 'Fan 5', 'time': 0, 'isOn': false, 'isRunning': false},
    {'name': 'Fan 6', 'time': 0, 'isOn': false, 'isRunning': false},
    {'name': 'Fan 7', 'time': 0, 'isOn': false, 'isRunning': false},
  ];

  final Map<int, Timer> _layerTimers = {};
  final Map<int, StreamSubscription> _fanListeners = {};

  @override
  void initState() {
    super.initState();
    _listenToAllFans();
  }

  // 🔥 LISTEN real-time dari Firebase (struktur ESP32)
  void _listenToAllFans() {
    print('🎧 Starting Firebase listeners for all fans...');

    for (int i = 0; i < 7; i++) {
      final fanRef = _dbRef.child('dryer/fan${i + 1}');
      print('   Listening to: dryer/fan${i + 1}');

      // Listen power status
      final powerListener = fanRef
          .child('power')
          .onValue
          .listen(
            (event) {
              if (mounted && event.snapshot.value != null) {
                final bool power = event.snapshot.value as bool;
                print('📥 Fan ${i + 1} power update: $power');

                setState(() {
                  layers[i]['isOn'] = power;
                  if (power) {
                    layers[i]['isRunning'] = true;
                    _startLayerUpdateTimer(i);
                  } else {
                    layers[i]['isRunning'] = false;
                    layers[i]['time'] = 0;
                    _stopLayerUpdateTimer(i);
                  }
                });
              }
            },
            onError: (error) {
              print('❌ Error listening to fan ${i + 1} power: $error');
            },
          );

      // Listen duration (dalam menit, konversi ke detik)
      final durationListener = fanRef
          .child('duration')
          .onValue
          .listen(
            (event) {
              if (mounted && event.snapshot.value != null) {
                final int durationMinutes = (event.snapshot.value as num)
                    .toInt();
                print(
                  '📥 Fan ${i + 1} duration update: $durationMinutes minutes',
                );

                setState(() {
                  layers[i]['time'] = durationMinutes * 60; // Konversi ke detik
                });
              }
            },
            onError: (error) {
              print('❌ Error listening to fan ${i + 1} duration: $error');
            },
          );

      _fanListeners[i] = powerListener;
      _fanListeners[i + 100] = durationListener; // Simpan dengan key berbeda
    }

    print('✅ All listeners initialized');
  }

  @override
  void dispose() {
    _layerTimers.forEach((key, timer) => timer.cancel());
    _fanListeners.forEach((key, subscription) => subscription.cancel());
    super.dispose();
  }

  String _formatTimeDisplay(int seconds) {
    Duration duration = Duration(seconds: seconds);
    String minutes = (duration.inMinutes % 60).toString().padLeft(2, '0');
    String remainingSeconds = (duration.inSeconds % 60).toString().padLeft(
      2,
      '0',
    );
    return '$minutes:$remainingSeconds';
  }

  // 🔥 SYNC ke Firebase (struktur ESP32)
  void _syncToFirebase(int index, bool isOn, int timeSeconds) async {
    final int durationMinutes = (timeSeconds / 60).ceil();
    final path = 'dryer/fan${index + 1}';

    print('🔥 Syncing to Firebase:');
    print('   Path: $path');
    print('   Power: $isOn');
    print('   Duration: $durationMinutes minutes');

    try {
      await _dbRef.child(path).update({
        'power': isOn,
        'duration': durationMinutes,
      });
      print('✅ Firebase update SUCCESS');
    } catch (e) {
      print('❌ Firebase update FAILED: $e');
    }
  }

  void _toggleLayerPower(int index, bool newValue) {
    print('🔄 Toggle Fan ${index + 1}: $newValue');

    setState(() {
      layers[index]['isOn'] = newValue;
      if (newValue) {
        // Default 5 menit jika belum ada waktu
        if (layers[index]['time'] == 0) {
          layers[index]['time'] = 30 * 60; // 5 menit dalam detik
        }
        layers[index]['isRunning'] = true;
        _startLayerUpdateTimer(index);
      } else {
        layers[index]['time'] = 0;
        layers[index]['isRunning'] = false;
        _stopLayerUpdateTimer(index);
      }
    });

    _syncToFirebase(index, newValue, layers[index]['time']);
  }

  void _navigateToDetail(int index) async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => LayerDetailScreen(
          layerIndex: index,
          layers: layers,
          initialTimeSeconds: layers[index]['time'] as int,
          initialPowerStatus: layers[index]['isOn'] as bool,
          initialRunningStatus: layers[index]['isRunning'] as bool,
          onLayerUpdate: _updateLayerState,
        ),
      ),
    );
    if (result == true) setState(() {});
  }

  void _updateLayerState(int index, Map<String, dynamic> updatedData) {
    setState(() {
      layers[index] = updatedData;
    });

    // Sync ke Firebase
    _syncToFirebase(index, updatedData['isOn'], updatedData['time']);

    if (layers[index]['isRunning'] == true) {
      _startLayerUpdateTimer(index);
    } else {
      _stopLayerUpdateTimer(index);
    }
  }

  void _stopLayerUpdateTimer(int index) {
    if (_layerTimers.containsKey(index)) {
      _layerTimers[index]?.cancel();
      _layerTimers.remove(index);
    }
  }

  void _startLayerUpdateTimer(int index) {
    if (_layerTimers.containsKey(index) && _layerTimers[index]!.isActive) {
      return;
    }
    _stopLayerUpdateTimer(index);

    final timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        _layerTimers.remove(index);
        return;
      }

      if (layers[index]['isRunning'] == true && layers[index]['time'] > 0) {
        setState(() {
          layers[index]['time'] = (layers[index]['time'] as int) - 1;
        });

        // Update waktu ke Firebase setiap 10 detik
        if (layers[index]['time'] % 10 == 0) {
          _syncToFirebase(index, layers[index]['isOn'], layers[index]['time']);
        }
      } else {
        timer.cancel();
        _layerTimers.remove(index);
        if (layers[index]['isRunning'] == true) {
          setState(() {
            layers[index]['isRunning'] = false;
            layers[index]['isOn'] = false;
          });
          _syncToFirebase(index, false, 0);
        }
      }
    });
    _layerTimers[index] = timer;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              height: MediaQuery.of(context).size.height * 0.4,
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  radius: 0.8,
                  center: Alignment.bottomCenter,
                  colors: [primaryBlue.withOpacity(0.15), Colors.white],
                ),
              ),
            ),
          ),
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.all(24.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Shoe Dryer IoT',
                        style: TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.bold,
                          color: primaryBlue,
                        ),
                      ),
                      Text(
                        'Kontrol Fan & Timer Management',
                        style: TextStyle(fontSize: 16, color: Colors.grey),
                      ),
                    ],
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 24.0),
                  child: Text(
                    'All Fans',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                  ),
                ),
                const SizedBox(height: 16),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16.0),
                    child: GridView.builder(
                      itemCount: layers.length,
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 2,
                            crossAxisSpacing: 10,
                            mainAxisSpacing: 10,
                            childAspectRatio: 1.4,
                          ),
                      itemBuilder: (context, index) {
                        return LayerCard(
                          layerData: layers[index],
                          onTap: () => _navigateToDetail(index),
                          onToggle: (newValue) =>
                              _toggleLayerPower(index, newValue),
                          formattedTime: _formatTimeDisplay(
                            layers[index]['time'] as int,
                          ),
                          isRunning: layers[index]['isRunning'] as bool,
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class LayerCard extends StatelessWidget {
  final Map<String, dynamic> layerData;
  final VoidCallback onTap;
  final ValueChanged<bool> onToggle;
  final String formattedTime;
  final bool isRunning;

  const LayerCard({
    super.key,
    required this.layerData,
    required this.onTap,
    required this.onToggle,
    required this.formattedTime,
    required this.isRunning,
  });

  @override
  Widget build(BuildContext context) {
    bool isOn = layerData['isOn'] as bool;
    return InkWell(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(15),
          boxShadow: [
            BoxShadow(
              color: Colors.grey.withOpacity(0.1),
              spreadRadius: 2,
              blurRadius: 5,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Icon(
                  Icons.air,
                  color: isOn ? accentGreen : primaryBlue,
                  size: 28,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    layerData['name'] as String,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: primaryBlue,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isOn ? 'Running' : 'Off',
                      style: TextStyle(
                        fontSize: 14,
                        color: isOn ? accentGreen : accentRed,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      formattedTime,
                      style: const TextStyle(fontSize: 14, color: Colors.grey),
                    ),
                  ],
                ),
                Switch(
                  value: isOn,
                  onChanged: onToggle,
                  activeThumbColor: accentGreen,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
