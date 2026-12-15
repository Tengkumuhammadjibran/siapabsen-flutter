# SiapAbsen

Aplikasi mobile **Pengingat Jadwal Kuliah & Portal Absensi 1-Klik Terintegrasi** berbasis **Flutter** yang dikembangkan untuk proyek mata kuliah **Interaksi Manusia dan Komputer (IMK)** di Program Studi Informatika, Fakultas Teknik, Universitas Samudra.

## Fitur Utama

* **Smart Hero Card & Countdown Real-Time:** Menampilkan mata kuliah terdekat atau yang sedang berlangsung lengkap dengan hitung mundur waktu masuk per detik dan tombol akses cepat presensi.
* **Silent KRS Scraper & 1-Click Portal Absen:** Menarik jadwal KRS secara otomatis dari portal kampus dan mengisi kredensial login (`Auto-Fill`) pada WebView presensi.
* **Sinkronisasi Real-Time & Kontrol Peran (Cloud Firestore + RBAC):** Mendukung peran **Owner**, **Admin (Komting)**, dan **Anggota** untuk menyinkronkan jadwal sementara (*reschedule*), status libur minggu berjalan (reset otomatis setiap Senin), serta materi dan tugas kuliah.
* **Alarm Jadwal & Pengingat Tugas H-1:** Penjadwalan alarm notifikasi sebelum jam masuk kuliah dan H-1 tenggat tugas, lengkap dengan uji coba bunyi alarm mandiri.
* **Pemantau Kuota Kehadiran 75%:** Menghitung persentase hadir serta sisa jatah ketidakhadiran per mata kuliah dengan indikator status visual.
* **UI/UX & Animasi Teroptimasi:** Dibangun dengan Material 3, *Welcome Onboarding*, *Spotlight Coach Marks*, serta komponen animasi berbasis GPU (`RepaintBoundary` dan `TickerMode`).

## Arsitektur & Penyimpanan Data

* **UI & Animasi:** Flutter (Material 3) dengan komponen kustom (`AnimatedAmbientBackground`, `AnimatedGradientBox`, `SmoothTabSwitcher`, `SmoothBottomNav`).
* **Penyimpanan Lokal:** SQLite (`DbHelper`) untuk jadwal & rekap, serta `FlutterSecureStorage` untuk kredensial portal secara terenkripsi.
* **Sinkronisasi Cloud:** Firebase Cloud Firestore untuk status *reschedule*/libur mingguan, modul & tugas, serta manajemen peran kelas.

## Unduh & Instalasi (Android)

1. Buka menu **Releases** di repositori ini.
2. Unduh berkas `SiapAbsen`.
3. Instal di perangkat Android (aktifkan izin **Install unknown apps / Sumber tidak dikenal** jika diminta), lalu buka aplikasi **SiapAbsen**.

## Identitas Pengembang

* **Nama:** Tengku Muhammad Jibran
* **NIM:** 250504135
* **Program Studi:** Informatika — Universitas Samudra
