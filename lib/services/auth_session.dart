import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'db_helper.dart';

class UserProfile {
  final String nim;
  final String nama;
  final String email;
  final String kodeKelas;
  final String role;

  const UserProfile({
    required this.nim,
    required this.nama,
    this.email = '',
    required this.kodeKelas,
    required this.role,
  });

  bool get isOwner => role == 'owner';
  bool get isAdmin => role == 'admin' || role == 'owner';
}

class AuthSession {
  static const List<String> daftarNimOwner = [
    '250504135',
  ];

  static const List<String> daftarNimAdminBawaan = [];

  static const _storage = FlutterSecureStorage();
  static const _kNim = 'sa_user_nim';
  static const _kNama = 'sa_user_nama';
  static const _kEmail = 'sa_user_email';
  static const _kKelas = 'sa_user_kode_kelas';
  static const _kRole = 'sa_user_role';

  static const _kLastNim = 'sa_last_nim';
  static const _kLastNama = 'sa_last_nama';
  static const _kLastKelas = 'sa_last_kelas';

  static final FirebaseAuth _auth = FirebaseAuth.instance;
  static final FirebaseFirestore _db = FirebaseFirestore.instance;

  static CollectionReference _koleksiUsers() => _db.collection('users');

  static CollectionReference _koleksiAnggota(String kodeKelas) {
    return _db.collection('kelas').doc(kodeKelas).collection('anggota');
  }

  static bool isOwnerNim(String nim) {
    return daftarNimOwner.contains(nim.trim());
  }

  static String _tentukanRoleDariNim(String nim, String roleFirestore) {
    final cleanNim = nim.trim();
    if (daftarNimOwner.contains(cleanNim)) return 'owner';
    if (daftarNimAdminBawaan.contains(cleanNim)) return 'admin';
    if (roleFirestore == 'owner' || roleFirestore == 'admin') {
      return roleFirestore;
    }
    return 'anggota';
  }

  static String _emailDefaultDariNim(String nim) {
    return '${nim.trim()}@siapabsen.unsam.ac.id';
  }

  static Future<bool> isLoggedIn() async {
    final nim = await _storage.read(key: _kNim);
    final kelas = await _storage.read(key: _kKelas);
    return nim != null && nim.isNotEmpty && kelas != null && kelas.isNotEmpty;
  }

  static Future getLastLoginInfo() async {
    var nim = await _storage.read(key: _kLastNim) ?? '';
    final nama = await _storage.read(key: _kLastNama) ?? '';
    final kodeKelas = await _storage.read(key: _kLastKelas) ?? '';

    if (nim.isEmpty) {
      final cfg = await DbHelper.instance.getPortalConfig();
      nim = (cfg['nim'] ?? '').trim();
    }

    return {
      'nim': nim,
      'nama': nama,
      'kodeKelas': kodeKelas,
    };
  }

  static Future<UserProfile?> getUser() async {
    final nim = await _storage.read(key: _kNim);
    final nama = await _storage.read(key: _kNama);
    final email = await _storage.read(key: _kEmail);
    final kelas = await _storage.read(key: _kKelas);
    final role = await _storage.read(key: _kRole);

    if (nim == null || nim.isEmpty || kelas == null || kelas.isEmpty) {
      return null;
    }

    final roleValid = _tentukanRoleDariNim(nim, role ?? 'anggota');
    return UserProfile(
      nim: nim,
      nama: nama ?? 'Mahasiswa',
      email: email ?? '',
      kodeKelas: kelas,
      role: roleValid,
    );
  }

  static Future<void> _simpanKredensialPortal(
      String nim, String passwordPortal) async {
    final cfgLama = await DbHelper.instance.getPortalConfig();
    final urlPortal = (cfgLama['url'] ?? '').trim();
    await DbHelper.instance.savePortalConfig(
      urlPortal,
      nim.trim(),
      passwordPortal,
    );
  }

