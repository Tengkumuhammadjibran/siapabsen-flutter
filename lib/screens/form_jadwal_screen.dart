import 'package:flutter/material.dart';
import '../models/jadwal.dart';
import '../services/db_helper.dart';
import '../services/alarm_service.dart';

class FormJadwalScreen extends StatefulWidget {
  final Jadwal? jadwal;
  final bool isQuickReschedule;

  const FormJadwalScreen({
    super.key,
    this.jadwal,
    this.isQuickReschedule = false,
  });

  @override
  State<FormJadwalScreen> createState() => _FormJadwalScreenState();
}

class _FormJadwalScreenState extends State<FormJadwalScreen> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _matkulCtrl;
  late TextEditingController _dosenCtrl;
  late TextEditingController _ruangCtrl;
  String _selectedHari = 'Senin';
  TimeOfDay _selectedTime = const TimeOfDay(hour: 8, minute: 0);
  int _pengingatMenit = 10;

  final List<String> _daftarHari = [
    'Senin',
    'Selasa',
    'Rabu',
    'Kamis',
    'Jumat',
    'Sabtu'
  ];

  @override
  void initState() {
    super.initState();
    _matkulCtrl = TextEditingController(text: widget.jadwal?.namaMatkul ?? '');
    _dosenCtrl = TextEditingController(text: widget.jadwal?.dosen ?? '');
    _ruangCtrl = TextEditingController(text: widget.jadwal?.ruangan ?? '');
    if (widget.jadwal != null) {
      _selectedHari = widget.jadwal!.hari;
      _pengingatMenit = widget.jadwal!.pengingatMenit;
      final parts = widget.jadwal!.jamMulai.split(':');
      _selectedTime = TimeOfDay(
        hour: int.parse(parts[0]),
        minute: int.parse(parts[1]),
      );
    }
  }

  String _formatTime(TimeOfDay t) {
    final h = t.hour.toString().padLeft(2, '0');
    final m = t.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  Future<void> _simpan() async {
    if (!_formKey.currentState!.validate()) return;

    final data = Jadwal(
      id: widget.jadwal?.id,
      namaMatkul: _matkulCtrl.text.trim(),
      dosen: _dosenCtrl.text.trim(),
      hari: _selectedHari,
      jamMulai: _formatTime(_selectedTime),
      ruangan: _ruangCtrl.text.trim(),
      pengingatMenit: _pengingatMenit,
      isRescheduled: widget.isQuickReschedule
          ? true
          : (widget.jadwal?.isRescheduled ?? false),
      hadir: widget.jadwal?.hadir ?? 0,
      izin: widget.jadwal?.izin ?? 0,
      sakit: widget.jadwal?.sakit ?? 0,
      alpha: widget.jadwal?.alpha ?? 0,
    );

    if (widget.jadwal == null) {
      final idBaru = await DbHelper.instance.insertJadwal(data);
      final jadwalDenganId = Jadwal.fromMap({...data.toMap(), 'id': idBaru});
      await AlarmService.instance.jadwalkanAlarmMatkul(jadwalDenganId);
    } else {
      await DbHelper.instance.updateJadwal(data);
      await AlarmService.instance.jadwalkanAlarmMatkul(data);
    }

    if (!mounted) return;
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isQuickReschedule
            ? 'Reschedule Cepat'
            : (widget.jadwal == null ? 'Tambah Jadwal Kuliah' : 'Edit Jadwal')),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (widget.isQuickReschedule)
              Container(
                padding: const EdgeInsets.all(12),
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: Colors.amber.shade100,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.info_outline, color: Colors.amber),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Perubahan hari, jam, atau ruangan akan otomatis memperbarui alarm pengingat absen.',
                        style: TextStyle(fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),
            TextFormField(
              controller: _matkulCtrl,
              decoration: const InputDecoration(
                labelText: 'Nama Mata Kuliah',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.book),
              ),
              validator: (v) => v!.isEmpty ? 'Wajib diisi' : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _dosenCtrl,
              decoration: const InputDecoration(
                labelText: 'Nama Dosen Pengampu',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.person),
              ),
              validator: (v) => v!.isEmpty ? 'Wajib diisi' : null,
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              initialValue: _selectedHari,
              decoration: const InputDecoration(
                labelText: 'Hari Kuliah',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.calendar_today),
              ),
              items: _daftarHari
                  .map((h) => DropdownMenuItem(value: h, child: Text(h)))
                  .toList(),
              onChanged: (val) => setState(() => _selectedHari = val!),
            ),
            const SizedBox(height: 14),
            InkWell(
              onTap: () async {
                final picked = await showTimePicker(
                  context: context,
                  initialTime: _selectedTime,
                );
                if (picked != null) setState(() => _selectedTime = picked);
              },
              child: InputDecorator(
                decoration: const InputDecoration(
                  labelText: 'Jam Mulai Kelas',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.access_time),
                ),
                child: Text(
                  _formatTime(_selectedTime),
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _ruangCtrl,
              decoration: const InputDecoration(
                labelText: 'Ruangan / Link Zoom',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.room),
              ),
              validator: (v) => v!.isEmpty ? 'Wajib diisi' : null,
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<int>(
              initialValue: _pengingatMenit,
              decoration: const InputDecoration(
                labelText: 'Alarm Pengingat Absen',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.alarm),
              ),
              items: const [
                DropdownMenuItem(value: 0, child: Text('Tepat saat kelas mulai')),
                DropdownMenuItem(value: 5, child: Text('5 menit sebelum kelas')),
                DropdownMenuItem(
                    value: 10, child: Text('10 menit sebelum kelas')),
                DropdownMenuItem(
                    value: 15, child: Text('15 menit sebelum kelas')),
                DropdownMenuItem(
                    value: 30, child: Text('30 menit sebelum kelas')),
              ],
              onChanged: (val) => setState(() => _pengingatMenit = val!),
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1E3A8A),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
              icon: const Icon(Icons.save),
              label: const Text('Simpan & Aktifkan Alarm',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              onPressed: _simpan,
            ),
          ],
        ),
      ),
    );
  }
}
