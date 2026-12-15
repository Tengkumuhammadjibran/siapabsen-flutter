class Jadwal {
  final int? id;
  final String? cloudId;
  final String namaMatkul;
  final String dosen;
  final String hari;
  final String jamMulai;
  final String ruangan;
  final int pengingatMenit;
  final bool isRescheduled;
  final bool liburMingguIni;
  final int hadir;
  final int izin;
  final int sakit;
  final int alpha;
  final String? lastAbsenDate;
  final String? lastAbsenStatus;

  Jadwal({
    this.id,
    this.cloudId,
    required this.namaMatkul,
    required this.dosen,
    required this.hari,
    required this.jamMulai,
    required this.ruangan,
    this.pengingatMenit = 10,
    this.isRescheduled = false,
    this.liburMingguIni = false,
    this.hadir = 0,
    this.izin = 0,
    this.sakit = 0,
    this.alpha = 0,
    this.lastAbsenDate,
    this.lastAbsenStatus,
  });

  static String tanggalHariIniStr() {
    final now = DateTime.now();
    final y = now.year.toString();
    final m = now.month.toString().padLeft(2, '0');
    final d = now.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  bool get sudahAbsenHariIni =>
      lastAbsenDate != null && lastAbsenDate == tanggalHariIniStr();

  int get totalPertemuan => hadir + izin + sakit + alpha;

  double get persentaseHadir {
    if (totalPertemuan == 0) return 100.0;
    return (hadir / totalPertemuan) * 100;
  }

  Jadwal copyWith({
    int? id,
    String? cloudId,
    String? namaMatkul,
    String? dosen,
    String? hari,
    String? jamMulai,
    String? ruangan,
    int? pengingatMenit,
    bool? isRescheduled,
    bool? liburMingguIni,
    int? hadir,
    int? izin,
    int? sakit,
    int? alpha,
    String? lastAbsenDate,
    String? lastAbsenStatus,
  }) {
    return Jadwal(
      id: id ?? this.id,
      cloudId: cloudId ?? this.cloudId,
      namaMatkul: namaMatkul ?? this.namaMatkul,
      dosen: dosen ?? this.dosen,
      hari: hari ?? this.hari,
      jamMulai: jamMulai ?? this.jamMulai,
      ruangan: ruangan ?? this.ruangan,
      pengingatMenit: pengingatMenit ?? this.pengingatMenit,
      isRescheduled: isRescheduled ?? this.isRescheduled,
      liburMingguIni: liburMingguIni ?? this.liburMingguIni,
      hadir: hadir ?? this.hadir,
      izin: izin ?? this.izin,
      sakit: sakit ?? this.sakit,
      alpha: alpha ?? this.alpha,
      lastAbsenDate: lastAbsenDate ?? this.lastAbsenDate,
      lastAbsenStatus: lastAbsenStatus ?? this.lastAbsenStatus,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'namaMatkul': namaMatkul,
      'dosen': dosen,
      'hari': hari,
      'jamMulai': jamMulai,
      'ruangan': ruangan,
      'pengingatMenit': pengingatMenit,
      'isRescheduled': isRescheduled ? 1 : 0,
      'hadir': hadir,
      'izin': izin,
      'sakit': sakit,
      'alpha': alpha,
      'lastAbsenDate': lastAbsenDate,
      'lastAbsenStatus': lastAbsenStatus,
    };
  }

  factory Jadwal.fromMap(Map<String, dynamic> map) {
    return Jadwal(
      id: map['id'],
      namaMatkul: map['namaMatkul'],
      dosen: map['dosen'],
      hari: map['hari'],
      jamMulai: map['jamMulai'],
      ruangan: map['ruangan'],
      pengingatMenit: map['pengingatMenit'] ?? 10,
      isRescheduled: (map['isRescheduled'] ?? 0) == 1,
      hadir: map['hadir'] ?? 0,
      izin: map['izin'] ?? 0,
      sakit: map['sakit'] ?? 0,
      alpha: map['alpha'] ?? 0,
      lastAbsenDate: map['lastAbsenDate'],
      lastAbsenStatus: map['lastAbsenStatus'],
    );
  }
}