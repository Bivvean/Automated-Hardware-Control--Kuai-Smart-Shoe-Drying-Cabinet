# Kuai_Dryvault 👟🚪 [Smart Drying Cabinet Controller]

**Kuai_Dryvault** adalah aplikasi pendamping untuk **Lemari Pengering Sepatu Otomatis**. Project ini menggabungkan kemudahan kontrol aplikasi mobile dengan sistem otomasi perangkat keras untuk memberikan perawatan sepatu yang maksimal dan higienis.

## 🌟 Fitur Utama Lemari Otomatis
- **Automated Drying Cycle:** Jalankan proses pengeringan lemari hanya dengan satu klik dari smartphone.
- **Custom Drying Modes:** Pilihan mode otomatis (misal: *Quick Dry*, *Regular*, atau *Suede Care*) yang mengatur durasi secara presisi.
- **Smart Scheduling:** Atur waktu kapan lemari harus mulai bekerja secara otomatis.
- **Health & Hygiene:** Mendukung aktivasi fitur tambahan seperti sinar UV (jika ada) untuk sterilisasi selama proses pengeringan.

## 🔧 Mekanisme Automasi
1. **User Command:** Pengguna memilih mode pengeringan di aplikasi Flutter.
2. **Signal Transmission:** Aplikasi mengirimkan perintah ke kontroler lemari (ESP32/Arduino).
3. **Hardware Execution:** Lemari secara otomatis mengaktifkan pemanas (heater) dan kipas (fan) sesuai durasi yang dipilih.
4. **Auto-Off:** Sistem akan mematikan seluruh komponen lemari setelah siklus selesai untuk keamanan dan hemat energi.

## 🛠️ Stack Teknologi
- **Mobile App:** Flutter (Dart)
- Used VSCode / Android Studio
- **Microcontroller:** ESP32
- **Hardware Components:** Relay Module, Heating Element, DC Fans.
- **Protocol:** HTTP
- **Database:** Firebase

---
*Efficient Drying, Better Shoe Care.*
