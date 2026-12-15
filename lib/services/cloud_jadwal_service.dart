import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/jadwal.dart';
import 'auth_session.dart';

class CloudJadwal {
  final String docId;
  final String namaMatkul;
  final String dosen;
  final String hari;
  final String jamMulai;
  final String ruangan;
  final bool liburMingguIni;
  final bool sedangReschedule;
  final DateTime? updatedAt;

  const CloudJadwal({
    required this.docId,
    required this.namaMatkul,
    required this.dosen,
    required this.hari,
    required this.jamMulai,
    required this.ruangan,
    this.liburMingguIni = false,
    this.sedangReschedule = false,
    this.updatedAt,
  });

  factory CloudJadwal.fromFirestore(
    DocumentSnapshot doc, {
    required bool isAdmin,
  }) {
    final raw = doc.data();
    final data = raw is Map ? raw : {};
    final now = DateTime.now();

    final Timestamp? batasTs = data['berlakuSampai'] as Timestamp?;
    final Timestamp? updatedTs = data['updatedAt'] as Timestamp?;
    final bool masihBerlaku =
        batasTs != null && now.isBefore(batasTs.toDate());

    final bool adaPerubahan =
        (data['adaPerubahanMingguIni'] == true) && masihBerlaku;
    final bool isLibur = (data['liburMingguIni'] == true) && masihBerlaku;

    if (batasTs != null && !masihBerlaku && isAdmin) {
      doc.reference.update({
        'adaPerubahanMingguIni': false,
        'liburMingguIni': false,
        'berlakuSampai': null,
      });
    }

    return CloudJadwal(
      docId: doc.id,
      namaMatkul: (data['namaMatkul'] ?? '').toString(),
      dosen: (data['dosen'] ?? '-').toString(),
      hari: (adaPerubahan
              ? (data['hariSementara'] ?? data['hariAsli'] ?? 'Senin')
              : (data['hariAsli'] ?? 'Senin'))
          .toString(),
      jamMulai: (adaPerubahan
              ? (data['jamMulaiSementara'] ?? data['jamMulaiAsli'] ?? '08:00')
              : (data['jamMulaiAsli'] ?? '08:00'))
          .toString(),
      ruangan: (adaPerubahan
              ? (data['ruanganSementara'] ?? data['ruanganAsli'] ?? '-')
              : (data['ruanganAsli'] ?? '-'))
          .toString(),
      liburMingguIni: isLibur,
      sedangReschedule: adaPerubahan,
      updatedAt: updatedTs?.toDate(),
    );
  }
}

class CloudJadwalService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;

  static DateTime akhirMingguIni() {
    final now = DateTime.now();
    final sisaHariKeMinggu = 7 - now.weekday;
    return DateTime(
      now.year,
      now.month,
      now.day + sisaHariKeMinggu,
      23,
      59,
      59,
    );
  }

  static String _idMatkul(String namaMatkul) {
    return namaMatkul
        .toLowerCase()
        .trim()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_');
  }

  static CollectionReference _koleksiJadwal(String kodeKelas) {
    return _db.collection('kelas').doc(kodeKelas).collection('jadwal');
  }

  static Stream<List<CloudJadwal>> streamJadwalKelas(UserProfile user) {
    return _koleksiJadwal(user.kodeKelas).snapshots().map((snapshot) {
      return snapshot.docs
          .map((doc) => CloudJadwal.fromFirestore(doc, isAdmin: user.isAdmin))
          .toList();
    });
  }

  static List<Jadwal> gabungkanDenganLokal(
    List<CloudJadwal> daftarCloud,
    List<Jadwal> daftarLokal,
  ) {
    return daftarLokal.map((lokal) {
      final cocok = daftarCloud.where((c) =>
          c.namaMatkul.toLowerCase().trim() ==
          lokal.namaMatkul.toLowerCase().trim());

      if (cocok.isEmpty) {
        return lokal;
      }

      final cloud = cocok.first;
      return Jadwal(
        id: lokal.id,
        cloudId: cloud.docId,
        namaMatkul: lokal.namaMatkul,
        dosen: cloud.dosen != '-' ? cloud.dosen : lokal.dosen,
        hari: cloud.sedangReschedule ? cloud.hari : lokal.hari,
        jamMulai: cloud.sedangReschedule ? cloud.jamMulai : lokal.jamMulai,
        ruangan: cloud.sedangReschedule ? cloud.ruangan : lokal.ruangan,
        pengingatMenit: lokal.pengingatMenit,
        isRescheduled: cloud.sedangReschedule,
        liburMingguIni: cloud.liburMingguIni,
        hadir: lokal.hadir,
        izin: lokal.izin,
        sakit: lokal.sakit,
        alpha: lokal.alpha,
        lastAbsenDate: lokal.lastAbsenDate,
        lastAbsenStatus: lokal.lastAbsenStatus,
      );
    }).toList();
  }

  static Future<void> rescheduleMingguIni({
    required String kodeKelas,
    String? docId,
    required Jadwal jadwalAsli,
    required String hariBaru,
    required String jamMulaiBaru,
    required String ruanganBaru,
  }) async {
    final targetId = docId ?? _idMatkul(jadwalAsli.namaMatkul);
    await _koleksiJadwal(kodeKelas).doc(targetId).set({
      'namaMatkul': jadwalAsli.namaMatkul,
      'dosen': jadwalAsli.dosen,
      'hariAsli': jadwalAsli.hari,
      'jamMulaiAsli': jadwalAsli.jamMulai,
      'ruanganAsli': jadwalAsli.ruangan,
      'adaPerubahanMingguIni': true,
      'liburMingguIni': false,
      'hariSementara': hariBaru,
      'jamMulaiSementara': jamMulaiBaru,
      'ruanganSementara': ruanganBaru,
      'berlakuSampai': Timestamp.fromDate(akhirMingguIni()),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  static Future<void> setLiburMingguIni({
    required String kodeKelas,
    String? docId,
    required Jadwal jadwalAsli,
    required bool libur,
  }) async {
    final targetId = docId ?? _idMatkul(jadwalAsli.namaMatkul);
    await _koleksiJadwal(kodeKelas).doc(targetId).set({
      'namaMatkul': jadwalAsli.namaMatkul,
      'dosen': jadwalAsli.dosen,
      'hariAsli': jadwalAsli.hari,
      'jamMulaiAsli': jadwalAsli.jamMulai,
      'ruanganAsli': jadwalAsli.ruangan,
      'liburMingguIni': libur,
      'berlakuSampai': libur ? Timestamp.fromDate(akhirMingguIni()) : null,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  static Future<void> hapusJadwal({
    required String kodeKelas,
    required String docId,
  }) async {
    await _koleksiJadwal(kodeKelas).doc(docId).delete();
  }
}