  static Future<void> daftarAkun({
    required String nama,
    required String nim,
    required String kodeKelas,
    required String passwordPortal,
  }) async {
    final cleanNama = nama.trim();
    final cleanNim = nim.trim();
    final cleanEmail = _emailDefaultDariNim(cleanNim);
    final cleanKelas = kodeKelas.trim().toUpperCase().replaceAll(' ', '');

    final cekNim = await _koleksiUsers().doc(cleanNim).get();
    if (cekNim.exists) {
      await loginDenganNimAtauEmail(
        nimAtauEmail: cleanNim,
        passwordPortal: passwordPortal,
      );
      return;
    }

    final anggotaSnap = await _koleksiAnggota(cleanKelas).doc(cleanNim).get();
    final rawAnggota = anggotaSnap.data();
    final dataAnggota = rawAnggota is Map ? rawAnggota : {};
    final roleAwal = _tentukanRoleDariNim(
      cleanNim,
      (dataAnggota['role'] ?? 'anggota').toString(),
    );

    UserCredential cred;
    try {
      cred = await _auth.createUserWithEmailAndPassword(
        email: cleanEmail,
        password: passwordPortal,
      );
    } on FirebaseAuthException catch (e) {
      if (e.code == 'email-already-in-use') {
        cred = await _auth.signInWithEmailAndPassword(
          email: cleanEmail,
          password: passwordPortal,
        );
      } else {
        rethrow;
      }
    }

    final uid = cred.user?.uid ?? '';

    await _koleksiUsers().doc(cleanNim).set({
      'uid': uid,
      'nim': cleanNim,
      'nama': cleanNama,
      'email': cleanEmail,
      'kodeKelas': cleanKelas,
      'role': roleAwal,
      'createdAt': FieldValue.serverTimestamp(),
    });

    await _koleksiAnggota(cleanKelas).doc(cleanNim).set({
      'uid': uid,
      'nim': cleanNim,
      'nama': cleanNama,
      'email': cleanEmail,
      'role': roleAwal,
      'terakhirAktif': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    await _simpanKredensialPortal(cleanNim, passwordPortal);
    await _simpanKeLokal(
      nim: cleanNim,
      nama: cleanNama,
      email: cleanEmail,
      kodeKelas: cleanKelas,
      role: roleAwal,
    );
  }

  static Future<void> loginDenganNimAtauEmail({
    required String nimAtauEmail,
    required String passwordPortal,
  }) async {
    final input = nimAtauEmail.trim();
    String emailLogin = input.toLowerCase();
    Map<dynamic, dynamic> dataUser = {};

    if (!input.contains('@')) {
      final docNim = await _koleksiUsers().doc(input).get();
      if (!docNim.exists) {
        throw Exception(
          'NIM $input belum terdaftar. Silakan pilih tab Daftar Akun terlebih dahulu.',
        );
      }
      final raw = docNim.data();
      dataUser = raw is Map ? raw : {};
      final emailDb = (dataUser['email'] ?? '').toString().trim().toLowerCase();
      emailLogin = emailDb.isEmpty ? _emailDefaultDariNim(input) : emailDb;
    }

    await _auth.signInWithEmailAndPassword(
      email: emailLogin,
      password: passwordPortal,
    );

    if (dataUser.isEmpty) {
      final query = await _koleksiUsers()
          .where('email', isEqualTo: emailLogin)
          .limit(1)
          .get();
      if (query.docs.isEmpty) {
        throw Exception('Profil mahasiswa tidak ditemukan di database.');
      }
      final raw = query.docs.first.data();
      dataUser = raw is Map ? raw : {};
    }

    final nim = (dataUser['nim'] ?? '').toString();
    final nama = (dataUser['nama'] ?? 'Mahasiswa').toString();
    final kodeKelas = (dataUser['kodeKelas'] ?? '').toString();

    final anggotaSnap = await _koleksiAnggota(kodeKelas).doc(nim).get();
    final rawAnggota = anggotaSnap.data();
    final dataAnggota = rawAnggota is Map ? rawAnggota : {};
    final roleServer =
        (dataAnggota['role'] ?? dataUser['role'] ?? 'anggota').toString();

    final finalRole = _tentukanRoleDariNim(nim, roleServer);

    await _koleksiAnggota(kodeKelas).doc(nim).set({
      'nim': nim,
      'nama': nama,
      'email': emailLogin,
      'role': finalRole,
      'terakhirAktif': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    await _simpanKredensialPortal(nim, passwordPortal);
    await _simpanKeLokal(
      nim: nim,
      nama: nama,
      email: emailLogin,
      kodeKelas: kodeKelas,
      role: finalRole,
    );
  }

  static Future<void> _simpanKeLokal({
    required String nim,
    required String nama,
    required String email,
    required String kodeKelas,
    required String role,
  }) async {
    await _storage.write(key: _kNim, value: nim);
    await _storage.write(key: _kNama, value: nama);
    await _storage.write(key: _kEmail, value: email);
    await _storage.write(key: _kKelas, value: kodeKelas);
    await _storage.write(key: _kRole, value: role);

    await _storage.write(key: _kLastNim, value: nim);
    await _storage.write(key: _kLastNama, value: nama);
    await _storage.write(key: _kLastKelas, value: kodeKelas);
  }

  static Stream<String> streamRoleSaya(String kodeKelas, String nim) {
    return _koleksiAnggota(kodeKelas).doc(nim).snapshots().map((doc) {
      final raw = doc.data();
      final data = raw is Map ? raw : {};
      final roleServer = (data['role'] ?? 'anggota').toString();
      final roleValid = _tentukanRoleDariNim(nim, roleServer);
      _storage.write(key: _kRole, value: roleValid);
      return roleValid;
    });
  }

  static List<UserProfile> _urutkanDaftarUser(List<UserProfile> list) {
    int bobotRole(String r) {
      if (r == 'owner') return 0;
      if (r == 'admin') return 1;
      return 2;
    }

    list.sort((a, b) {
      final cmp = bobotRole(a.role).compareTo(bobotRole(b.role));
      if (cmp != 0) return cmp;
      return a.nama.compareTo(b.nama);
    });
    return list;
  }

  static Stream<List> streamDaftarAnggota(String kodeKelas) {
    return _koleksiAnggota(kodeKelas).snapshots().map((snap) {
      final list = snap.docs.map((doc) {
        final raw = doc.data();
        final data = raw is Map ? raw : {};
        final nim = (data['nim'] ?? doc.id).toString();
        final roleDb = (data['role'] ?? 'anggota').toString();
        return UserProfile(
          nim: nim,
          nama: (data['nama'] ?? 'Belum Login').toString(),
          email: (data['email'] ?? '').toString(),
          kodeKelas: kodeKelas,
          role: _tentukanRoleDariNim(nim, roleDb),
        );
      }).toList();
      return _urutkanDaftarUser(list);
    });
  }

  static Stream<List> streamSemuaUserTerdaftar() {
    return _koleksiUsers().snapshots().map((snap) {
      final list = snap.docs.map((doc) {
        final raw = doc.data();
        final data = raw is Map ? raw : {};
        final nim = (data['nim'] ?? doc.id).toString();
        final roleDb = (data['role'] ?? 'anggota').toString();
        return UserProfile(
          nim: nim,
          nama: (data['nama'] ?? 'Tanpa Nama').toString(),
          email: (data['email'] ?? '').toString(),
          kodeKelas: (data['kodeKelas'] ?? '-').toString(),
          role: _tentukanRoleDariNim(nim, roleDb),
        );
      }).toList();
      return _urutkanDaftarUser(list);
    });
  }

  static Future<void> setRoleAnggota({
    required String kodeKelas,
    required String nimTarget,
    required bool jadikanAdmin,
  }) async {
    final cleanTarget = nimTarget.trim();
    if (daftarNimOwner.contains(cleanTarget)) return;

    final roleBaru = jadikanAdmin ? 'admin' : 'anggota';
    await _koleksiAnggota(kodeKelas).doc(cleanTarget).set({
      'nim': cleanTarget,
      'role': roleBaru,
    }, SetOptions(merge: true));

    final userDoc = await _koleksiUsers().doc(cleanTarget).get();
    if (userDoc.exists) {
      await _koleksiUsers().doc(cleanTarget).update({'role': roleBaru});
    }
  }

  static Future<void> hapusUserDatabase({
    required String nimTarget,
    String? kodeKelasTarget,
    required String nimEksekutor,
  }) async {
    if (!daftarNimOwner.contains(nimEksekutor.trim())) {
      throw Exception('Hanya Owner yang dapat menghapus database pengguna.');
    }

    final cleanTarget = nimTarget.trim();
    if (cleanTarget.isEmpty || daftarNimOwner.contains(cleanTarget)) {
      throw Exception('Akun Owner utama tidak dapat dihapus.');
    }

    final userDoc = await _koleksiUsers().doc(cleanTarget).get();
    final raw = userDoc.data();
    final data = raw is Map ? raw : {};
    final kelasDariUser = (data['kodeKelas'] ?? '').toString().trim();

    if (userDoc.exists) {
      await _koleksiUsers().doc(cleanTarget).delete();
    }

    final daftarKelas = <String>[];
    if (kelasDariUser.isNotEmpty) {
      daftarKelas.add(kelasDariUser);
    }
    if (kodeKelasTarget != null &&
        kodeKelasTarget.trim().isNotEmpty &&
        !daftarKelas.contains(kodeKelasTarget.trim())) {
      daftarKelas.add(kodeKelasTarget.trim());
    }

    for (final k in daftarKelas) {
      await _koleksiAnggota(k).doc(cleanTarget).delete();
    }
  }

  static Future<void> logout() async {
    try {
      await _auth.signOut();
    } catch (_) {}
    await _storage.delete(key: _kNim);
    await _storage.delete(key: _kNama);
    await _storage.delete(key: _kEmail);
    await _storage.delete(key: _kKelas);
    await _storage.delete(key: _kRole);
  }
}