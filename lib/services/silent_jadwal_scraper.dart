import 'dart:async';
import 'dart:convert';
import 'package:webview_flutter/webview_flutter.dart';
import '../models/jadwal.dart';
import 'alarm_service.dart';
import 'db_helper.dart';
import 'package:flutter/foundation.dart';

class SilentScrapeSession {
  final WebViewController controller;
  final VoidCallback cancel;

  const SilentScrapeSession({
    required this.controller,
    required this.cancel,
  });
}

class SilentJadwalScraper {
  static Future<SilentScrapeSession?> mulaiTarikOtomatis({
    required void Function(int jumlahBaru) onSelesai,
    required void Function(String pesan) onGagal,
  }) async {
    final config = await DbHelper.instance.getPortalConfig();
    final nim = (config['nim'] ?? '').toString().trim();
    final password = (config['pass'] ?? '').toString().trim();

    if (nim.isEmpty || password.isEmpty) {
      onGagal('NIM atau Password Portal belum tersedia.');
      return null;
    }

    final safeNim = nim.replaceAll('"', '\\"');
    final safePass = password.replaceAll('"', '\\"');

    bool sudahSelesai = false;
    bool sedangParsing = false;
    int percobaan = 0;
    Timer? pollTimer;

    void tutupSesi() {
      sudahSelesai = true;
      pollTimer?.cancel();
    }

    final controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted);

    Future<void> jalankanAutoLoginDanBukaDaftar() async {
      if (sudahSelesai) return;
      final js = '''
        (function() {
          if (window.location.href.indexOf('sso.unsam.ac.id') !== -1) {
            var userField = document.querySelector('#username, input[name="username"], input[type="text"]');
            var passField = document.querySelector('#password, input[name="password"], input[type="password"]');
            var loginBtn = document.querySelector('#kc-login, button[type="submit"], input[type="submit"]');

            if (userField && passField && "$safeNim" !== "" && "$safePass" !== "") {
              userField.value = "$safeNim";
              userField.dispatchEvent(new Event('input', { bubbles: true }));
              passField.value = "$safePass";
              passField.dispatchEvent(new Event('input', { bubbles: true }));

              if (loginBtn && sessionStorage.getItem('siapabsen_silent_login') !== '1') {
                sessionStorage.setItem('siapabsen_silent_login', '1');
                setTimeout(function() { loginBtn.click(); }, 300);
              }
            }
            return;
          }

          if (window.location.href.indexOf('mahasiswa.unsam.ac.id') !== -1) {
            if (window.location.pathname.indexOf('/simkuliah/jadwalkuliah') === -1 &&
                sessionStorage.getItem('siapabsen_silent_redirect') !== '1') {
              sessionStorage.setItem('siapabsen_silent_redirect', '1');
              window.location.href = 'https://mahasiswa.unsam.ac.id/simkuliah/jadwalkuliah';
              return;
            }

            var buttons = document.querySelectorAll('button');
            for (var i = 0; i < buttons.length; i++) {
              if ((buttons[i].innerText || '').trim() === 'Daftar' &&
                  buttons[i].className.indexOf('active') === -1) {
                buttons[i].click();
                break;
              }
            }
          }
        })();
      ''';
      try {
        await controller.runJavaScript(js);
      } catch (_) {}
    }

