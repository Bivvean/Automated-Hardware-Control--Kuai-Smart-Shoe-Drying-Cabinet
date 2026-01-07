import 'package:flutter/material.dart';
import 'dart:async';
import 'package:firebase_database/firebase_database.dart';
import 'package:firebase_core/firebase_core.dart';

const Color primaryBlue = Color(0xFF0D47A1);
const Color accentRed = Color(0xFFD32F2F);
const Color accentGreen = Color(0xFF4CAF50);

class LayerDetailScreen extends StatefulWidget {
  final int layerIndex;
  final List<Map<String, dynamic>> layers;
  final int initialTimeSeconds;
  final bool initialPowerStatus;
  final bool initialRunningStatus;
  final Function(int index, Map<String, dynamic> updatedData) onLayerUpdate;

  const LayerDetailScreen({
    super.key,
    required this.layerIndex,
    required this.layers,
    required this.initialTimeSeconds,
    required this.initialPowerStatus,
    required this.initialRunningStatus,
    required this.onLayerUpdate,
  });

  @override
  State<LayerDetailScreen> createState() => _LayerDetailScreenState();
}

class _LayerDetailScreenState extends State<LayerDetailScreen> {
  final DatabaseReference _dbRef = FirebaseDatabase.instanceFor(
    app: Firebase.app(),
    databaseURL:
        'https://iot-esp32prokon-f6d17-default-rtdb.asia-southeast1.firebasedatabase.app',
  ).ref();

  late int _currentLayerIndex;
  late bool _isPoweredOn;
  late bool _isRunning;
  late int _remainingSeconds;

  Timer? _timer;
  int _selectedHours = 0;
  int _selectedMinutes = 30;
  int _selectedSeconds = 0;

  StreamSubscription? _powerListener;
  StreamSubscription? _durationListener;
  bool _isUpdatingFromLocal = false;

  @override
  void initState() {
    super.initState();
    _currentLayerIndex = widget.layerIndex;
    _isPoweredOn = widget.initialPowerStatus;
    _remainingSeconds = widget.initialTimeSeconds;
    _isRunning = widget.initialRunningStatus;

    if (_isRunning && _remainingSeconds > 0) {
      _startTimerLogic(isInitialization: true);
    }
    _listenToFirebase();
  }

  // --- FIREBASE LOGIC ---
  void _listenToFirebase() {
    _powerListener?.cancel();
    _durationListener?.cancel();
    final fanPath = 'dryer/fan${_currentLayerIndex + 1}';

    _powerListener = _dbRef.child('$fanPath/power').onValue.listen((event) {
      if (!mounted || _isUpdatingFromLocal) return;
      if (event.snapshot.value != null) {
        final bool power = event.snapshot.value as bool;
        if (power != _isPoweredOn) {
          setState(() {
            _isPoweredOn = power;
            if (!power) _stopTimerLocally();
          });
        }
      }
    });

    _durationListener = _dbRef.child('$fanPath/duration').onValue.listen((
      event,
    ) {
      if (!mounted || _isUpdatingFromLocal || _isRunning) return;
      if (event.snapshot.value != null) {
        final int durationMinutes = event.snapshot.value as int;
        setState(() => _remainingSeconds = durationMinutes * 60);
      }
    });
  }

  Future<void> _syncToFirebase() async {
    _isUpdatingFromLocal = true;
    try {
      final int durationMinutes = (_remainingSeconds / 60).ceil();
      await _dbRef.child('dryer/fan${_currentLayerIndex + 1}').update({
        'power': _isPoweredOn,
        'duration': durationMinutes,
      });
    } finally {
      Future.delayed(
        const Duration(milliseconds: 600),
        () => _isUpdatingFromLocal = false,
      );
    }
  }

