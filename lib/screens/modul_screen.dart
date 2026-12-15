import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/jadwal.dart';
import '../services/alarm_service.dart';
import '../services/auth_session.dart';
import '../services/modul_service.dart';
import '../services/tugas_service.dart';

class ModulScreen extends StatefulWidget {
  final UserProfile? user;
  final List<Jadwal> daftarJadwal;
  final String? matkulAwal;

  const ModulScreen({
    super.key,
    required this.user,
    required this.daftarJadwal,
    this.matkulAwal,
  });

  @override
  State<ModulScreen> createState() => _ModulScreenState();
}

class _ModulScreenState extends State<ModulScreen> {
  late String _filterMatkul;
  int _tabIndex = 0; // 0 = Materi Kuliah, 1 = Tugas & Alarm H-1
  Set<String> _tugasSelesaiIds = <String>{};

  bool get _isAdmin => widget.user?.isAdmin ?? false;
  String get _kodeKelas => widget.user?.kodeKelas ?? '';
  bool get _modeSatuMatkul =>
      widget.matkulAwal != null && widget.matkulAwal!.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    _filterMatkul = _modeSatuMatkul ? widget.matkulAwal!.trim() : 'Semua';
    _muatStatusSelesai();
  }

  Future<void> _muatStatusSelesai() async {
    final ids = await TugasService.getDaftarSelesai();
    if (mounted) {
      setState(() => _tugasSelesaiIds = ids);
    }
  }

  Future<void> _toggleSelesaiTugas(TugasKuliah t, bool selesai) async {
    await TugasService.setStatusSelesai(t.docId, selesai);
    if (selesai) {
      await AlarmService.instance.batalkanAlarm(t.alarmId);
    } else {
      await AlarmService.instance.jadwalkanAlarmTugasH1(t);
    }
    await _muatStatusSelesai();
  }

  Future<void> _bukaLinkModul(String urlStr) async {
    final uri = Uri.tryParse(urlStr);
    if (uri == null || urlStr.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tautan modul tidak valid.')),
      );
      return;
    }

    final berhasil = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!berhasil && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Gagal membuka file/tautan modul.'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  String _formatTanggalDeadline(DateTime dt) {
    const namaHari = ['', 'Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'];
    const namaBulan = [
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
    final jam = dt.hour.toString().padLeft(2, '0');
    final menit = dt.minute.toString().padLeft(2, '0');
    return '${namaHari[dt.weekday]}, ${dt.day} ${namaBulan[dt.month]} • $jam:$menit WIB';
  }

  ({String label, Color bg, Color fg}) _badgeDeadline(
      DateTime deadline, bool selesai) {
    if (selesai) {
      return (
        label: 'Selesai',
        bg: Colors.green.shade100,
        fg: Colors.green.shade800,
      );
    }
    final selisih = deadline.difference(DateTime.now());
    if (selisih.isNegative) {
      return (
        label: 'Lewat Deadline',
        bg: Colors.red.shade100,
        fg: Colors.red.shade800,
      );
    }
    if (selisih.inHours < 24) {
      final jamSisa = selisih.inHours;
      return (
        label: jamSisa <= 1 ? 'Kurang 1 Jam!' : 'Hari Ini ($jamSisa jam lagi)',
        bg: Colors.deepOrange.shade100,
        fg: Colors.deepOrange.shade900,
      );
    }
    final hariSisa = (selisih.inHours / 24).ceil();
    return (
      label: hariSisa == 1 ? 'Besok (Alarm H-1)' : '$hariSisa Hari Lagi',
      bg: Colors.amber.shade100,
      fg: Colors.amber.shade900,
    );
  }

  void _tampilkanDialogUploadModul() {
    final daftarNamaMatkul = widget.daftarJadwal
        .map((j) => j.namaMatkul)
        .toSet()
        .toList();

    String matkulTerpilih = _modeSatuMatkul
        ? widget.matkulAwal!.trim()
        : (daftarNamaMatkul.isNotEmpty ? daftarNamaMatkul.first : '');
    final matkulManualCtrl = TextEditingController(text: matkulTerpilih);
    final judulCtrl = TextEditingController();
    final pertemuanCtrl = TextEditingController(text: 'Pertemuan 1');
    final linkCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();

    bool modeUploadFile = true;
    File? fileTerpilih;
    String namaFileTerpilih = '';
    bool sedangUpload = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setStateDialog) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: const Text(
            'Upload Modul Kuliah',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_modeSatuMatkul)
                    TextFormField(
                      controller: matkulManualCtrl,
                      readOnly: true,
                      decoration: const InputDecoration(
                        labelText: 'Mata Kuliah',
                        border: OutlineInputBorder(),
                        filled: true,
                      ),
                    )
                  else if (daftarNamaMatkul.isNotEmpty)
                    DropdownButtonFormField<String>(
                      initialValue: matkulTerpilih,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Mata Kuliah',
                        border: OutlineInputBorder(),
                      ),
                      items: daftarNamaMatkul
                          .map((m) => DropdownMenuItem(
                                value: m,
                                child: Text(m, overflow: TextOverflow.ellipsis),
                              ))
                          .toList(),
                      onChanged: sedangUpload
                          ? null
                          : (val) {
                              if (val != null) {
                                matkulTerpilih = val;
                                matkulManualCtrl.text = val;
                              }
                            },
                    )
                  else
                    TextFormField(
                      controller: matkulManualCtrl,
                      enabled: !sedangUpload,
                      decoration: const InputDecoration(
                        labelText: 'Nama Mata Kuliah',
                        border: OutlineInputBorder(),
                      ),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'Wajib diisi'
                          : null,
                    ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: pertemuanCtrl,
                    enabled: !sedangUpload,
                    decoration: const InputDecoration(
                      labelText: 'Pertemuan / Bab',
                      hintText: 'Contoh: Pertemuan 4',
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: judulCtrl,
                    enabled: !sedangUpload,
                    decoration: const InputDecoration(
                      labelText: 'Judul Modul / Materi',
                      hintText: 'Contoh: Slide Pointer & Struct',
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null,
                  ),
                  const SizedBox(height: 14),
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
                            onTap: sedangUpload
                                ? null
                                : () => setStateDialog(
                                    () => modeUploadFile = true),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              decoration: BoxDecoration(
                                color: modeUploadFile
                                    ? const Color(0xFF1E3A8A)
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                'Upload File',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: modeUploadFile
                                      ? Colors.white
                                      : const Color(0xFF475569),
                                ),
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: GestureDetector(
                            onTap: sedangUpload
                                ? null
                                : () => setStateDialog(
                                    () => modeUploadFile = false),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              decoration: BoxDecoration(
                                color: !modeUploadFile
                                    ? const Color(0xFF1E3A8A)
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                'Tautan / Link',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: !modeUploadFile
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
                  const SizedBox(height: 12),
                  if (modeUploadFile) ...[
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                            vertical: 14, horizontal: 12),
                        side: const BorderSide(color: Color(0xFF1E3A8A)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      icon: const Icon(Icons.attach_file_rounded,
                          color: Color(0xFF1E3A8A)),
                      label: Text(
                        namaFileTerpilih.isEmpty
                            ? 'Pilih File (PDF, PPT, Word, Gambar)'
                            : namaFileTerpilih,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF1E3A8A),
                        ),
                      ),
                      onPressed: sedangUpload
                          ? null
                          : () async {
                              final res = await FilePicker.platform.pickFiles(
                                type: FileType.custom,
                                allowedExtensions: [
                                  'pdf',
                                  'doc',
                                  'docx',
                                  'ppt',
                                  'pptx',
                                  'xls',
                                  'xlsx',
                                  'zip',
                                  'rar',
                                  'jpg',
                                  'jpeg',
                                  'png',
                                ],
                              );
                              if (res != null &&
                                  res.files.single.path != null) {
                                setStateDialog(() {
                                  fileTerpilih = File(res.files.single.path!);
                                  namaFileTerpilih = res.files.single.name;
                                  if (judulCtrl.text.trim().isEmpty) {
                                    judulCtrl.text = namaFileTerpilih;
                                  }
                                });
                              }
                            },
                    ),
                  ] else ...[
                    TextFormField(
                      controller: linkCtrl,
                      enabled: !sedangUpload,
                      keyboardType: TextInputType.url,
                      decoration: const InputDecoration(
                        labelText: 'Link File (Google Drive / URL)',
                        hintText: 'https://drive.google.com/...',
                        border: OutlineInputBorder(),
                      ),
                      validator: (v) {
                        if (modeUploadFile) return null;
                        if (v == null || v.trim().isEmpty) {
                          return 'Masukkan tautan file modul';
                        }
                        return null;
                      },
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: sedangUpload ? null : () => Navigator.pop(ctx),
              child: const Text('Batal'),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1E3A8A),
                foregroundColor: Colors.white,
              ),
              icon: sedangUpload
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.cloud_upload_rounded, size: 18),
              label: Text(
                sedangUpload ? 'Mengunggah...' : 'Bagikan ke Kelas',
              ),
              onPressed: sedangUpload
                  ? null
                  : () async {
                      if (!formKey.currentState!.validate()) return;

                      if (modeUploadFile && fileTerpilih == null) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content:
                                Text('Pilih file terlebih dahulu dari HP kamu.'),
                            backgroundColor: Colors.orange,
                          ),
                        );
                        return;
                      }

                      setStateDialog(() => sedangUpload = true);

                      try {
                        String urlFinal = linkCtrl.text.trim();

                        if (modeUploadFile && fileTerpilih != null) {
                          final namaAman = namaFileTerpilih
                              .replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
                          final ref = FirebaseStorage.instance.ref().child(
                              'modul/$_kodeKelas/${DateTime.now().millisecondsSinceEpoch}_$namaAman');
                          final taskSnap = await ref.putFile(fileTerpilih!);
                          urlFinal = await taskSnap.ref.getDownloadURL();
                        }

                        await ModulService.tambahModul(
                          kodeKelas: _kodeKelas,
                          judul: judulCtrl.text.trim(),
                          namaMatkul: matkulManualCtrl.text.trim(),
                          pertemuan: pertemuanCtrl.text.trim(),
                          linkUrl: urlFinal,
                          uploadedBy: widget.user?.nama ?? 'Admin',
                        );

                        if (ctx.mounted) Navigator.pop(ctx);
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                  'Modul berhasil dibagikan ke mata kuliah ini!'),
                              backgroundColor: Color(0xFF1E3A8A),
                            ),
                          );
                        }
                      } catch (e) {
                        setStateDialog(() => sedangUpload = false);
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Gagal mengunggah modul: $e'),
                              backgroundColor: Colors.red,
                            ),
                          );
                        }
                      }
                    },
            ),
          ],
        ),
      ),
    );
  }

  void _tampilkanDialogTambahTugas() {
    final daftarNamaMatkul = widget.daftarJadwal
        .map((j) => j.namaMatkul)
        .toSet()
        .toList();

    String matkulTerpilih = _modeSatuMatkul
        ? widget.matkulAwal!.trim()
        : (daftarNamaMatkul.isNotEmpty ? daftarNamaMatkul.first : '');
    final matkulManualCtrl = TextEditingController(text: matkulTerpilih);
    final judulCtrl = TextEditingController();
    final deskripsiCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();

    DateTime tanggalPilihan = DateTime.now().add(const Duration(days: 2));
    TimeOfDay jamPilihan = const TimeOfDay(hour: 23, minute: 59);
    bool sedangSimpan = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setStateDlg) {
          final deadlineGabungan = DateTime(
            tanggalPilihan.year,
            tanggalPilihan.month,
            tanggalPilihan.day,
            jamPilihan.hour,
            jamPilihan.minute,
          );

          return AlertDialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            title: const Text(
              'Tambah Tugas Kuliah',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            content: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_modeSatuMatkul)
                      TextFormField(
                        controller: matkulManualCtrl,
                        readOnly: true,
                        decoration: const InputDecoration(
                          labelText: 'Mata Kuliah',
                          border: OutlineInputBorder(),
                          filled: true,
                        ),
                      )
                    else if (daftarNamaMatkul.isNotEmpty)
                      DropdownButtonFormField<String>(
                        initialValue: matkulTerpilih,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Mata Kuliah',
                          border: OutlineInputBorder(),
                        ),
                        items: daftarNamaMatkul
                            .map((m) => DropdownMenuItem(
                                  value: m,
                                  child: Text(m, overflow: TextOverflow.ellipsis),
                                ))
                            .toList(),
                        onChanged: sedangSimpan
                            ? null
                            : (val) {
                                if (val != null) {
                                  matkulTerpilih = val;
                                  matkulManualCtrl.text = val;
                                }
                              },
                      )
                    else
                      TextFormField(
                        controller: matkulManualCtrl,
                        enabled: !sedangSimpan,
                        decoration: const InputDecoration(
                          labelText: 'Nama Mata Kuliah',
                          border: OutlineInputBorder(),
                        ),
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'Wajib diisi'
                            : null,
                      ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: judulCtrl,
                      enabled: !sedangSimpan,
                      decoration: const InputDecoration(
                        labelText: 'Judul Tugas',
                        hintText: 'Contoh: Laporan Praktikum Modul 3',
                        border: OutlineInputBorder(),
                      ),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'Wajib diisi'
                          : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: deskripsiCtrl,
                      enabled: !sedangSimpan,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Catatan / Ketentuan (Opsional)',
                        hintText: 'Contoh: Kumpul PDF via SIMKULIAH',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'Batas Pengumpulan (Alarm Otomatis H-1)',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF475569),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            icon: const Icon(Icons.calendar_today_rounded,
                                size: 16),
                            label: Text(
                              '${tanggalPilihan.day}/${tanggalPilihan.month}/${tanggalPilihan.year}',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            onPressed: sedangSimpan
                                ? null
                                : () async {
                                    final picked = await showDatePicker(
                                      context: context,
                                      initialDate: tanggalPilihan,
                                      firstDate: DateTime.now(),
                                      lastDate: DateTime.now()
                                          .add(const Duration(days: 365)),
                                    );
                                    if (picked != null) {
                                      setStateDlg(
                                          () => tanggalPilihan = picked);
                                    }
                                  },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            icon: const Icon(Icons.access_time_rounded,
                                size: 16),
                            label: Text(
                              '${jamPilihan.hour.toString().padLeft(2, '0')}:${jamPilihan.minute.toString().padLeft(2, '0')}',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            onPressed: sedangSimpan
                                ? null
                                : () async {
                                    final picked = await showTimePicker(
                                      context: context,
                                      initialTime: jamPilihan,
                                    );
                                    if (picked != null) {
                                      setStateDlg(() => jamPilihan = picked);
                                    }
                                  },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Deadline: ${_formatTanggalDeadline(deadlineGabungan)}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: Color(0xFFB45309),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: sedangSimpan ? null : () => Navigator.pop(ctx),
                child: const Text('Batal'),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF1E3A8A),
                  foregroundColor: Colors.white,
                ),
                icon: const Icon(Icons.alarm_add_rounded, size: 18),
                label: Text(sedangSimpan ? 'Menyimpan...' : 'Simpan Tugas'),
                onPressed: sedangSimpan
                    ? null
                    : () async {
                        if (!formKey.currentState!.validate()) return;
                        setStateDlg(() => sedangSimpan = true);
                        try {
                          await TugasService.tambahTugas(
                            kodeKelas: _kodeKelas,
                            namaMatkul: matkulManualCtrl.text,
                            judul: judulCtrl.text,
                            deskripsi: deskripsiCtrl.text,
                            deadline: deadlineGabungan,
                            createdBy: widget.user?.nama ?? 'Admin',
                          );
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                    'Tugas ditambahkan & alarm H-1 otomatis aktif untuk satu kelas!'),
                                backgroundColor: Color(0xFF1E3A8A),
                              ),
                            );
                          }
                        } catch (e) {
                          setStateDlg(() => sedangSimpan = false);
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Gagal menyimpan tugas: $e'),
                                backgroundColor: Colors.red,
                              ),
                            );
                          }
                        }
                      },
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final opsiMatkul = <String>[
      'Semua',
      ...widget.daftarJadwal.map((j) => j.namaMatkul).toSet(),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _modeSatuMatkul
              ? widget.matkulAwal!
              : 'Modul & Tugas • $_kodeKelas',
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17.5),
        ),
      ),
      floatingActionButton: _isAdmin
          ? FloatingActionButton.extended(
              backgroundColor: const Color(0xFF1E3A8A),
              foregroundColor: Colors.white,
              icon: Icon(_tabIndex == 0
                  ? Icons.upload_file_rounded
                  : Icons.assignment_add),
              label: Text(
                _tabIndex == 0 ? 'Upload Modul' : 'Tambah Tugas',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              onPressed: _tabIndex == 0
                  ? _tampilkanDialogUploadModul
                  : _tampilkanDialogTambahTugas,
            )
          : null,
      body: Column(
        children: [
          Container(
            color: const Color(0xFF172554),
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() => _tabIndex = 0),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        decoration: BoxDecoration(
                          color: _tabIndex == 0
                              ? const Color(0xFFF59E0B)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: Text(
                          'Materi Kuliah',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: _tabIndex == 0
                                ? const Color(0xFF0F172A)
                                : Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() => _tabIndex = 1),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        decoration: BoxDecoration(
                          color: _tabIndex == 1
                              ? const Color(0xFFF59E0B)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: Text(
                          'Tugas & Alarm H-1',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: _tabIndex == 1
                                ? const Color(0xFF0F172A)
                                : Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (!_modeSatuMatkul && opsiMatkul.length > 1)
            Container(
              color: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: opsiMatkul.map((mk) {
                    final aktif = _filterMatkul == mk;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: GestureDetector(
                        onTap: () => setState(() => _filterMatkul = mk),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 7),
                          decoration: BoxDecoration(
                            color: aktif
                                ? const Color(0xFF1E3A8A)
                                : const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            mk,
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
            child: _kodeKelas.isEmpty
                ? const Center(child: Text('Kode kelas belum diatur.'))
                : (_tabIndex == 0
                    ? _buildDaftarMateri()
                    : _buildDaftarTugas()),
          ),
        ],
      ),
    );
  }

  Widget _buildDaftarMateri() {
    return StreamBuilder<List<ModulKuliah>>(
      stream: ModulService.streamModulKelas(_kodeKelas),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
            child: CircularProgressIndicator(color: Color(0xFF1E3A8A)),
          );
        }

        final semuaModul = snapshot.data ?? [];
        final tersaring = _filterMatkul == 'Semua'
            ? semuaModul
            : semuaModul
                .where((m) =>
                    m.namaMatkul.toLowerCase().trim() ==
                    _filterMatkul.toLowerCase().trim())
                .toList();

        if (tersaring.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.menu_book_rounded,
                      size: 48, color: Color(0xFF94A3B8)),
                  const SizedBox(height: 10),
                  const Text(
                    'Belum Ada Modul di Matkul Ini',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _isAdmin
                        ? 'Tekan tombol "Upload Modul" di pojok kanan bawah untuk unggah file atau link materi.'
                        : 'Modul yang diunggah oleh Owner/Admin untuk mata kuliah ini akan otomatis muncul di sini.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 13,
                      color: Color(0xFF64748B),
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        return ListView.builder(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 84),
          itemCount: tersaring.length,
          itemBuilder: (_, idx) {
            final m = tersaring[idx];
            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1E3A8A).withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          m.pertemuan,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF1E3A8A),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          m.namaMatkul,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF64748B),
                          ),
                        ),
                      ),
                      if (_isAdmin)
                        IconButton(
                          tooltip: 'Hapus Modul',
                          icon: const Icon(Icons.delete_outline_rounded,
                              color: Colors.red, size: 20),
                          onPressed: () => ModulService.hapusModul(
                            kodeKelas: _kodeKelas,
                            docId: m.docId,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    m.judul,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Diunggah oleh ${m.uploadedBy}',
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: Color(0xFF64748B),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF1E3A8A),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: const Icon(Icons.open_in_new_rounded, size: 18),
                      label: const Text(
                        'Buka / Unduh Modul',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      onPressed: () => _bukaLinkModul(m.linkUrl),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildDaftarTugas() {
    return StreamBuilder<List<TugasKuliah>>(
      stream: TugasService.streamTugasKelas(_kodeKelas),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
            child: CircularProgressIndicator(color: Color(0xFF1E3A8A)),
          );
        }

        final semuaTugas = snapshot.data ?? [];
        final tersaring = _filterMatkul == 'Semua'
            ? semuaTugas
            : semuaTugas
                .where((t) =>
                    t.namaMatkul.toLowerCase().trim() ==
                    _filterMatkul.toLowerCase().trim())
                .toList();

        if (tersaring.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.task_alt_rounded,
                      size: 48, color: Color(0xFF94A3B8)),
                  const SizedBox(height: 10),
                  const Text(
                    'Belum Ada Tugas Kuliah',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _isAdmin
                        ? 'Tekan "Tambah Tugas" di pojok kanan bawah untuk mencatat deadline dan mengaktifkan alarm H-1 satu kelas.'
                        : 'Tugas kuliah yang dicatat oleh Owner/Admin akan otomatis muncul di sini lengkap dengan alarm H-1.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 13,
                      color: Color(0xFF64748B),
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        return ListView.builder(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 84),
          itemCount: tersaring.length,
          itemBuilder: (_, idx) {
            final t = tersaring[idx];
            final selesai = _tugasSelesaiIds.contains(t.docId);
            final badge = _badgeDeadline(t.deadline, selesai);

            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: selesai ? const Color(0xFFF8FAFC) : Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: selesai
                      ? Colors.green.shade200
                      : const Color(0xFFE2E8F0),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: badge.bg,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          badge.label,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: badge.fg,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          t.namaMatkul,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF64748B),
                          ),
                        ),
                      ),
                      if (_isAdmin)
                        IconButton(
                          tooltip: 'Hapus Tugas',
                          icon: const Icon(Icons.delete_outline_rounded,
                              color: Colors.red, size: 20),
                          onPressed: () async {
                            await AlarmService.instance
                                .batalkanAlarm(t.alarmId);
                            await TugasService.hapusTugas(
                              kodeKelas: _kodeKelas,
                              docId: t.docId,
                            );
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    t.judul,
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                      color: selesai
                          ? const Color(0xFF64748B)
                          : const Color(0xFF0F172A),
                      decoration: selesai ? TextDecoration.lineThrough : null,
                    ),
                  ),
                  if (t.deskripsi.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      t.deskripsi,
                      style: const TextStyle(
                        fontSize: 13,
                        color: Color(0xFF475569),
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Icon(Icons.event_available_rounded,
                          size: 14, color: Color(0xFF1E3A8A)),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          'Batas kumpul: ${_formatTanggalDeadline(t.deadline)}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF1E3A8A),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: selesai
                            ? Colors.green.shade800
                            : const Color(0xFF1E3A8A),
                        backgroundColor: selesai
                            ? Colors.green.shade50
                            : const Color(0xFFF8FAFC),
                        side: BorderSide(
                          color: selesai
                              ? Colors.green.shade400
                              : const Color(0xFFCBD5E1),
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(11),
                        ),
                      ),
                      icon: Icon(
                        selesai
                            ? Icons.check_circle_rounded
                            : Icons.radio_button_unchecked_rounded,
                        size: 18,
                      ),
                      label: Text(
                        selesai
                            ? 'Sudah Dikumpulkan (Alarm Dimatikan)'
                            : 'Tandai Sudah Kumpul',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      onPressed: () => _toggleSelesaiTugas(t, !selesai),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}