    Future<void> cekDanSimpanTabelJadwal() async {
      if (sudahSelesai || sedangParsing) return;
      percobaan++;

      if (percobaan > 18) {
        tutupSesi();
        onGagal('Waktu tunggu portal habis. Kamu bisa tarik manual lewat tombol Impor Portal.');
        return;
      }

      sedangParsing = true;
      try {
        const parserJs = '''
          (function() {
            if (window.location.href.indexOf('mahasiswa.unsam.ac.id/simkuliah/jadwalkuliah') === -1) {
              return '[]';
            }
            var hasil = [];
            var seen = {};
            var currentHari = '';
            var rows = document.querySelectorAll('table tr');
            var hariMap = {
              'senin': 'Senin',
              'selasa': 'Selasa',
              'rabu': 'Rabu',
              'kamis': 'Kamis',
              'jumat': 'Jumat',
              "jum'at": 'Jumat',
              'sabtu': 'Sabtu'
            };
            var jamRegex = /(\\d{1,2})[:.](\\d{2})\\s*-\\s*(\\d{1,2})[:.](\\d{2})/;

            for (var i = 0; i < rows.length; i++) {
              var rowText = (rows[i].innerText || '').replace(/\\s+/g, ' ').trim();
              if (!rowText) continue;

              var mJam = rowText.match(jamRegex);
              if (!mJam) {
                var lower = rowText.toLowerCase();
                for (var key in hariMap) {
                  if (lower.indexOf(key) !== -1) {
                    currentHari = hariMap[key];
                    break;
                  }
                }
                continue;
              }

              if (currentHari && mJam) {
                var hh = mJam[1].padStart(2, '0');
                var mm = mJam[2];
                var jamMulai = hh + ':' + mm;

                var sisaTeks = rowText
                    .replace(mJam[0], '')
                    .replace(/^[•·\\-–—\\s]+/, '')
                    .trim();

                if (sisaTeks.length > 2) {
                  var unikKey = currentHari + '|' + jamMulai + '|' + sisaTeks.toLowerCase();
                  if (!seen[unikKey]) {
                    seen[unikKey] = true;
                    hasil.push({
                      namaMatkul: sisaTeks,
                      hari: currentHari,
                      jamMulai: jamMulai,
                      ruangan: 'Portal SIMKULIAH',
                      dosen: 'Dosen Pengampu'
                    });
                  }
                }
              }
            }
            return JSON.stringify(hasil);
          })();
        ''';

        final rawResult =
            await controller.runJavaScriptReturningResult(parserJs);
        String jsonStr = rawResult.toString();
        if (jsonStr.startsWith('"') && jsonStr.endsWith('"')) {
          jsonStr = jsonDecode(jsonStr) as String;
        }

        final parsedList = jsonDecode(jsonStr) as List<dynamic>;
        if (parsedList.isNotEmpty) {
          final existingJadwal = await DbHelper.instance.getAllJadwal();
          int jumlahMasuk = 0;

          for (final item in parsedList) {
            final map = item as Map<String, dynamic>;
            final namaMatkul = (map['namaMatkul'] ?? '').toString();
            final hari = (map['hari'] ?? 'Senin').toString();
            final jamMulai = (map['jamMulai'] ?? '08:00').toString();
            final ruangan = (map['ruangan'] ?? 'Portal SIMKULIAH').toString();
            final dosen = (map['dosen'] ?? 'Dosen Pengampu').toString();

            final sudahAda = existingJadwal.any((j) =>
                j.namaMatkul.toLowerCase().trim() ==
                    namaMatkul.toLowerCase().trim() &&
                j.hari == hari &&
                j.jamMulai == jamMulai);

            if (!sudahAda) {
              final jadwalBaru = Jadwal(
                namaMatkul: namaMatkul,
                dosen: dosen,
                hari: hari,
                jamMulai: jamMulai,
                ruangan: ruangan,
                pengingatMenit: 0,
              );
              final idBaru = await DbHelper.instance.insertJadwal(jadwalBaru);
              await AlarmService.instance.jadwalkanAlarmMatkul(
                jadwalBaru.copyWith(id: idBaru),
              );
              jumlahMasuk++;
            }
          }

          tutupSesi();
          onSelesai(jumlahMasuk);
        }
      } catch (_) {
        // Abaikan error sementara saat halaman masih transisi login
      } finally {
        sedangParsing = false;
      }
    }

    await controller.setNavigationDelegate(
      NavigationDelegate(
        onPageFinished: (_) async {
          await jalankanAutoLoginDanBukaDaftar();
        },
      ),
    );

    await controller.loadRequest(
      Uri.parse('https://mahasiswa.unsam.ac.id/simkuliah/jadwalkuliah'),
    );

    pollTimer = Timer.periodic(
      const Duration(milliseconds: 1500),
      (_) => cekDanSimpanTabelJadwal(),
    );

    return SilentScrapeSession(
      controller: controller,
      cancel: tutupSesi,
    );
  }
}