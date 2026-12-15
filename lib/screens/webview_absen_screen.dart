import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../models/jadwal.dart';
import '../services/db_helper.dart';

class WebviewAbsenScreen extends StatefulWidget {
  final Jadwal jadwal;
  const WebviewAbsenScreen({super.key, required this.jadwal});

  @override
  State<WebviewAbsenScreen> createState() => _WebviewAbsenScreenState();
}

class _WebviewAbsenScreenState extends State<WebviewAbsenScreen> {
  WebViewController? _controller;
  Timer? _pollTimer;
  bool _isLoading = true;
  String _nim = '';
  String _password = '';
  late String _namaDosen;
  bool _adaPerubahan = false;
  bool _sudahTercatat = false;

  @override
  void initState() {
    super.initState();
    _namaDosen = widget.jadwal.dosen;
    _initWebView();
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _initWebView() async {
    final config = await DbHelper.instance.getPortalConfig();
    _nim = config['nim'] ?? '';
    _password = config['pass'] ?? '';
    final url = (config['url'] != null && config['url']!.isNotEmpty)
        ? config['url']!
        : 'https://mahasiswa.unsam.ac.id/simkuliah';

    final ctrl = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..addJavaScriptChannel(
        'SiapAbsenChannel',
        onMessageReceived: (JavaScriptMessage message) {
          if (message.message == 'ABSEN_BERHASIL' && !_sudahTercatat) {
            _catatKehadiran('Hadir', otomatisDariWeb: true);
          }
        },
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (_) {
            if (mounted) setState(() => _isLoading = true);
          },
          onPageFinished: (String currentUrl) async {
            if (mounted) setState(() => _isLoading = false);
            await _autoLoginDanPasangListener();
            await Future.delayed(const Duration(milliseconds: 700));
            await _deteksiNamaDosen();
          },
        ),
      )
      ..loadRequest(Uri.parse(url));

    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(milliseconds: 1500), (_) {
      if (!mounted || _sudahTercatat || _controller == null) return;
      _controller!.runJavaScript(
        'if (window._siapAbsenCekSekarang) { window._siapAbsenCekSekarang(); }',
      );
    });

