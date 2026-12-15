import 'package:cloud_firestore/cloud_firestore.dart';

class ModulKuliah {
  final String docId;
  final String judul;
  final String namaMatkul;
  final String pertemuan;
  final String linkUrl;
  final String uploadedBy;

  const ModulKuliah({
    required this.docId,
    required this.judul,
    required this.namaMatkul,
    required this.pertemuan,
    required this.linkUrl,
    required this.uploadedBy,
  });

  factory ModulKuliah.fromFirestore(DocumentSnapshot doc) {
    final raw = doc.data();
    final data = raw is Map ? raw : {};
    return ModulKuliah(
      docId: doc.id,
      judul: (data['judul'] ?? 'Modul Tanpa Judul').toString(),
      namaMatkul: (data['namaMatkul'] ?? 'Umum').toString(),
      pertemuan: (data['pertemuan'] ?? '-').toString(),
      linkUrl: (data['linkUrl'] ?? '').toString(),
      uploadedBy: (data['uploadedBy'] ?? 'Admin').toString(),
    );
  }
}

class ModulService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;

  static CollectionReference _koleksiModul(String kodeKelas) {
    return _db.collection('kelas').doc(kodeKelas).collection('modul');
  }

  static Stream<List<ModulKuliah>> streamModulKelas(String kodeKelas) {
    return _koleksiModul(kodeKelas)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snap) =>
            snap.docs.map((doc) => ModulKuliah.fromFirestore(doc)).toList());
  }

  static Future<void> tambahModul({
    required String kodeKelas,
    required String judul,
    required String namaMatkul,
    required String pertemuan,
    required String linkUrl,
    required String uploadedBy,
  }) async {
    String urlBersih = linkUrl.trim();
    if (urlBersih.isNotEmpty &&
        !urlBersih.startsWith('http://') &&
        !urlBersih.startsWith('https://')) {
      urlBersih = 'https://$urlBersih';
    }

    await _koleksiModul(kodeKelas).add({
      'judul': judul.trim(),
      'namaMatkul': namaMatkul.trim(),
      'pertemuan': pertemuan.trim(),
      'linkUrl': urlBersih,
      'uploadedBy': uploadedBy.trim(),
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  static Future<void> hapusModul({
    required String kodeKelas,
    required String docId,
  }) async {
    await _koleksiModul(kodeKelas).doc(docId).delete();
  }
}