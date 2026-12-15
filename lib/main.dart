import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'models/jadwal.dart';
import 'services/db_helper.dart';
import 'services/alarm_service.dart';
import 'services/auth_session.dart';
import 'services/cloud_jadwal_service.dart';
import 'services/silent_jadwal_scraper.dart';
import 'services/tugas_service.dart';
import 'screens/form_jadwal_screen.dart';
import 'screens/webview_absen_screen.dart';
import 'screens/import_jadwal_screen.dart';
import 'screens/onboarding_overlay.dart';
import 'screens/login_screen.dart';
import 'screens/modul_screen.dart';
import 'widgets/app_animations.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  await AlarmService.instance.init();
  final sudahLogin = await AuthSession.isLoggedIn();
  runApp(AbsenAntiTelatApp(sudahLogin: sudahLogin));
}

class AbsenAntiTelatApp extends StatelessWidget {
  final bool sudahLogin;
  const AbsenAntiTelatApp({super.key, required this.sudahLogin});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SiapAbsen - Pengingat Kuliah',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        pageTransitionsTheme: const PageTransitionsTheme(
          builders: {
            TargetPlatform.android: SmoothPageTransitionsBuilder(),
            TargetPlatform.iOS: SmoothPageTransitionsBuilder(),
          },
        ),
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF1E3A8A),
          primary: const Color(0xFF1E3A8A),
          secondary: const Color(0xFFF59E0B),
        ),
        scaffoldBackgroundColor: const Color(0xFFF4F6FB),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF172554),
          foregroundColor: Colors.white,
          elevation: 0,
          centerTitle: false,
        ),
        navigationBarTheme: NavigationBarThemeData(
          backgroundColor: Colors.white,
          elevation: 8,
          shadowColor: Colors.black26,
          indicatorColor: const Color(0xFF1E3A8A).withValues(alpha: 0.12),
          labelTextStyle: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: Color(0xFF1E3A8A),
              );
            }
            return const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: Color(0xFF64748B),
            );
          }),
        ),
      ),
      home: sudahLogin ? const MainNavigationScreen() : const LoginScreen(),
    );
  }
}

class MainNavigationScreen extends StatefulWidget {
  const MainNavigationScreen({super.key});

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen> {
  int _selectedIndex = 0;
  List<Jadwal> _semuaJadwal = [];
  List<CloudJadwal> _cloudOverrides = [];
  bool _loading = true;
  String _filterHari = 'Semua';

  UserProfile? _currentUser;
  StreamSubscription<List<CloudJadwal>>? _jadwalSub;
  StreamSubscription<String>? _roleSub;
  StreamSubscription<List<TugasKuliah>>? _tugasSub;

  SilentScrapeSession? _silentSession;
  bool _sedangTarikOtomatis = false;

  final GlobalKey _keyHeroCard = GlobalKey();
  final GlobalKey _keyTesAlarm = GlobalKey();
  final GlobalKey _keyFabTambah = GlobalKey();
  final GlobalKey _keyBottomNav = GlobalKey();
  OverlayEntry? _coachOverlay;
  bool _sudahCekTutorial = false;
  Timer? _countdownTimer;

  bool get _isOwner => _currentUser?.isOwner ?? false;
  bool get _isAdmin => _currentUser?.isAdmin ?? false;

  final List<String> _opsiHari = [
    'Semua',
    'Senin',
    'Selasa',
    'Rabu',
    'Kamis',
    'Jumat',
    'Sabtu',
  ];

  @override
  void initState() {
    super.initState();
    _inisialisasiSesiDanCloud();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _selectedIndex == 0) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _silentSession?.cancel();
    _roleSub?.cancel();
    _jadwalSub?.cancel();
    _tugasSub?.cancel();
    _countdownTimer?.cancel();
    _coachOverlay?.remove();
    super.dispose();
  }

