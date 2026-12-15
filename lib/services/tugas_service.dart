import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class TugasKuliah {
  final String docId;
  final String namaMatkul;
  final String judul;
  final String deskripsi;
  final DateTime deadline;
  final String createdBy;
  final DateTime? createdAt;

  const TugasKuliah({
    required this.docId,
    required this.namaMatkul,
    required this.judul,
    required this.deskripsi,
    required this.deadline,
    required this.createdBy,
    this.createdAt,
  });

  int get alarmId => 200000 + (docId.hashCode.abs() % 700000);

  factory TugasKuliah.fromFirestore(DocumentSnapshot doc) {
    final raw = doc.data();
    final data = raw is Map ? raw : {};
    final Timestamp? deadlineTs = data['deadline'] as Timestamp?;
    final Timestamp? createdTs = data['createdAt'] as Timestamp?;

    return TugasKuliah(
      docId: doc.id,
      namaMatkul: (data['namaMatkul'] ?? '').toString(),
      judul: (data['judul'] ?? '').toString(),
      deskripsi: (data['deskripsi'] ?? '').toString(),
      deadline: deadlineTs?.toDate() ?? DateTime.now(),
      createdBy: (data['createdBy'] ?? 'Admin').toString(),
      createdAt: createdTs?.toDate(),
    );
  }
}

class TugasService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;
  static const _storage = FlutterSecureStorage();
  static const _kSelesaiKey = 'sa_tugas_selesai_v1';

  static CollectionReference _koleksiTugas(String kodeKelas) {
    return _db.collection('kelas').doc(kodeKelas).collection('tugas');
  }

  static Stream<List<TugasKuliah>> streamTugasKelas(String kodeKelas) {
    return _koleksiTugas(kodeKelas)
        .orderBy('deadline')
        .snapshots()
        .map((snap) => snap.docs.map(TugasKuliah.fromFirestore).toList());
  }

  static Future<void> tambahTugas({
    required String kodeKelas,
    required String namaMatkul,
    required String judul,
    required String deskripsi,
    required DateTime deadline,
    required String createdBy,
  }) async {
    await _koleksiTugas(kodeKelas).add({
      'namaMatkul': namaMatkul.trim(),
      'judul': judul.trim(),
      'deskripsi': deskripsi.trim(),
      'deadline': Timestamp.fromDate(deadline),
      'createdBy': createdBy.trim(),
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  static Future<void> hapusTugas({
    required String kodeKelas,
    required String docId,
  }) async {
    await _koleksiTugas(kodeKelas).doc(docId).delete();
  }

  static Future<Set<String>> getDaftarSelesai() async {
    final raw = await _storage.read(key: _kSelesaiKey);
    if (raw == null || raw.isEmpty) return <String>{};
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list.map((e) => e.toString()).toSet();
    } catch (_) {
      return <String>{};
    }
  }

  static Future<void> setStatusSelesai(String docId, bool selesai) async {
    final setSaatIni = await getDaftarSelesai();
    if (selesai) {
      setSaatIni.add(docId);
    } else {
      setSaatIni.remove(docId);
    }
    await _storage.write(
      key: _kSelesaiKey,
      value: jsonEncode(setSaatIni.toList()),
    );
  }
}