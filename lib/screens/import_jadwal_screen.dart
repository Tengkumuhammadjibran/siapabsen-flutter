import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../models/jadwal.dart';
import '../services/db_helper.dart';
import '../services/alarm_service.dart';

class ImportJadwalScreen extends StatefulWidget {
  const ImportJadwalScreen({super.key});

  @override
  State<ImportJadwalScreen> createState() => _ImportJadwalScreenState();
}

class _ImportJadwalScreenState extends State<ImportJadwalScreen> {
  WebViewController? _controller;
  bool _isLoading = true;
  bool _isImporting = false;
  String _nim = '';
  String _password = '';

  @override
  void initState() {
    super.initState();
    _initWebView();
  }

  Future<void> _initWebView() async {
    final config = await DbHelper.instance.getPortalConfig();
    _nim = config['nim'] ?? '';
    _password = config['pass'] ?? '';

    final ctrl = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (_) {
            if (mounted) setState(() => _isLoading = true);
          },
          onPageFinished: (_) {
            if (mounted) setState(() => _isLoading = false);
            _autoLoginDanBukaJadwal();
          },
        ),
      )
      ..loadRequest(
        Uri.parse('https://mahasiswa.unsam.ac.id/simkuliah/jadwalkuliah'),
      );

    if (mounted) {
      setState(() {
        _controller = ctrl;
      });
    }
  }

  Future<void> _autoLoginDanBukaJadwal() async {
    if (_controller == null) return;
    final safeNim = _nim.replaceAll('"', '\\"');
    final safePass = _password.replaceAll('"', '\\"');

    final js = '''
      (function() {
        // 1. Auto-login jika diarahkan ke SSO UNSAM
        if (window.location.href.indexOf('sso.unsam.ac.id') !== -1) {
          var userField = document.querySelector('#username, input[name="username"], input[type="text"]');
          var passField = document.querySelector('#password, input[name="password"], input[type="password"]');
          var loginBtn = document.querySelector('#kc-login, button[type="submit"], input[type="submit"]');

          if (userField && passField && "$safeNim" !== "" && "$safePass" !== "") {
            userField.value = "$safeNim";
            userField.dispatchEvent(new Event('input', { bubbles: true }));
            passField.value = "$safePass";
            passField.dispatchEvent(new Event('input', { bubbles: true }));

            if (loginBtn && sessionStorage.getItem('siapabsen_import_login') !== '1') {
              sessionStorage.setItem('siapabsen_import_login', '1');
              setTimeout(function() { loginBtn.click(); }, 300);
            }
          }
        }

        // 2. Setelah login berhasil, pastikan halaman mengarah langsung ke /simkuliah/jadwalkuliah
        if (window.location.href.indexOf('mahasiswa.unsam.ac.id') !== -1 &&
            window.location.href.indexOf('sso.unsam.ac.id') === -1) {
          sessionStorage.removeItem('siapabsen_import_login');

          if (window.location.pathname.indexOf('/simkuliah/jadwalkuliah') === -1 &&
              sessionStorage.getItem('siapabsen_jadwal_redirected') !== '1') {
            sessionStorage.setItem('siapabsen_jadwal_redirected', '1');
            window.location.href = 'https://mahasiswa.unsam.ac.id/simkuliah/jadwalkuliah';
            return;
          }

          // Pastikan tab tampilan "Daftar" aktif agar semua hari tercantum berurutan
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
    await _controller!.runJavaScript(js);
  }

  Future<void> _tarikDanSimpanJadwal() async {
    if (_controller == null || _isImporting) return;
    setState(() => _isImporting = true);

    try {
      const parserJs = '''
        (function() {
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

            // Cek apakah baris ini adalah header tanggal + nama hari (misal: "1 Desember 2026 Selasa")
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
            var lowerInline = rowText.toLowerCase();
            for (var keyInline in hariMap) {
              if (lowerInline.indexOf(keyInline) !== -1) {
                currentHari = hariMap[keyInline];
                break;
              }
            }

            // Baris event jadwal (misal: "8.00 - 9.40 STATISTIKA")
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
          await _controller!.runJavaScriptReturningResult(parserJs);
      String jsonStr = rawResult.toString();
      if (jsonStr.startsWith('"') && jsonStr.endsWith('"')) {
        jsonStr = jsonDecode(jsonStr) as String;
      }

      final List<dynamic> parsedList = jsonDecode(jsonStr) as List<dynamic>;

      if (parsedList.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Daftar jadwal belum muncul. Tunggu halaman selesai memuat atau pilih tab "Daftar".',
            ),
            backgroundColor: Colors.orange,
          ),
        );
        setState(() => _isImporting = false);
        return;
      }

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
            j.namaMatkul.toLowerCase() == namaMatkul.toLowerCase() &&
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
          final jadwalDenganId =
              Jadwal.fromMap({...jadwalBaru.toMap(), 'id': idBaru});
          await AlarmService.instance.jadwalkanAlarmMatkul(jadwalDenganId);
          jumlahMasuk++;
        }
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            jumlahMasuk > 0
                ? 'Berhasil mengimpor $jumlahMasuk mata kuliah & mengaktifkan alarm!'
                : 'Semua jadwal dari portal sudah tersimpan sebelumnya.',
          ),
          backgroundColor: Colors.green.shade700,
        ),
      );
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal membaca jadwal: $e'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) setState(() => _isImporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Impor Jadwal Portal', style: TextStyle(fontSize: 16)),
            Text(
              'SIMKULIAH • Jadwal Kuliah',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.normal),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Muat Ulang',
            icon: const Icon(Icons.refresh),
            onPressed: () => _controller?.reload(),
          ),
        ],
      ),
      body: Stack(
        children: [
          if (_controller != null)
            WebViewWidget(controller: _controller!)
          else
            const Center(child: CircularProgressIndicator()),
          if (_isLoading) const LinearProgressIndicator(),
        ],
      ),
      bottomNavigationBar: Container(
        padding: const EdgeInsets.all(12),
        decoration: const BoxDecoration(
          color: Colors.white,
          boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 6)],
        ),
        child: SafeArea(
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF1E3A8A),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            icon: _isImporting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.cloud_download),
            label: Text(
              _isImporting
                  ? 'Mengimpor Jadwal...'
                  : 'Tarik & Simpan Jadwal Otomatis',
              style:
                  const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
            ),
            onPressed: _isImporting ? null : _tarikDanSimpanJadwal,
          ),
        ),
      ),
    );
  }
}