  Future<void> _inisialisasiSesiDanCloud() async {
    final user = await AuthSession.getUser();
    if (!mounted) return;

    if (user == null) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const LoginScreen()),
      );
      return;
    }

    setState(() => _currentUser = user);

    _roleSub?.cancel();
    _roleSub = AuthSession.streamRoleSaya(user.kodeKelas, user.nim).listen(
      (roleBaru) {
        if (!mounted || _currentUser == null) return;
        if (_currentUser!.role != roleBaru) {
          setState(() {
            _currentUser = UserProfile(
              nim: _currentUser!.nim,
              nama: _currentUser!.nama,
              email: _currentUser!.email,
              kodeKelas: _currentUser!.kodeKelas,
              role: roleBaru,
            );
          });
        }
      },
    );

    final lokalAwal = await DbHelper.instance.getAllJadwal();
    if (mounted) {
      setState(() {
        _semuaJadwal = lokalAwal;
        _loading = false;
      });
    }

    _jadwalSub?.cancel();
    _jadwalSub = CloudJadwalService.streamJadwalKelas(user).listen(
      (cloudList) {
        _cloudOverrides = cloudList;
        _gabungkanLokalDenganCloud();
        _cekDanKirimNotifJadwal(cloudList);
      },
      onError: (_) {},
    );

    _tugasSub?.cancel();
    _tugasSub = TugasService.streamTugasKelas(user.kodeKelas).listen(
      (tugasList) => _sinkronkanAlarmDanNotifTugas(tugasList),
      onError: (_) {},
    );

    if (lokalAwal.isEmpty) {
      _jalankanTarikJadwalOtomatis(tampilkanNotifGagal: false);
    } else {
      _cekTutorialPertamaKali();
    }
  }

  Future<void> _jalankanTarikJadwalOtomatis({
    bool tampilkanNotifGagal = true,
  }) async {
    if (_sedangTarikOtomatis) return;
    setState(() => _sedangTarikOtomatis = true);

    _silentSession?.cancel();
    _silentSession = await SilentJadwalScraper.mulaiTarikOtomatis(
      onSelesai: (jumlahBaru) async {
        if (!mounted) return;
        setState(() {
          _sedangTarikOtomatis = false;
          _silentSession = null;
        });
        await _gabungkanLokalDenganCloud();
        _cekTutorialPertamaKali();

        if (mounted && jumlahBaru > 0) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Berhasil menarik $jumlahBaru mata kuliah KRS dari SIMKULIAH!',
              ),
              backgroundColor: Colors.green.shade700,
            ),
          );
        }
      },
      onGagal: (pesan) {
        if (!mounted) return;
        setState(() {
          _sedangTarikOtomatis = false;
          _silentSession = null;
        });
        _cekTutorialPertamaKali();
        if (tampilkanNotifGagal) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(pesan),
              backgroundColor: Colors.orange.shade800,
            ),
          );
        }
      },
    );
  }

  Future<void> _gabungkanLokalDenganCloud() async {
    final lokalList = await DbHelper.instance.getAllJadwal();
    final gabungan =
        CloudJadwalService.gabungkanDenganLokal(_cloudOverrides, lokalList);

    for (final j in gabungan) {
      if (j.id != null && (j.isRescheduled || j.liburMingguIni)) {
        await AlarmService.instance.batalkanAlarm(j.id!);
        await AlarmService.instance.jadwalkanAlarmMatkul(
          j,
          lewatiHariIni: j.liburMingguIni,
        );
      }
    }

    if (!mounted) return;
    setState(() {
      _semuaJadwal = gabungan;
      _loading = false;
    });
  }

  Future<Set<String>> _getEventTerkirim() async {
    final raw = await DbHelper.instance.secureStorage
        .read(key: 'sa_notified_events_v1');
    if (raw == null || raw.isEmpty) return <String>{};
    try {
      return (jsonDecode(raw) as List<dynamic>)
          .map((e) => e.toString())
          .toSet();
    } catch (_) {
      return <String>{};
    }
  }

  Future<void> _simpanEventTerkirim(Set<String> events) async {
    final list = events.toList();
    final ringkas = list.length > 100 ? list.sublist(list.length - 100) : list;
    await DbHelper.instance.secureStorage.write(
      key: 'sa_notified_events_v1',
      value: jsonEncode(ringkas),
    );
  }

  Future<void> _cekDanKirimNotifJadwal(List<CloudJadwal> cloudList) async {
    final lokalList = await DbHelper.instance.getAllJadwal();
    final matkulSaya =
        lokalList.map((e) => e.namaMatkul.toLowerCase().trim()).toSet();
    final sudahNotif = await _getEventTerkirim();
    bool adaBaru = false;

    for (final c in cloudList) {
      if (!matkulSaya.contains(c.namaMatkul.toLowerCase().trim())) continue;
      if (!c.liburMingguIni && !c.sedangReschedule) continue;

      final waktuStamp = c.updatedAt?.millisecondsSinceEpoch ?? 0;
      final statusKey = c.liburMingguIni ? 'libur' : 'reschedule';
      final eventKey = 'jadwal_${c.docId}_${statusKey}_$waktuStamp';

      if (!sudahNotif.contains(eventKey)) {
        sudahNotif.add(eventKey);
        adaBaru = true;
        await AlarmService.instance.tampilkanNotifInfoKelas(
          uniqueKey: eventKey,
          title: c.liburMingguIni
              ? '📢 Kelas Diliburkan: ${c.namaMatkul}'
              : '🔄 Jadwal Diubah: ${c.namaMatkul}',
          body: c.liburMingguIni
              ? 'Perkuliahan minggu ini ditiadakan (otomatis reset Senin depan).'
              : 'Pindah ke hari ${c.hari} pukul ${c.jamMulai} WIB di ${c.ruangan}.',
        );
      }
    }

    if (adaBaru) {
      await _simpanEventTerkirim(sudahNotif);
    }
  }

  Future<void> _sinkronkanAlarmDanNotifTugas(
      List<TugasKuliah> tugasList) async {
    final lokalList = await DbHelper.instance.getAllJadwal();
    final matkulSaya =
        lokalList.map((e) => e.namaMatkul.toLowerCase().trim()).toSet();
    final selesaiIds = await TugasService.getDaftarSelesai();
    final sudahNotif = await _getEventTerkirim();
    bool adaBaru = false;

    for (final t in tugasList) {
      final cocokMatkul = matkulSaya.isEmpty ||
          matkulSaya.contains(t.namaMatkul.toLowerCase().trim());
      if (!cocokMatkul) continue;

      if (selesaiIds.contains(t.docId)) {
        await AlarmService.instance.batalkanAlarm(t.alarmId);
      } else {
        await AlarmService.instance.jadwalkanAlarmTugasH1(t);
      }

      final eventKey = 'tugas_${t.docId}';
      if (!sudahNotif.contains(eventKey)) {
        sudahNotif.add(eventKey);
        adaBaru = true;
        final jamStr =
            '${t.deadline.hour.toString().padLeft(2, '0')}:${t.deadline.minute.toString().padLeft(2, '0')}';
        await AlarmService.instance.tampilkanNotifInfoKelas(
          uniqueKey: eventKey,
          title: '📝 Tugas Baru: ${t.namaMatkul}',
          body:
              '${t.judul} • Deadline ${t.deadline.day}/${t.deadline.month} pukul $jamStr WIB (Alarm H-1 aktif).',
        );
      }
    }

    if (adaBaru) {
      await _simpanEventTerkirim(sudahNotif);
    }
  }

  bool _isLiburHariIni(Jadwal j) {
    return j.liburMingguIni ||
        (j.sudahAbsenHariIni && j.lastAbsenStatus == 'Libur');
  }

  Future<void> _toggleLiburHariIni(Jadwal j) async {
    final user = _currentUser;
    if (user == null || !user.isAdmin) return;

    final sedangLibur = _isLiburHariIni(j);

    await CloudJadwalService.setLiburMingguIni(
      kodeKelas: user.kodeKelas,
      docId: j.cloudId,
      jadwalAsli: j,
      libur: !sedangLibur,
    );

    if (j.id != null) {
      final updated = j.copyWith(liburMingguIni: !sedangLibur);
      await AlarmService.instance.batalkanAlarm(j.id!);
      await AlarmService.instance.jadwalkanAlarmMatkul(
        updated,
        lewatiHariIni: !sedangLibur,
      );
    }

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          sedangLibur
              ? 'Status libur dibatalkan untuk mahasiswa dengan matkul ini!'
              : '${j.namaMatkul} diliburkan minggu ini (otomatis reset Senin depan).',
        ),
        backgroundColor: sedangLibur
            ? const Color(0xFF1E3A8A)
            : Colors.blueGrey.shade700,
      ),
    );
  }

  Future<void> _tampilkanDialogAturAlarm(Jadwal j) async {
    int pilihanMenit = j.pengingatMenit;
    final opsi = [0, 5, 10, 15, 30];

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setStateDlg) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: const Text(
            'Atur Pengingat Alarm',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: opsi.map((menit) {
              final terpilih = pilihanMenit == menit;
              return ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  terpilih
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_unchecked_rounded,
                  color: terpilih
                      ? const Color(0xFF1E3A8A)
                      : const Color(0xFF64748B),
                ),
                title: Text(
                  menit == 0
                      ? 'Tepat waktu (0 menit)'
                      : '$menit menit sebelum masuk',
                  style: TextStyle(
                    fontWeight: terpilih ? FontWeight.w700 : FontWeight.w500,
                    color: const Color(0xFF0F172A),
                  ),
                ),
                onTap: () => setStateDlg(() => pilihanMenit = menit),
              );
            }).toList(),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Batal'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1E3A8A),
                foregroundColor: Colors.white,
              ),
              onPressed: () async {
                final updated = j.copyWith(pengingatMenit: pilihanMenit);
                await DbHelper.instance.updateJadwal(updated);
                if (updated.id != null) {
                  await AlarmService.instance.batalkanAlarm(updated.id!);
                  await AlarmService.instance.jadwalkanAlarmMatkul(
                    updated,
                    lewatiHariIni: _isLiburHariIni(updated),
                  );
                }
                if (ctx.mounted) Navigator.pop(ctx);
                await _gabungkanLokalDenganCloud();
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _cekTutorialPertamaKali() async {
    if (_sudahCekTutorial) return;
    _sudahCekTutorial = true;
    final selesai =
        await DbHelper.instance.secureStorage.read(key: 'siapabsen_tutorial_v1');
    if (selesai != '1' && mounted) {
      await _jalankanTutorialLengkap();
    }
  }

  Future<void> _jalankanTutorialLengkap() async {
    if (!mounted) return;
    setState(() => _selectedIndex = 0);

    await Navigator.push(
      context,
      PageRouteBuilder(
        opaque: false,
        pageBuilder: (_, __, ___) => const WelcomeOnboardingScreen(),
        transitionsBuilder: (_, anim, __, child) =>
            FadeTransition(opacity: anim, child: child),
      ),
    );

    if (!mounted) return;
    await Future.delayed(const Duration(milliseconds: 350));
    if (!mounted) return;

    _tampilkanSpotlightCoachMarks();
    await DbHelper.instance.secureStorage
        .write(key: 'siapabsen_tutorial_v1', value: '1');
  }

  void _tampilkanSpotlightCoachMarks() {
    _coachOverlay?.remove();
    final steps = <CoachMarkStep>[
      CoachMarkStep(
        targetKey: _keyHeroCard,
        title: 'Kartu Kelas & Absen 1-Klik',
        description:
            'Menampilkan jadwal KRS pribadimu, hitung mundur masuk, dan tombol langsung ke portal absensi.',
        icon: Icons.bolt_rounded,
      ),
      if (_semuaJadwal.isNotEmpty)
        CoachMarkStep(
          targetKey: _keyTesAlarm,
          title: 'Tes Dering Alarm Anti-Telat',
          description:
              'Tekan ikon lonceng kapan saja untuk menguji bunyi notifikasi alarm pengingat sebelum jam masuk kuliah.',
          icon: Icons.notifications_active_rounded,
        ),
      CoachMarkStep(
        targetKey: _keyFabTambah,
        title: 'Tambah Jadwal Manual',
        description:
            'Tambahkan jadwal tambahan atau kelas pengganti ke daftar KRS pribadimu kapan saja.',
        icon: Icons.add_circle_outline_rounded,
      ),
      CoachMarkStep(
        targetKey: _keyBottomNav,
        title: 'Modul, Tugas & Kuota 75%',
        description:
            'Buka tab "Modul" untuk materi & tugas ber-alarm H-1, atau tab "Rekap & Portal" untuk memantau kuota absen.',
        icon: Icons.pie_chart_rounded,
      ),
    ];

    _coachOverlay = OverlayEntry(
      builder: (_) => CoachMarkOverlay(
        steps: steps,
        onFinish: () {
          _coachOverlay?.remove();
          _coachOverlay = null;
        },
      ),
    );

    Overlay.of(context).insert(_coachOverlay!);
  }

  String _namaHariIni() {
    switch (DateTime.now().weekday) {
      case DateTime.monday:
        return 'Senin';
      case DateTime.tuesday:
        return 'Selasa';
      case DateTime.wednesday:
        return 'Rabu';
      case DateTime.thursday:
        return 'Kamis';
      case DateTime.friday:
        return 'Jumat';
      case DateTime.saturday:
        return 'Sabtu';
      default:
        return 'Senin';
    }
  }

  String _tanggalLengkap() {
    const bulan = [
      '',
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'Mei',
      'Jun',
      'Jul',
      'Agu',
      'Sep',
      'Okt',
      'Nov',
      'Des',
    ];
    final now = DateTime.now();
    return '${_namaHariIni()}, ${now.day} ${bulan[now.month]} ${now.year}';
  }

  ({String label, bool sedangBerlangsung, bool hariIni}) _statusWaktuKelas(
      Jadwal jadwal) {
    final hariIni = _namaHariIni();
    if (jadwal.hari != hariIni) {
      return (
        label: 'Jadwal hari ${jadwal.hari}',
        sedangBerlangsung: false,
        hariIni: false,
      );
    }

    final parts = jadwal.jamMulai.replaceAll('.', ':').split(':');
    if (parts.length < 2) {
      return (
        label: 'Pukul ${jadwal.jamMulai} WIB',
        sedangBerlangsung: false,
        hariIni: true,
      );
    }

    final jam = int.tryParse(parts[0].trim()) ?? 0;
    final menit = int.tryParse(parts[1].trim()) ?? 0;
    final now = DateTime.now();
    final waktuMulai = DateTime(now.year, now.month, now.day, jam, menit);
    final selisih = waktuMulai.difference(now);

    if (selisih.inSeconds > 0) {
      final j = selisih.inHours;
      final m = selisih.inMinutes.remainder(60);
      final d = selisih.inSeconds.remainder(60);
      final teksWaktu = j > 0
          ? '${j}j ${m}m ${d}d'
          : (m > 0 ? '${m}m ${d}d' : '${d} detik');
      return (
        label: 'Mulai dalam $teksWaktu',
        sedangBerlangsung: false,
        hariIni: true,
      );
    } else if (selisih.inMinutes >= -100) {
      final lewatMenit = selisih.inMinutes.abs();
      return (
        label: lewatMenit == 0
            ? 'Baru saja dimulai • Segera absen!'
            : 'Berlangsung ($lewatMenit mnt lalu) • Segera absen!',
        sedangBerlangsung: true,
        hariIni: true,
      );
    } else {
      return (
        label: 'Sesi hari ini telah selesai',
        sedangBerlangsung: false,
        hariIni: true,
      );
    }
  }

  DateTime _waktuMulaiHariIni(String jamMulai, DateTime now) {
    final bagian = jamMulai.replaceAll('.', ':').split(':');
    final jam = int.tryParse(bagian[0]) ?? 0;
    final menit = bagian.length > 1 ? (int.tryParse(bagian[1]) ?? 0) : 0;
    return DateTime(now.year, now.month, now.day, jam, menit);
  }

  int _indeksHari(String hari) {
    switch (hari.toLowerCase().trim()) {
      case 'senin':
        return DateTime.monday;
      case 'selasa':
        return DateTime.tuesday;
      case 'rabu':
        return DateTime.wednesday;
      case 'kamis':
        return DateTime.thursday;
      case 'jumat':
        return DateTime.friday;
      case 'sabtu':
        return DateTime.saturday;
      case 'minggu':
        return DateTime.sunday;
      default:
        return DateTime.monday;
    }
  }

  Jadwal? _pilihKelasHero(DateTime now, List<Jadwal> jadwalHariIni) {
    final aktifHariIni = jadwalHariIni.where((j) {
      if (j.sudahAbsenHariIni || _isLiburHariIni(j)) return false;
      final batasTampil = _waktuMulaiHariIni(j.jamMulai, now)
          .add(const Duration(minutes: 100));
      return now.isBefore(batasTampil);
    }).toList();

    if (aktifHariIni.isNotEmpty) {
      aktifHariIni.sort((a, b) => _waktuMulaiHariIni(a.jamMulai, now)
          .compareTo(_waktuMulaiHariIni(b.jamMulai, now)));
      return aktifHariIni.first;
    }

    if (_semuaJadwal.isNotEmpty) {
      Jadwal? terdekat;
      Duration? selisihTerpendek;

      for (final j in _semuaJadwal) {
        final targetHari = _indeksHari(j.hari);
        final bedaHari = (targetHari - now.weekday + 7) % 7;
        final jamTarget = _waktuMulaiHariIni(j.jamMulai, now)
            .add(Duration(days: bedaHari));

        final waktuBerikutnya = jamTarget.isBefore(now)
            ? jamTarget.add(const Duration(days: 7))
            : jamTarget;

        final selisih = waktuBerikutnya.difference(now);
        if (selisihTerpendek == null || selisih < selisihTerpendek) {
          selisihTerpendek = selisih;
          terdekat = j;
        }
      }
      if (terdekat != null) return terdekat;
    }

    return jadwalHariIni.isNotEmpty ? jadwalHariIni.last : null;
  }

  Future<void> _bukaFormRescheduleAdmin(Jadwal jadwal) async {
    final user = _currentUser;
    if (user == null || !user.isAdmin) return;

    final refresh = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => FormJadwalScreen(
          jadwal: jadwal,
          isQuickReschedule: true,
        ),
      ),
    );

    if (refresh == true) {
      final lokalTerbaru = await DbHelper.instance.getAllJadwal();
      final cocok = lokalTerbaru.where((e) => e.id == jadwal.id);
      if (cocok.isNotEmpty) {
        final item = cocok.first;
        await DbHelper.instance.updateJadwal(jadwal);

        await CloudJadwalService.rescheduleMingguIni(
          kodeKelas: user.kodeKelas,
          docId: jadwal.cloudId,
          jadwalAsli: jadwal,
          hariBaru: item.hari,
          jamMulaiBaru: item.jamMulai,
          ruanganBaru: item.ruangan,
        );

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Jadwal sementara tersinkron ke semua mahasiswa yang mengambil matkul ini (reset Senin depan).',
              ),
              backgroundColor: Color(0xFF1E3A8A),
            ),
          );
        }
      } else {
        await _gabungkanLokalDenganCloud();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final hariIni = _namaHariIni();
    final jadwalHariIni = _semuaJadwal.where((j) => j.hari == hariIni).toList();
    final kelasTerdekat = _pilihKelasHero(DateTime.now(), jadwalHariIni);
    final tampilkanFab =
        !_loading && (_selectedIndex == 0 || _selectedIndex == 1);

    return Scaffold(
      body: AnimatedAmbientBackground(
        child: Stack(
          children: [
            if (_silentSession != null)
              Positioned(
                left: 0,
                top: 0,
                width: 1,
                height: 1,
                child: Opacity(
                  opacity: 0.01,
                  child: WebViewWidget(controller: _silentSession!.controller),
                ),
              ),
            if (_loading)
              const Center(
                child: CircularProgressIndicator(color: Color(0xFF1E3A8A)),
              )
            else
              SmoothTabSwitcher(
                currentIndex: _selectedIndex,
                children: [
                  _buildDashboardTab(hariIni, jadwalHariIni, kelasTerdekat),
                  _buildSemuaJadwalTab(),
                  ModulScreen(
                    user: _currentUser,
                    daftarJadwal: _semuaJadwal,
                  ),
                  _buildRekapDanPortalTab(),
                ],
              ),
          ],
        ),
      ),
      floatingActionButton: IgnorePointer(
        ignoring: !tampilkanFab,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          opacity: tampilkanFab ? 1.0 : 0.0,
          child: AnimatedScale(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutBack,
            scale: tampilkanFab ? 1.0 : 0.85,
            child: Container(
              key: _keyFabTambah,
              child: _TactileScale(
                child: FloatingActionButton.extended(
                  backgroundColor: const Color(0xFF1E3A8A),
                  foregroundColor: Colors.white,
                  elevation: 4,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text(
                    'Tambah Jadwal',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  onPressed: () async {
                    final refresh = await Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const FormJadwalScreen()),
                    );
                    if (refresh == true) {
                      await _gabungkanLokalDenganCloud();
                    }
                  },
                ),
              ),
            ),
          ),
        ),
      ),
      bottomNavigationBar: SmoothBottomNav(
        key: _keyBottomNav,
        selectedIndex: _selectedIndex,
        onDestinationSelected: (idx) => setState(() => _selectedIndex = idx),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.bolt_outlined),
            selectedIcon: Icon(Icons.bolt_rounded, color: Color(0xFF1E3A8A)),
            label: 'Hari Ini',
          ),
          NavigationDestination(
            icon: Icon(Icons.calendar_month_outlined),
            selectedIcon:
                Icon(Icons.calendar_month_rounded, color: Color(0xFF1E3A8A)),
            label: 'Semua Jadwal',
          ),
          NavigationDestination(
            icon: Icon(Icons.menu_book_outlined),
            selectedIcon:
                Icon(Icons.menu_book_rounded, color: Color(0xFF1E3A8A)),
            label: 'Modul',
          ),
          NavigationDestination(
            icon: Icon(Icons.pie_chart_outline_rounded),
            selectedIcon:
                Icon(Icons.pie_chart_rounded, color: Color(0xFF1E3A8A)),
            label: 'Rekap & Portal',
          ),
        ],
      ),
    );
  }

  Widget _buildDashboardTab(
      String hariIni, List<Jadwal> jadwalHariIni, Jadwal? kelasTerdekat) {
    final roleLabel = _isOwner ? 'OWNER' : (_isAdmin ? 'ADMIN' : 'ANGGOTA');
    final kodeKelas = _currentUser?.kodeKelas ?? '';

    return CustomScrollView(
      physics: const BouncingScrollPhysics(),
      slivers: [
        SliverAppBar(
          expandedHeight: 112,
          pinned: true,
          backgroundColor: const Color(0xFF172554),
          flexibleSpace: FlexibleSpaceBar(
            background: AnimatedGradientBox(
              duration: const Duration(seconds: 6),
              colors: const [
                Color(0xFF0F172A),
                Color(0xFF1E3A8A),
                Color(0xFF1D4ED8),
              ],
              child: Stack(
                children: [
                  Positioned(
                    right: -28,
                    top: -28,
                    child: IgnorePointer(
                      child: Container(
                        width: 140,
                        height: 140,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white.withValues(alpha: 0.06),
                        ),
                      ),
                    ),
                  ),
                  SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(18, 12, 16, 12),
                      child: Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [Color(0xFFF59E0B), Color(0xFFD97706)],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              borderRadius: BorderRadius.circular(14),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFFF59E0B)
                                      .withValues(alpha: 0.35),
                                  blurRadius: 10,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: const Icon(
                              Icons.alarm_on_rounded,
                              color: Color(0xFF0F172A),
                              size: 25,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Text(
                                      'Siap',
                                      style: TextStyle(
                                        fontSize: 22,
                                        fontWeight: FontWeight.w800,
                                        color: Colors.white,
                                        letterSpacing: -0.5,
                                      ),
                                    ),
                                    const Text(
                                      'Absen',
                                      style: TextStyle(
                                        fontSize: 22,
                                        fontWeight: FontWeight.w800,
                                        color: Color(0xFFFBBF24),
                                        letterSpacing: -0.5,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Flexible(
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 7, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: _isAdmin
                                              ? const Color(0xFFF59E0B)
                                                  .withValues(alpha: 0.25)
                                              : Colors.white
                                                  .withValues(alpha: 0.14),
                                          borderRadius:
                                              BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          '$roleLabel • $kodeKelas',
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 9,
                                            fontWeight: FontWeight.w800,
                                            color: _isAdmin
                                                ? const Color(0xFFFDE68A)
                                                : Colors.white,
                                            letterSpacing: 0.4,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  _tanggalLengkap(),
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    color: Color(0xFFCBD5E1),
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          _TactileScale(
                            child: Material(
                              color: Colors.white.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(12),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(12),
                                onTap: _jalankanTutorialLengkap,
                                child: const Padding(
                                  padding: EdgeInsets.all(10),
                                  child: Icon(
                                    Icons.help_outline_rounded,
                                    color: Colors.white,
                                    size: 21,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          if (kelasTerdekat != null) ...[
                            const SizedBox(width: 8),
                            Container(
                              key: _keyTesAlarm,
                              child: _TactileScale(
                                child: Material(
                                  color: Colors.white.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(12),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(12),
                                    onTap: () => AlarmService.instance
                                        .tesNotifikasiSekarang(
                                      kelasTerdekat.namaMatkul,
                                      kelasTerdekat.ruangan,
                                    ),
                                    child: const Padding(
                                      padding: EdgeInsets.all(10),
                                      child: Icon(
                                        Icons.notifications_active_rounded,
                                        color: Color(0xFFFBBF24),
                                        size: 22,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_sedangTarikOtomatis)
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFF6FF),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFBFDBFE)),
                    ),
                    child: const Row(
                      children: [
                        SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: Color(0xFF1E3A8A),
                          ),
                        ),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Sedang menarik jadwal KRS otomatis dari SIMKULIAH...',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF1E3A8A),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                _FadeSlideIn(
                  index: 0,
                  child: Container(
                    key: _keyHeroCard,
                    child: kelasTerdekat != null
                        ? _buildHeroCard(kelasTerdekat)
                        : _buildEmptyHeroCard(),
                  ),
                ),
                const SizedBox(height: 22),
                _FadeSlideIn(
                  index: 1,
                  child: Row(
                    children: [
                      const Icon(Icons.today_rounded,
                          size: 19, color: Color(0xFF1E3A8A)),
                      const SizedBox(width: 8),
                      Text(
                        'Daftar Kuliah Hari $hariIni',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 3),
                        decoration: BoxDecoration(
                          color:
                              const Color(0xFF1E3A8A).withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          '${jadwalHariIni.length} Kelas',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF1E3A8A),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                if (jadwalHariIni.isEmpty)
                  _FadeSlideIn(
                    index: 2,
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.92),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: const Column(
                        children: [
                          Icon(Icons.weekend_outlined,
                              size: 36, color: Color(0xFF94A3B8)),
                          SizedBox(height: 8),
                          Text(
                            'Tidak ada jadwal kuliah hari ini.',
                            style: TextStyle(
                              color: Color(0xFF64748B),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  ...List.generate(
                    jadwalHariIni.length,
                    (idx) => _FadeSlideIn(
                      index: idx + 2,
                      child: _buildJadwalCard(jadwalHariIni[idx]),
                    ),
                  ),
                const SizedBox(height: 84),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHeroCard(Jadwal jadwal) {
    final sudahAbsen = jadwal.sudahAbsenHariIni;
    final sedangLibur = _isLiburHariIni(jadwal);
    final statusWaktu = _statusWaktuKelas(jadwal);

    return SizedBox(
      width: double.infinity,
      child: AnimatedGradientBox(
        duration: const Duration(seconds: 4),
        colors: sedangLibur
            ? const [Color(0xFF1E293B), Color(0xFF334155), Color(0xFF475569)]
            : const [Color(0xFF0F172A), Color(0xFF1E3A8A), Color(0xFF2563EB)],
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: (sedangLibur
                    ? const Color(0xFF334155)
                    : const Color(0xFF1E3A8A))
                .withValues(alpha: 0.34),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
        child: Stack(
          children: [
            Positioned(
              right: -25,
              bottom: -35,
              child: IgnorePointer(
                child: Container(
                  width: 150,
                  height: 150,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withValues(alpha: 0.07),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: sedangLibur
                                ? const Color(0xFF64748B)
                                : (sudahAbsen
                                    ? const Color(0xFF16A34A)
                                    : const Color(0xFFF59E0B)),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (sedangLibur)
                                const Icon(Icons.event_busy_rounded,
                                    size: 13, color: Colors.white)
                              else if (sudahAbsen)
                                const Icon(Icons.check_circle_rounded,
                                    size: 13, color: Colors.white)
                              else
                                const _LivePulseDot(color: Color(0xFF172554)),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  sedangLibur
                                      ? 'KELAS DITIADAKAN • LIBUR MINGGU INI'
                                      : (sudahAbsen
                                          ? 'SUDAH ABSEN HARI INI • ${(jadwal.lastAbsenStatus ?? "HADIR").toUpperCase()}'
                                          : 'KELAS BERIKUTNYA • ${jadwal.hari.toUpperCase()}'),
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                    color: (sudahAbsen || sedangLibur)
                                        ? Colors.white
                                        : const Color(0xFF0F172A),
                                    letterSpacing: 0.4,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (jadwal.isRescheduled) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.redAccent,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Text(
                            'RESCHEDULED',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    jadwal.namaMatkul,
                    style: const TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      _heroInfoChip(Icons.access_time_filled_rounded,
                          '${jadwal.jamMulai} WIB'),
                      _heroInfoChip(Icons.location_on_rounded, jadwal.ruangan),
                    ],
                  ),
                  if (!sudahAbsen && !sedangLibur) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: statusWaktu.sedangBerlangsung
                            ? const Color(0xFFEF4444).withValues(alpha: 0.25)
                            : Colors.black.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: statusWaktu.sedangBerlangsung
                              ? const Color(0xFFFCA5A5).withValues(alpha: 0.7)
                              : Colors.white.withValues(alpha: 0.14),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            statusWaktu.sedangBerlangsung
                                ? Icons.warning_amber_rounded
                                : Icons.timer_outlined,
                            size: 14,
                            color: statusWaktu.sedangBerlangsung
                                ? const Color(0xFFFCA5A5)
                                : const Color(0xFFFDE68A),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              statusWaktu.label,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: statusWaktu.sedangBerlangsung
                                    ? Colors.white
                                    : const Color(0xFFFDE68A),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Icon(Icons.person_outline_rounded,
                          size: 15, color: Color(0xFFCBD5E1)),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          jadwal.dosen,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            color: Color(0xFFCBD5E1),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  if (sedangLibur)
                    Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 13),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.28),
                              ),
                            ),
                            child: const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.notifications_off_rounded,
                                    color: Color(0xFFCBD5E1), size: 19),
                                SizedBox(width: 7),
                                Flexible(
                                  child: Text(
                                    'Kelas Diliburkan Minggu Ini',
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (_isAdmin) ...[
                          const SizedBox(width: 10),
                          Expanded(
                            child: _TactileScale(
                              child: OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Colors.white,
                                  backgroundColor:
                                      Colors.white.withValues(alpha: 0.1),
                                  side: BorderSide(
                                    color: Colors.white.withValues(alpha: 0.4),
                                  ),
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 14),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                                onPressed: () => _toggleLiburHariIni(jadwal),
                                child: const Text(
                                  'Batalkan',
                                  style: TextStyle(fontWeight: FontWeight.w700),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    )
                  else if (sudahAbsen)
                    Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 13),
                            decoration: BoxDecoration(
                              color:
                                  const Color(0xFF22C55E).withValues(alpha: 0.22),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: const Color(0xFF4ADE80)
                                    .withValues(alpha: 0.65),
                              ),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(Icons.verified_rounded,
                                    color: Color(0xFF4ADE80), size: 20),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    'Absen ${jadwal.lastAbsenStatus ?? "Hadir"} Tercatat',
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 13.5,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _TactileScale(
                            child: OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.white,
                                backgroundColor:
                                    Colors.white.withValues(alpha: 0.08),
                                side: BorderSide(
                                  color: Colors.white.withValues(alpha: 0.35),
                                ),
                                padding:
                                    const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              onPressed: () async {
                                final refresh = await Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) =>
                                        WebviewAbsenScreen(jadwal: jadwal),
                                  ),
                                );
                                if (refresh == true) {
                                  await _gabungkanLokalDenganCloud();
                                }
                              },
                              child: const Text(
                                'Cek Portal',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                            ),
                          ),
                        ),
                      ],
                    )
                  else
                    Column(
                      children: [
                        Row(
                          children: [
                            Expanded(
                              flex: 2,
                              child: _TactileScale(
                                child: ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFFF59E0B),
                                    foregroundColor: const Color(0xFF0F172A),
                                    elevation: 0,
                                    padding: const EdgeInsets.symmetric(
                                        vertical: 14),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                  ),
                                  icon:
                                      const Icon(Icons.login_rounded, size: 20),
                                  label: const Text(
                                    'Buka Portal Absen',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 14,
                                    ),
                                  ),
                                  onPressed: () async {
                                    final refresh = await Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) =>
                                            WebviewAbsenScreen(jadwal: jadwal),
                                      ),
                                    );
                                    if (refresh == true) {
                                      await _gabungkanLokalDenganCloud();
                                    }
                                  },
                                ),
                              ),
                            ),
                            if (_isAdmin) ...[
                              const SizedBox(width: 10),
                              Expanded(
                                child: _TactileScale(
                                  child: OutlinedButton(
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: Colors.white,
                                      backgroundColor:
                                          Colors.white.withValues(alpha: 0.08),
                                      side: BorderSide(
                                        color:
                                            Colors.white.withValues(alpha: 0.35),
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                          vertical: 14),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                    ),
                                    onPressed: () =>
                                        _bukaFormRescheduleAdmin(jadwal),
                                    child: const Text(
                                      'Reschedule',
                                      style: TextStyle(
                                          fontWeight: FontWeight.w700),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        if (_isAdmin && statusWaktu.hariIni) ...[
                          const SizedBox(height: 8),
                          SizedBox(
                            width: double.infinity,
                            child: TextButton.icon(
                              style: TextButton.styleFrom(
                                foregroundColor: const Color(0xFFCBD5E1),
                                backgroundColor:
                                    Colors.white.withValues(alpha: 0.06),
                                padding:
                                    const EdgeInsets.symmetric(vertical: 8),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(11),
                                ),
                              ),
                              icon: const Icon(Icons.event_busy_rounded,
                                  size: 16),
                              label: const Text(
                                'Liburkan Kelas Minggu Ini (Sinkron Matkul)',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              onPressed: () => _toggleLiburHariIni(jadwal),
                            ),
                          ),
                        ],
                      ],
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _heroInfoChip(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: const Color(0xFFFBBF24)),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyHeroCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF1E3A8A).withValues(alpha: 0.08),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.event_available_rounded,
                size: 40, color: Color(0xFF1E3A8A)),
          ),
          const SizedBox(height: 12),
          const Text(
            'Belum Ada Jadwal KRS Tersimpan',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Tarik jadwal otomatis dari SIMKULIAH sesuai KRS akunmu, atau tambahkan jadwal secara manual.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Color(0xFF64748B), fontSize: 13),
          ),
          const SizedBox(height: 16),
          _TactileScale(
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1E3A8A),
                foregroundColor: Colors.white,
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: const Icon(Icons.cloud_download_rounded),
              label: const Text(
                'Tarik Jadwal KRS dari SIMKULIAH',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              onPressed: () async {
                final refresh = await Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => const ImportJadwalScreen()),
                );
                if (refresh == true) {
                  await _gabungkanLokalDenganCloud();
                }
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildJadwalCard(Jadwal j, {bool showHari = false}) {
    final sedangLibur = _isLiburHariIni(j);
    final isHariIni = j.hari == _namaHariIni();

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: sedangLibur
            ? const Color(0xFFF8FAFC)
            : Colors.white.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: sedangLibur
              ? const Color(0xFFCBD5E1)
              : (j.sudahAbsenHariIni
                  ? Colors.green.shade200
                  : const Color(0xFFE2E8F0)),
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () async {
            final refresh = await Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => WebviewAbsenScreen(jadwal: j),
              ),
            );
            if (refresh == true) {
              await _gabungkanLokalDenganCloud();
            }
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Container(
                  width: 64,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: sedangLibur
                          ? [
                              const Color(0xFFE2E8F0),
                              const Color(0xFFF1F5F9),
                            ]
                          : (j.sudahAbsenHariIni
                              ? [
                                  Colors.green.shade100,
                                  Colors.green.shade50,
                                ]
                              : [
                                  const Color(0xFF1E3A8A)
                                      .withValues(alpha: 0.12),
                                  const Color(0xFF2563EB)
                                      .withValues(alpha: 0.08),
                                ]),
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    children: [
                      Text(
                        j.jamMulai,
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14.5,
                          color: sedangLibur
                              ? const Color(0xFF64748B)
                              : (j.sudahAbsenHariIni
                                  ? Colors.green.shade800
                                  : const Color(0xFF1E3A8A)),
                        ),
                      ),
                      const SizedBox(height: 2),
                      const Text(
                        'WIB',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        j.namaMatkul,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14.5,
                          color: sedangLibur
                              ? const Color(0xFF64748B)
                              : const Color(0xFF0F172A),
                          decoration:
                              sedangLibur ? TextDecoration.lineThrough : null,
                        ),
                      ),
                      if (j.isRescheduled ||
                          sedangLibur ||
                          j.sudahAbsenHariIni) ...[
                        const SizedBox(height: 5),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            if (j.isRescheduled)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Colors.amber.shade100,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: const Text(
                                  'Diubah Minggu Ini',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.deepOrange,
                                  ),
                                ),
                              ),
                            if (sedangLibur)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFE2E8F0),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: const Text(
                                  'Libur Minggu Ini',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF475569),
                                  ),
                                ),
                              )
                            else if (j.sudahAbsenHariIni)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Colors.green.shade100,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  '✓ ${j.lastAbsenStatus ?? "Hadir"}',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.green.shade800,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 5),
                      Row(
                        children: [
                          Icon(
                            showHari
                                ? Icons.calendar_today_rounded
                                : Icons.room_outlined,
                            size: 13,
                            color: const Color(0xFF64748B),
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              '${showHari ? "${j.hari} • " : ""}${j.ruangan}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                color: Color(0xFF64748B),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(
                            sedangLibur
                                ? Icons.notifications_off_outlined
                                : Icons.alarm_rounded,
                            size: 13,
                            color: sedangLibur
                                ? const Color(0xFF64748B)
                                : const Color(0xFFD97706),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            sedangLibur
                                ? 'Alarm minggu ini dibisukan'
                                : (j.pengingatMenit == 0
                                    ? 'Alarm tepat waktu'
                                    : 'Alarm -${j.pengingatMenit} menit'),
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: sedangLibur
                                  ? const Color(0xFF64748B)
                                  : const Color(0xFFB45309),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      GestureDetector(
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => ModulScreen(
                                user: _currentUser,
                                daftarJadwal: _semuaJadwal,
                                matkulAwal: j.namaMatkul,
                              ),
                            ),
                          );
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color:
                                const Color(0xFF1E3A8A).withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: const Color(0xFF1E3A8A)
                                  .withValues(alpha: 0.18),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.menu_book_rounded,
                                size: 13.5,
                                color: Color(0xFF1E3A8A),
                              ),
                              const SizedBox(width: 5),
                              Text(
                                _isAdmin
                                    ? 'Modul & Tugas Matkul'
                                    : 'Lihat Modul & Tugas',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF1E3A8A),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  icon: const Icon(Icons.more_vert_rounded,
                      color: Color(0xFF64748B)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  onSelected: (val) async {
                    if (val == 'absen') {
                      final refresh = await Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => WebviewAbsenScreen(jadwal: j)),
                      );
                      if (refresh == true) {
                        await _gabungkanLokalDenganCloud();
                      }
                    } else if (val == 'edit_jadwal') {
                      final refresh = await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => FormJadwalScreen(jadwal: j),
                        ),
                      );
                      if (refresh == true) {
                        await _gabungkanLokalDenganCloud();
                      }
                    } else if (val == 'atur_alarm') {
                      await _tampilkanDialogAturAlarm(j);
                    } else if (val == 'reschedule' && _isAdmin) {
                      await _bukaFormRescheduleAdmin(j);
                    } else if (val == 'libur' && _isAdmin) {
                      await _toggleLiburHariIni(j);
                    } else if (val == 'hapus') {
                      if (j.id != null) {
                        await AlarmService.instance.batalkanAlarm(j.id!);
                        await DbHelper.instance.deleteJadwal(j.id!);
                      }
                      await _gabungkanLokalDenganCloud();
                    }
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(
                        value: 'absen', child: Text('Buka Portal Absen')),
                    const PopupMenuItem(
                      value: 'edit_jadwal',
                      child: Text('Edit Hari / Jam (Jadwal Saya)'),
                    ),
                    const PopupMenuItem(
                      value: 'atur_alarm',
                      child: Text('Atur Pengingat Alarm'),
                    ),
                    if (_isAdmin) ...[
                      const PopupMenuItem(
                          value: 'reschedule',
                          child: Text('Reschedule Minggu Ini (Sinkron Kelas)')),
                      if (isHariIni)
                        PopupMenuItem(
                          value: 'libur',
                          child: Text(sedangLibur
                              ? 'Batalkan Libur Minggu Ini'
                              : 'Liburkan Minggu Ini (Sinkron Kelas)'),
                        ),
                    ],
                    const PopupMenuItem(
                      value: 'hapus',
                      child: Text('Hapus dari Jadwal Saya',
                          style: TextStyle(color: Colors.red)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSemuaJadwalTab() {
    final jadwalTersaring = _filterHari == 'Semua'
        ? _semuaJadwal
        : _semuaJadwal.where((j) => j.hari == _filterHari).toList();

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text(
          'Jadwal KRS Saya',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: TextButton.icon(
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFF0F172A),
                backgroundColor: const Color(0xFFFBBF24),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              icon: const Icon(Icons.cloud_download_rounded, size: 18),
              label: const Text(
                'Impor Portal',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5),
              ),
              onPressed: () async {
                final refresh = await Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => const ImportJadwalScreen()),
                );
                if (refresh == true) {
                  await _gabungkanLokalDenganCloud();
                }
              },
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            color: Colors.white.withValues(alpha: 0.9),
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: _opsiHari.map((hari) {
                  final aktif = _filterHari == hari;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: GestureDetector(
                      onTap: () {
                        if (_filterHari != hari) {
                          HapticFeedback.selectionClick();
                          setState(() => _filterHari = hari);
                        }
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        curve: Curves.easeOutCubic,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 7),
                        decoration: BoxDecoration(
                          color: aktif
                              ? const Color(0xFF1E3A8A)
                              : const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          hari,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: aktif
                                ? Colors.white
                                : const Color(0xFF475569),
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
          Expanded(
            child: jadwalTersaring.isEmpty
                ? const Center(
                    child: Text(
                      'Tidak ada jadwal pada kategori ini.',
                      style: TextStyle(color: Color(0xFF64748B)),
                    ),
                  )
                : ListView.builder(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 84),
                    itemCount: jadwalTersaring.length,
                    itemBuilder: (_, idx) => _FadeSlideIn(
                      index: idx,
                      child: _buildJadwalCard(
                        jadwalTersaring[idx],
                        showHari: true,
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildRekapDanPortalTab() {
    final rataRataHadir = _semuaJadwal.isEmpty
        ? 100.0
        : _semuaJadwal
                .map((j) => j.persentaseHadir)
                .reduce((a, b) => a + b) /
            _semuaJadwal.length;

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text(
          'Rekap Kehadiran & Portal',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
        ),
        actions: [
          IconButton(
            tooltip: 'Ganti Akun / Keluar',
            icon: const Icon(Icons.logout_rounded),
            onPressed: () async {
              await AuthSession.logout();
              if (!mounted) return;
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(builder: (_) => const LoginScreen()),
              );
            },
          ),
        ],
      ),
      body: ListView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          if (_currentUser != null)
            _FadeSlideIn(
              index: 0,
              child: Container(
                margin: const EdgeInsets.only(bottom: 12),
                child: AnimatedGradientBox(
                  duration: const Duration(seconds: 5),
                  colors: const [
                    Color(0xFF0F172A),
                    Color(0xFF172554),
                    Color(0xFF1E3A8A),
                  ],
                  borderRadius: BorderRadius.circular(16),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 12),
                    child: Row(
                      children: [
                        CircleAvatar(
                          backgroundColor: const Color(0xFFF59E0B),
                          child: Text(
                            _currentUser!.nama.isNotEmpty
                                ? _currentUser!.nama[0].toUpperCase()
                                : 'M',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _currentUser!.nama,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14.5,
                                  color: Colors.white,
                                ),
                              ),
                              Text(
                                'NIM ${_currentUser!.nim} • Kelas ${_currentUser!.kodeKelas}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFFCBD5E1),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: _isAdmin
                                ? const Color(0xFFF59E0B)
                                : Colors.white.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            _isOwner
                                ? 'Owner'
                                : (_isAdmin ? 'Admin' : 'Anggota'),
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: _isAdmin
                                  ? const Color(0xFF0F172A)
                                  : Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          if (_isOwner)
            _FadeSlideIn(
              index: 1,
              child: Container(
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.94),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFFDE68A)),
                ),
                child: ListTile(
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  leading: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF59E0B).withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.admin_panel_settings_rounded,
                        color: Color(0xFFD97706)),
                  ),
                  title: const Text(
                    'Kelola Admin & Database User',
                    style:
                        TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
                  ),
                  subtitle: const Text(
                    'Angkat Admin atau hapus akun pengguna dari database',
                    style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: _tampilkanDialogKelolaAdmin,
                ),
              ),
            ),
          _FadeSlideIn(
            index: 2,
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.94),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: ListTile(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                leading: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1E3A8A).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.vpn_key_rounded,
                      color: Color(0xFF1E3A8A)),
                ),
                title: const Text(
                  'Konfigurasi Auto-Fill Portal Kampus',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
                ),
                subtitle: const Text(
                  'Ubah URL, NIM & Password portal jika berbeda dengan akun',
                  style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: _tampilkanDialogPortal,
              ),
            ),
          ),
          const SizedBox(height: 18),
          _FadeSlideIn(
            index: 3,
            child: Row(
              children: [
                const Text(
                  'Statistik Kehadiran Per Mata Kuliah',
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF0F172A),
                  ),
                ),
                const Spacer(),
                if (_semuaJadwal.isNotEmpty)
                  Text(
                    'Rata-rata ${rataRataHadir.toStringAsFixed(0)}%',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF1E3A8A),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          if (_semuaJadwal.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(20),
                child: Text('Belum ada data mata kuliah.'),
              ),
            )
          else
            ...List.generate(_semuaJadwal.length, (idx) {
              final j = _semuaJadwal[idx];
              final persen = j.persentaseHadir;
              final aman = persen >= 75.0;

              const int maksTidakHadir = 4;
              final totalTidakHadir = j.izin + j.sakit + j.alpha;
              final sisaJatah = maksTidakHadir - totalTidakHadir;

              final String infoKuota;
              final Color warnaKuota;
              final IconData ikonKuota;

              if (sisaJatah > 1) {
                infoKuota =
                    'Aman • Sisa jatah tidak hadir: $sisaJatah× pertemuan lagi';
                warnaKuota = Colors.green.shade700;
                ikonKuota = Icons.verified_outlined;
              } else if (sisaJatah == 1) {
                infoKuota =
                    'Waspada • Sisa jatah tidak hadir tinggal 1× pertemuan';
                warnaKuota = Colors.orange.shade800;
                ikonKuota = Icons.info_outline_rounded;
              } else if (sisaJatah == 0) {
                infoKuota =
                    'Batas Kritis (75%) • Wajib hadir di sisa pertemuan';
                warnaKuota = Colors.deepOrange.shade700;
                ikonKuota = Icons.warning_amber_rounded;
              } else {
                infoKuota =
                    'Melebihi batas absen (${totalTidakHadir}× dari maks $maksTidakHadir×)';
                warnaKuota = Colors.red.shade700;
                ikonKuota = Icons.error_outline_rounded;
              }

              return _FadeSlideIn(
                index: idx + 4,
                child: Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(15),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.94),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              j.namaMatkul,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 14.5,
                                color: Color(0xFF0F172A),
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 9, vertical: 3),
                            decoration: BoxDecoration(
                              color: aman
                                  ? Colors.green.shade50
                                  : Colors.red.shade50,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              '${persen.toStringAsFixed(0)}%',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 14,
                                color: aman
                                    ? Colors.green.shade700
                                    : Colors.red.shade700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TweenAnimationBuilder<double>(
                        tween: Tween<double>(begin: 0, end: persen / 100),
                        duration: const Duration(milliseconds: 550),
                        curve: Curves.easeOutCubic,
                        builder: (context, value, _) {
                          return ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: LinearProgressIndicator(
                              value: value,
                              minHeight: 8,
                              color: aman ? Colors.green : Colors.red,
                              backgroundColor: const Color(0xFFF1F5F9),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 9),
                      Text(
                        'Hadir: ${j.hadir}  •  Izin: ${j.izin}  •  Sakit: ${j.sakit}  •  Alpha: ${j.alpha}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF64748B),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Icon(ikonKuota, size: 14, color: warnaKuota),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              infoKuota,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: warnaKuota,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  Future<void> _tampilkanDialogPortal() async {
    final config = await DbHelper.instance.getPortalConfig();
    final urlCtrl = TextEditingController(text: config['url']);
    final nimCtrl = TextEditingController(text: config['nim']);
    final passCtrl = TextEditingController(text: config['pass']);

    if (!mounted) return;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text(
          'Kredensial Portal Absensi',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: urlCtrl,
              decoration: const InputDecoration(
                labelText: 'URL Portal Kampus',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: nimCtrl,
              decoration: const InputDecoration(
                labelText: 'NIM / Username',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: passCtrl,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Password',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF1E3A8A),
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              await DbHelper.instance.savePortalConfig(
                urlCtrl.text.trim(),
                nimCtrl.text.trim(),
                passCtrl.text.trim(),
              );
              if (ctx.mounted) Navigator.pop(ctx);
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Kredensial tersimpan aman di perangkat'),
                  ),
                );
              }
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
  }

  void _tampilkanDialogKelolaAdmin() {
    final user = _currentUser;
    if (user == null || !user.isOwner) return;
    final nimTambahCtrl = TextEditingController();
    int tabKelola = 0;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setStateDlg) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: const Text(
            'Kelola Admin & Database User',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
          ),
          content: SizedBox(
            width: double.maxFinite,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          onTap: () => setStateDlg(() => tabKelola = 0),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            decoration: BoxDecoration(
                              color: tabKelola == 0
                                  ? const Color(0xFF1E3A8A)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              'Kelas ${user.kodeKelas}',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: tabKelola == 0
                                    ? Colors.white
                                    : const Color(0xFF475569),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: GestureDetector(
                          onTap: () => setStateDlg(() => tabKelola = 1),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            decoration: BoxDecoration(
                              color: tabKelola == 1
                                  ? const Color(0xFF1E3A8A)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              'Semua Terdaftar',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: tabKelola == 1
                                    ? Colors.white
                                    : const Color(0xFF475569),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (tabKelola == 0) ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: nimTambahCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Tambah Admin via NIM',
                            hintText: 'Contoh: 250504002',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF1E3A8A),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 13),
                        ),
                        onPressed: () async {
                          final nimBaru = nimTambahCtrl.text.trim();
                          if (nimBaru.isEmpty) return;
                          await AuthSession.setRoleAnggota(
                            kodeKelas: user.kodeKelas,
                            nimTarget: nimBaru,
                            jadikanAdmin: true,
                          );
                          nimTambahCtrl.clear();
                        },
                        child: const Text('Angkat'),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                Flexible(
                  child: StreamBuilder<List>(
                    stream: tabKelola == 0
                        ? AuthSession.streamDaftarAnggota(user.kodeKelas)
                        : AuthSession.streamSemuaUserTerdaftar(),
                    builder: (context, snapshot) {
                      if (!snapshot.hasData) {
                        return const Padding(
                          padding: EdgeInsets.all(20),
                          child: CircularProgressIndicator(),
                        );
                      }
                      final daftar = snapshot.data!;
                      if (daftar.isEmpty) {
                        return const Padding(
                          padding: EdgeInsets.all(16),
                          child: Text('Belum ada akun terdaftar.'),
                        );
                      }
                      return ListView.separated(
                        shrinkWrap: true,
                        itemCount: daftar.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (_, idx) {
                          final anggota = daftar[idx] as UserProfile;
                          final roleStr = anggota.isOwner
                              ? 'Owner'
                              : (anggota.isAdmin ? 'Admin' : 'Anggota');

                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              anggota.nama,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13.5,
                              ),
                            ),
                            subtitle: Text(
                              tabKelola == 0
                                  ? 'NIM ${anggota.nim} • $roleStr'
                                  : 'NIM ${anggota.nim} • Kelas ${anggota.kodeKelas} ($roleStr)',
                              style: const TextStyle(fontSize: 11.5),
                            ),
                            trailing: anggota.isOwner
                                ? const Chip(label: Text('Owner'))
                                : Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (tabKelola == 0)
                                        Switch(
                                          value: anggota.isAdmin,
                                          onChanged: (val) =>
                                              AuthSession.setRoleAnggota(
                                            kodeKelas: user.kodeKelas,
                                            nimTarget: anggota.nim,
                                            jadikanAdmin: val,
                                          ),
                                        ),
                                      IconButton(
                                        tooltip: 'Hapus dari Database',
                                        icon: const Icon(
                                          Icons.delete_outline_rounded,
                                          color: Colors.red,
                                          size: 21,
                                        ),
                                        onPressed: () =>
                                            _konfirmasiHapusUser(anggota),
                                      ),
                                    ],
                                  ),
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Tutup'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _konfirmasiHapusUser(UserProfile target) async {
    final owner = _currentUser;
    if (owner == null || !owner.isOwner) return;

    final setuju = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Hapus Database Pengguna?',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16.5),
        ),
        content: Text(
          'Data akun "${target.nama}" (NIM ${target.nim} • Kelas ${target.kodeKelas}) akan dihapus permanen dari database aplikasi.',
          style: const TextStyle(fontSize: 13.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade700,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus Permanen'),
          ),
        ],
      ),
    );

    if (setuju != true) return;

    try {
      await AuthSession.hapusUserDatabase(
        nimTarget: target.nim,
        kodeKelasTarget: target.kodeKelas,
        nimEksekutor: owner.nim,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Database ${target.nama} (${target.nim}) berhasil dihapus.',
          ),
          backgroundColor: Colors.green.shade700,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: Colors.red.shade700,
        ),
      );
    }
  }
}

class _FadeSlideIn extends StatelessWidget {
  final int index;
  final Widget child;

  const _FadeSlideIn({required this.index, required this.child});

  @override
  Widget build(BuildContext context) {
    final delayMs = 240 + (index.clamp(0, 6) * 45);
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0.0, end: 1.0),
      duration: Duration(milliseconds: delayMs),
      curve: Curves.easeOutQuart,
      builder: (context, value, widgetChild) {
        return Opacity(
          opacity: value,
          child: Transform.translate(
            offset: Offset(0, 14 * (1 - value)),
            child: widgetChild,
          ),
        );
      },
      child: child,
    );
  }
}

class _TactileScale extends StatefulWidget {
  final Widget child;
  const _TactileScale({required this.child});

  @override
  State<_TactileScale> createState() => _TactileScaleState();
}

class _TactileScaleState extends State<_TactileScale> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => setState(() => _pressed = true),
      onPointerUp: (_) => setState(() => _pressed = false),
      onPointerCancel: (_) => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed ? 0.96 : 1.0,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

class _LivePulseDot extends StatefulWidget {
  final Color color;
  const _LivePulseDot({required this.color});

  @override
  State<_LivePulseDot> createState() => _LivePulseDotState();
}

class _LivePulseDotState extends State<_LivePulseDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        return Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: widget.color.withValues(alpha: 0.45 + (_ctrl.value * 0.55)),
          ),
        );
      },
    );
  }
}