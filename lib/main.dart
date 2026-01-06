import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart'; // Tambahkan ini
import 'home_screen.dart';
import 'firebase_options.dart';

// Definisi Warna Global
const Color primaryBlue = Color(0xFF0D47A1); // Biru Tua
const Color accentGreen = Color(0xFF4CAF50); // Hijau untuk status 'On'

void main() async {
  // BARIS 1: Wajib bangunkan Flutter dulu
  WidgetsFlutterBinding.ensureInitialized();

  try {
    // BARIS 2: Baru hubungkan ke Firebase
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
      debugPrint("✅ Firebase Berhasil Konek!");
    }
  } catch (e) {
    debugPrint("⚠️ Catatan: Firebase sudah aktif.");
  }

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Layer Management App',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: primaryBlue,
          primary: primaryBlue,
          surface: Colors.white,
        ),
        scaffoldBackgroundColor: Colors.white,
        useMaterial3: true,
      ),
      home: const HomeScreen(),
    );
  }
}