  // --- TIMER LOGIC (OVERWRITE MODE) ---
  void _startTimerLogic({bool isInitialization = false}) {
    _timer?.cancel();

    if (!isInitialization) {
      // MENGUBAH LOGIKA DISINI: Overwrite sisa waktu, bukan menambah
      int newSetTime =
          (_selectedHours * 3600) + (_selectedMinutes * 60) + _selectedSeconds;

      setState(() {
        if (newSetTime > 0) {
          _remainingSeconds =
              newSetTime; // Sisa waktu lama dibuang, ganti yang baru
        }
        _isRunning = true;
        _isPoweredOn = true;
      });
      _syncToFirebase();
    }

    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      setState(() {
        if (_remainingSeconds > 1) {
          _remainingSeconds--;
          if (_remainingSeconds % 30 == 0) _syncToFirebase();
        } else {
          _remainingSeconds = 0;
          _isPoweredOn = false;
          _stopTimerLocally();
          _syncToFirebase();
        }
      });
    });
  }

  void _stopTimerLocally() {
    _timer?.cancel();
    _isRunning = false;
  }

  void _saveToParent() {
    widget.onLayerUpdate(_currentLayerIndex, {
      'name': widget.layers[_currentLayerIndex]['name'],
      'time': _remainingSeconds,
      'isOn': _isPoweredOn,
      'isRunning': _isRunning,
    });
  }

  // --- UI BUILD ---
  @override
  Widget build(BuildContext context) {
    return WillPopScope(
      onWillPop: () async {
        _saveToParent();
        await _syncToFirebase();
        return true;
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.layers[_currentLayerIndex]['name']),
          centerTitle: true,
          backgroundColor: primaryBlue,
          foregroundColor: Colors.white,
        ),
        body: SingleChildScrollView(
          child: Column(
            children: [
              const SizedBox(height: 30),
              _buildStatusIndicator(),
              const SizedBox(height: 20),
              const Text(
                'Sisa Waktu',
                style: TextStyle(fontSize: 16, color: Colors.grey),
              ),
              _buildTimeDisplay(),
              const SizedBox(height: 40),
              const Text(
                'Set Waktu Baru',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              _buildTimePicker(),
              const SizedBox(height: 20),
              _buildQuickButtons(),
              const SizedBox(height: 40),
              _buildControlRow(),
              const SizedBox(height: 50),
              _buildPowerButton(),
              const SizedBox(height: 30),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatusIndicator() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: _isPoweredOn
            ? accentGreen.withOpacity(0.1)
            : Colors.grey.withOpacity(0.1),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        _isPoweredOn ? '● RUNNING' : '● OFF',
        style: TextStyle(
          color: _isPoweredOn ? accentGreen : Colors.grey,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _buildTimeDisplay() {
    final d = Duration(seconds: _remainingSeconds);
    String twoDigits(int n) => n.toString().padLeft(2, "0");
    return Text(
      "${twoDigits(d.inHours)}:${twoDigits(d.inMinutes.remainder(60))}:${twoDigits(d.inSeconds.remainder(60))}",
      style: const TextStyle(
        fontSize: 54,
        fontWeight: FontWeight.bold,
        color: primaryBlue,
      ),
    );
  }

  Widget _buildTimePicker() {
    return SizedBox(
      height: 120,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _roller(
            23,
            _selectedHours,
            (v) => setState(() => _selectedHours = v),
            'Jam',
          ),
          const Text(":", style: TextStyle(fontSize: 30)),
          _roller(
            59,
            _selectedMinutes,
            (v) => setState(() => _selectedMinutes = v),
            'Menit',
          ),
          const Text(":", style: TextStyle(fontSize: 30)),
          _roller(
            59,
            _selectedSeconds,
            (v) => setState(() => _selectedSeconds = v),
            'Detik',
          ),
        ],
      ),
    );
  }

  Widget _roller(int max, int current, Function(int) onChg, String lbl) {
    return Column(
      children: [
        SizedBox(
          width: 70,
          height: 90,
          child: ListWheelScrollView.useDelegate(
            itemExtent: 40,
            physics: const FixedExtentScrollPhysics(),
            onSelectedItemChanged: onChg,
            childDelegate: ListWheelChildBuilderDelegate(
              childCount: max + 1,
              builder: (context, i) => Center(
                child: Text(
                  i.toString().padLeft(2, '0'),
                  style: TextStyle(
                    fontSize: i == current ? 26 : 18,
                    fontWeight: i == current
                        ? FontWeight.bold
                        : FontWeight.normal,
                  ),
                ),
              ),
            ),
          ),
        ),
        Text(lbl, style: const TextStyle(fontSize: 12, color: Colors.grey)),
      ],
    );
  }

 Widget _buildQuickButtons() {
  return Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [5, 10, 15, 30]
        .map(
          (m) => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: ActionChip(
              backgroundColor: primaryBlue.withOpacity(0.1),
              label: Text('${m}m', style: const TextStyle(color: primaryBlue)),
              onPressed: () {
                setState(() {
                  // 1. Update nilai di pemilih waktu (UI)
                  _selectedHours = 0;
                  _selectedMinutes = m;
                  _selectedSeconds = 0;
                  
                  // 2. Langsung jalankan logika timer dengan durasi baru
                  _startTimerLogic(); 
                });
                
                // Memberikan feedback suara/getar ringan (opsional)
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Fan ${_currentLayerIndex + 1} diset ke $m menit'),
                    duration: const Duration(seconds: 1),
                  ),
                );
              },
            ),
          ),
        )
        .toList(),
  );
}

  Widget _buildControlRow() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _circleBtn(
          Icons.stop,
          'Stop',
          () {
            _stopTimerLocally();
            setState(() {
              _remainingSeconds = 0;
              _isPoweredOn = false;
            });
            _syncToFirebase();
          },
          _isRunning,
          accentRed,
        ),
        const SizedBox(width: 60),
        _circleBtn(
          Icons.play_arrow,
          'Set Waktu',
          () => _startTimerLogic(),
          _isPoweredOn,
          accentGreen,
        ),
      ],
    );
  }

  Widget _circleBtn(
    IconData icon,
    String lbl,
    VoidCallback act,
    bool ok,
    Color cls,
  ) {
    return Column(
      children: [
        GestureDetector(
          onTap: ok ? act : null,
          child: Container(
            width: 65,
            height: 65,
            decoration: BoxDecoration(
              color: ok ? cls : Colors.grey[300],
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: Colors.white, size: 35),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          lbl,
          style: TextStyle(
            color: ok ? Colors.black : Colors.grey,
            fontSize: 12,
          ),
        ),
      ],
    );
  }

  Widget _buildPowerButton() {
    return Column(
      children: [
        InkWell(
          onTap: () {
            setState(() {
              _isPoweredOn = !_isPoweredOn;
              if (_isPoweredOn) {
                if (_remainingSeconds <= 0) _remainingSeconds = 1800;
                _startTimerLogic(isInitialization: true);
              } else {
                _stopTimerLocally();
                _remainingSeconds = 0;
              }
            });
            _syncToFirebase();
          },
          child: Container(
            width: 110,
            height: 110,
            decoration: BoxDecoration(
              color: _isPoweredOn ? accentRed : primaryBlue,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: (_isPoweredOn ? accentRed : primaryBlue).withOpacity(
                    0.3,
                  ),
                  blurRadius: 15,
                  spreadRadius: 5,
                ),
              ],
            ),
            child: const Icon(
              Icons.power_settings_new,
              color: Colors.white,
              size: 55,
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          _isPoweredOn ? 'Power ON' : 'Power OFF',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ],
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    _powerListener?.cancel();
    _durationListener?.cancel();
    super.dispose();
  }
}