    if (mounted) {
      setState(() {
        _controller = ctrl;
      });
    }
  }

  Future<void> _autoLoginDanPasangListener() async {
    if (_controller == null) return;
    final nimJson = jsonEncode(_nim);
    final passJson = jsonEncode(_password);

    final js = '''
      window._saNim = $nimJson;
      window._saPass = $passJson;
    ''' +
        r'''
      (function() {
        function normText(el) {
          return ((el && (el.innerText || el.value || el.textContent)) || '')
            .replace(/\s+/g, ' ')
            .trim()
            .toLowerCase();
        }

        function hitungJumlahHadir() {
          var els = document.querySelectorAll('button, a, span, td, div.badge, .badge, .label, [role="button"]');
          var count = 0;
          for (var i = 0; i < els.length; i++) {
            var t = normText(els[i]);
            if (t.length > 0 && t.length <= 30 &&
                (t === 'hadir' || t === 'sudah absen' || t === 'presensi berhasil' || t === 'tercatat')) {
              count++;
            }
          }
          return count;
        }

        function adaPopupSukses() {
          var popups = document.querySelectorAll('.swal2-popup, .alert-success, .toast-success, [role="alert"]');
          for (var i = 0; i < popups.length; i++) {
            var el = popups[i];
            if (el.offsetParent === null && !el.classList.contains('swal2-popup')) continue;
            var txt = normText(el);
            if (/berhasil|sukses|tercatat|sudah absen/i.test(txt)) {
              return true;
            }
          }
          return false;
        }

        function cekKonfirmasiBerhasil() {
          if (adaPopupSukses()) return true;

          var targetRow = document.querySelector('[data-siapabsen-target="1"]');
          if (targetRow) {
            var rowTxt = normText(targetRow);
            var masihAdaTombolAbsen = false;
            var rowBtns = targetRow.querySelectorAll('button, a.btn, .btn, input[type="submit"]');
            for (var j = 0; j < rowBtns.length; j++) {
              var bTxt = normText(rowBtns[j]);
              if (!rowBtns[j].disabled && (bTxt.indexOf('absen') !== -1 || bTxt.indexOf('presensi') !== -1)) {
                masihAdaTombolAbsen = true;
                break;
              }
            }
            if (!masihAdaTombolAbsen && /\bhadir\b|sudah absen|presensi berhasil|tercatat/i.test(rowTxt)) {
              return true;
            }
          }

          var sebelum = parseInt(sessionStorage.getItem('siapabsen_hadir_before') || '0', 10);
          if (hitungJumlahHadir() > sebelum) {
            return true;
          }

          return false;
        }

        window._siapAbsenCekSekarang = function() {
          if (sessionStorage.getItem('siapabsen_menunggu_hadir') !== '1') return;

          var batas = parseInt(sessionStorage.getItem('siapabsen_wait_until') || '0', 10);
          if (batas > 0 && Date.now() > batas) {
            sessionStorage.removeItem('siapabsen_menunggu_hadir');
            sessionStorage.removeItem('siapabsen_wait_until');
            return;
          }

          if (cekKonfirmasiBerhasil()) {
            sessionStorage.removeItem('siapabsen_menunggu_hadir');
            sessionStorage.removeItem('siapabsen_wait_until');
            if (window.SiapAbsenChannel) {
              SiapAbsenChannel.postMessage('ABSEN_BERHASIL');
            }
          }
        };

        if (window.location.href.indexOf('sso.unsam.ac.id') !== -1) {
          var userField = document.querySelector('#username, input[name="username"], input[type="text"]');
          var passField = document.querySelector('#password, input[name="password"], input[type="password"]');
          var loginBtn = document.querySelector('#kc-login, button[type="submit"], input[type="submit"]');

          if (userField && passField && window._saNim !== "" && window._saPass !== "") {
            userField.value = window._saNim;
            userField.dispatchEvent(new Event('input', { bubbles: true }));
            passField.value = window._saPass;
            passField.dispatchEvent(new Event('input', { bubbles: true }));

            if (loginBtn && sessionStorage.getItem('siapabsen_login_tried') !== '1') {
              sessionStorage.setItem('siapabsen_login_tried', '1');
              setTimeout(function() { loginBtn.click(); }, 300);
            }
          }
        }

        if (window.location.href.indexOf('mahasiswa.unsam.ac.id') !== -1 &&
            window.location.href.indexOf('sso.unsam.ac.id') === -1) {
          sessionStorage.removeItem('siapabsen_login_tried');
          if (window.location.pathname.indexOf('/simkuliah') === -1 &&
              sessionStorage.getItem('siapabsen_redirected') !== '1') {
            sessionStorage.setItem('siapabsen_redirected', '1');
            window.location.href = 'https://mahasiswa.unsam.ac.id/simkuliah';
          }
        }

        window._siapAbsenCekSekarang();

        if (!window._siapAbsenNetHooked) {
          window._siapAbsenNetHooked = true;
          if (window.fetch) {
            var origFetch = window.fetch;
            window.fetch = function() {
              return origFetch.apply(this, arguments).then(function(res) {
                setTimeout(window._siapAbsenCekSekarang, 400);
                return res;
              });
            };
          }
          var origOpen = XMLHttpRequest.prototype.open;
          XMLHttpRequest.prototype.open = function() {
            this.addEventListener('loadend', function() {
              setTimeout(window._siapAbsenCekSekarang, 400);
            });
            return origOpen.apply(this, arguments);
          };
        }

        if (!window._siapAbsenClickBound) {
          window._siapAbsenClickBound = true;
          document.addEventListener('click', function(e) {
            if (!e.isTrusted) return;
            var target = e.target.closest('button, a, input[type="submit"], input[type="button"], [role="button"], .btn') || e.target;
            if (!target || target.disabled) return;

            var label = normText(target);
            var attrInfo = ((target.getAttribute && target.getAttribute('href')) || '') + ' ' +
                           ((target.getAttribute && target.getAttribute('onclick')) || '');

            var cocokTombol = (label.length <= 35 && /absen|presensi|hadir|simpan|konfirmasi|^ya$/i.test(label)) ||
                              /absen|presensi|hadir/i.test(attrInfo);

            if (cocokTombol) {
              if (sessionStorage.getItem('siapabsen_menunggu_hadir') !== '1') {
                sessionStorage.setItem('siapabsen_hadir_before', String(hitungJumlahHadir()));
              }
              sessionStorage.setItem('siapabsen_menunggu_hadir', '1');
              sessionStorage.setItem('siapabsen_wait_until', String(Date.now() + 45000));

              var row = target.closest('tr, .card, .list-group-item');
              if (row) {
                row.setAttribute('data-siapabsen-target', '1');
              }

              setTimeout(window._siapAbsenCekSekarang, 600);
              setTimeout(window._siapAbsenCekSekarang, 1500);
            }
          }, true);
        }
      })();
    ''';
    await _controller!.runJavaScript(js);
  }

  Future<void> _deteksiNamaDosen() async {
    if (_controller == null || !mounted) return;
    if (_namaDosen.isNotEmpty && _namaDosen != 'Dosen Pengampu') return;

    try {
      const jsExtract = r'''
        (function() {
          var cells = document.querySelectorAll('table td');
          for (var i = 0; i < cells.length; i++) {
            var txt = (cells[i].innerText || '').trim();
            if (/Pertemuan\s+\d+/i.test(txt) && cells[i + 1]) {
              var dosenRaw = (cells[i + 1].innerText || '').trim();
              var lines = dosenRaw.split('\n').map(function(s) { return s.trim(); }).filter(function(s) {
                return s.length > 2 && !/^\d+$/.test(s);
              });
              if (lines.length > 0) return lines[0];
            }
          }
          for (var j = 0; j < cells.length; j++) {
            var cellTxt = (cells[j].innerText || '').trim();
            if (/\b\d{18}\b/.test(cellTxt)) {
              var parts = cellTxt.split('\n').map(function(s) { return s.trim(); }).filter(function(s) {
                return s.length > 2 && !/^\d+$/.test(s);
              });
              if (parts.length > 0) return parts[0];
            }
          }
          return '';
        })();
      ''';

      final rawResult =
          await _controller!.runJavaScriptReturningResult(jsExtract);
      final dosenTerdeteksi = rawResult
          .toString()
          .replaceAll('"', '')
          .replaceAll(r'\n', ' ')
          .trim();

      if (dosenTerdeteksi.isNotEmpty &&
          dosenTerdeteksi != 'null' &&
          dosenTerdeteksi != _namaDosen) {
        _namaDosen = dosenTerdeteksi;
        final updated = widget.jadwal.copyWith(dosen: _namaDosen);
        await DbHelper.instance.updateJadwal(updated);
        _adaPerubahan = true;
      }
    } catch (_) {}
  }

  Future<void> _catatKehadiran(String status,
      {bool otomatisDariWeb = false}) async {
    if (_sudahTercatat) return;
    _sudahTercatat = true;
    _pollTimer?.cancel();

    final sudahAbsenSebelumnya = widget.jadwal.sudahAbsenHariIni;

    final updated = widget.jadwal.copyWith(
      dosen: _namaDosen,
      hadir: !sudahAbsenSebelumnya && status == 'Hadir'
          ? widget.jadwal.hadir + 1
          : widget.jadwal.hadir,
      izin: !sudahAbsenSebelumnya && status == 'Izin'
          ? widget.jadwal.izin + 1
          : widget.jadwal.izin,
      sakit: !sudahAbsenSebelumnya && status == 'Sakit'
          ? widget.jadwal.sakit + 1
          : widget.jadwal.sakit,
      alpha: !sudahAbsenSebelumnya && status == 'Alpha'
          ? widget.jadwal.alpha + 1
          : widget.jadwal.alpha,
      lastAbsenDate: Jadwal.tanggalHariIniStr(),
      lastAbsenStatus: status,
    );

    await DbHelper.instance.updateJadwal(updated);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          otomatisDariWeb
              ? 'Auto-Sync: Absensi "$status" berhasil terdeteksi & tercatat!'
              : 'Status "$status" hari ini tercatat untuk ${widget.jadwal.namaMatkul}',
        ),
        backgroundColor: Colors.green.shade700,
      ),
    );
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          Navigator.pop(context, _adaPerubahan);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Portal Absensi Web', style: TextStyle(fontSize: 16)),
              Text(
                widget.jadwal.namaMatkul,
                style: const TextStyle(
                    fontSize: 12, fontWeight: FontWeight.normal),
              ),
            ],
          ),
          actions: [
            IconButton(
              tooltip: 'Isi Otomatis NIM/Pass',
              icon: const Icon(Icons.key),
              onPressed: _autoLoginDanPasangListener,
            ),
            IconButton(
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
            child: Row(
              children: [
                Expanded(
                  flex: 2,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF16A34A),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    icon: const Icon(Icons.check_circle),
                    label: const Text('Tandai Hadir',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                    onPressed: () => _catatKehadiran('Hadir'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    onPressed: () => _catatKehadiran('Izin'),
                    child: const Text('Izin/Sakit'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
