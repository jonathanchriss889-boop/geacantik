import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'api_service.dart';
import 'auth.dart';
import 'foto.dart';
import 'foto_banyak_hp.dart' if (dart.library.js_interop) 'foto_banyak_web.dart';
import 'produk_model.dart';
import 'tema.dart';

/// Label di atas foto kartu: semua kategori bisa diklik.
class LabelKartu extends StatelessWidget {
  const LabelKartu(this.p, {super.key});
  final ProdukModel p;

  @override
  Widget build(BuildContext context) {
       return Material(
      color: kuning,
      borderRadius: BorderRadius.circular(4),
      child: InkWell(
        borderRadius: BorderRadius.circular(4),
        onTap: () => tampilkanSerupa(context, p),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          child: Text('Lihat Produk Serupa',
              style: gaya(11, indigoTua, FontWeight.w700)),
        ),
      ),
    );
  }
}

/// Nama produk lengkap jadi awalan file foto, contoh:
/// "Neon Box Akrilik / Backlight" -> neon_box_akrilik_backlight
String kodeProduk(String nama) => nama
    .toLowerCase()
    .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
    .replaceAll(RegExp(r'^_+|_+$'), '');

/// Satu foto di galeri. "id" hanya terisi untuk foto unggahan admin.
typedef Foto = ({String path, String? id});

/// Foto utama + foto unggahan admin + foto di assets/images/serupa/ bernama <nama>_<angka>.
/// Garis bawah di dalam nama boleh beda: papan_namatoko_1 = papan_nama_toko_1.
Future<List<Foto>> _cariFoto(ProdukModel p) async {
  String polos(String t) => kodeProduk(t).replaceAll('_', '');
  final pola = RegExp(r'^assets/images/serupa/(.+)_(\d+)\.(jpe?g|png)$', caseSensitive: false);
  final daftar = await AssetManifest.loadFromAssetBundle(rootBundle);
  int nomor(String a) => int.parse(pola.firstMatch(a)!.group(2)!);
  final serupa = daftar.listAssets().where((a) {
    final cocok = pola.firstMatch(a);
    return cocok != null && polos(cocok.group(1)!) == polos(p.nama);
  }).toList()
    ..sort((a, b) => nomor(a).compareTo(nomor(b)));
  var unggahan = <Foto>[];
  try {
    unggahan = [
      for (final f in await ApiService.fotoProduk(p.id)) (path: '${f['gambar']}', id: '${f['id']}')
    ];
  } catch (_) {} // server bermasalah: foto dari assets tetap tampil
  return [(path: p.gambar, id: null), for (final a in serupa) (path: a, id: null), ...unggahan];
}

void tampilkanSerupa(BuildContext context, ProdukModel p) {
  Navigator.push(context, MaterialPageRoute<void>(builder: (_) => HalamanSerupa(p)));
}

class HalamanSerupa extends StatefulWidget {
  const HalamanSerupa(this.p, {super.key});
  final ProdukModel p;
  @override
  State<HalamanSerupa> createState() => _HalamanSerupaState();
}

class _HalamanSerupaState extends State<HalamanSerupa> {
  late Future<List<Foto>> foto = _cariFoto(widget.p);
  var sibuk = false;
  String? kemajuan; // contoh: Mengunggah 5/40...
  bool get admin => Sesi.kini?.admin == true;
  late String utama = widget.p.gambar;

  // Menjalankan tambah/hapus foto lalu memuat ulang galeri.
  Future<void> ubahFoto(Future<void> Function() aksi) async {
    final pesan = ScaffoldMessenger.of(context);
    setState(() => sibuk = true);
    try {
      await aksi();
    } catch (e) {
      pesan.showSnackBar(SnackBar(content: Text('$e'.replaceFirst('Exception: ', ''))));
    }
    if (mounted) {
      setState(() {
        sibuk = false;
        utama = widget.p.gambar;
        foto = _cariFoto(widget.p);
      });
    }
  }

  // Memilih banyak foto sekaligus (di laptop: Ctrl+A di folder Download) lalu mengunggahnya satu per satu.
  Future<void> tambah() async {
    final daftar = await pilihBanyakFoto();
    if (daftar.isEmpty || !mounted) return;
    await unggahBanyak(daftar);
  }

  Future<void> unggahBanyak(List<Uint8List> daftar) => ubahFoto(() async {
        var gagal = 0, besar = 0;
        for (var i = 0; i < daftar.length; i++) {
          if (daftar[i].length > 5 * 1024 * 1024) {
            besar++;
            continue;
          }
          if (mounted) setState(() => kemajuan = 'Mengunggah ${i + 1}/${daftar.length}...');
          try {
            await ApiService.tambahFoto(widget.p.id, base64Encode(daftar[i]));
          } catch (_) {
            gagal++;
          }
        }
        kemajuan = null;
        if (gagal + besar > 0) {
          throw Exception('${daftar.length - gagal - besar} foto masuk. '
              '$gagal gagal diunggah, $besar dilewati karena di atas 5 MB.');
        }
      });

  Future<void> tempel() => ubahFoto(() async {
        final b = await tempelFoto();
        if (b == null) throw Exception('Belum ada gambar yang disalin.');
        await ApiService.tambahFoto(widget.p.id, base64Encode(b));
      });

  Widget kecil(String f, int nomor, String? id) => InkWell(
        onTap: () => setState(() => utama = f),
        child: Container(
          width: 100,
          height: 100,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: f == utama ? kuning : garis, width: 3),
          ),
          child: Stack(fit: StackFit.expand, children: [
            gambar(f),
            Positioned(
              left: 4,
              top: 4,
              child: CircleAvatar(
                radius: 10,
                backgroundColor: indigo,
                child: Text('$nomor', style: gaya(10, Colors.white, FontWeight.w700)),
              ),
            ),
            if (admin && id != null)
              Positioned(
                right: 2,
                top: 2,
                child: IconButton.filled(
                  tooltip: 'Hapus foto',
                  visualDensity: VisualDensity.compact,
                  style: IconButton.styleFrom(backgroundColor: const Color(0xFFDC2626)),
                  icon: const Icon(Icons.close, size: 14, color: Colors.white),
                  onPressed: sibuk ? null : () => ubahFoto(() => ApiService.hapusFoto(id)),
                ),
              ),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final p = widget.p;
    final sisi = ((MediaQuery.sizeOf(context).width - 700) / 2).clamp(16.0, double.infinity).toDouble();
    return Scaffold(
      appBar: AppBar(
        backgroundColor: indigo,
        foregroundColor: Colors.white,
        leading: const BackButton(),
        title: const Text('Produk Serupa'),
      ),
      body: FutureBuilder<List<Foto>>(
        future: foto,
        builder: (_, s) {
          final daftar = s.data ?? const <Foto>[];
          return CustomScrollView(slivers: [
            SliverToBoxAdapter(
              child: wadah(
                lebar: 700,
                atas: 24,
                Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Container(
                    height: 380,
                    decoration: kotak(),
                    clipBehavior: Clip.antiAlias,
                    child: gambar(utama, fit: BoxFit.contain),
                  ),
                  const SizedBox(height: 20),
                  Text(p.nama, style: gaya(22, indigoTua, FontWeight.w800)),
                  const SizedBox(height: 6),
                  Text('Kisaran ${rupiah(p.harga)} /${p.satuan}', style: gaya(16, indigo, FontWeight.w700)),
                  const SizedBox(height: 10),
                  Text(p.spesifikasi, style: gaya(14, abu)),
                  const Divider(height: 32, color: garis),
                  if (admin) ...[
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      tombol(sibuk ? (kemajuan ?? 'Memproses...') : 'Tambah Foto', () {
                        if (!sibuk) tambah();
                      }, ikon: Icons.add_photo_alternate),
                      if (kIsWeb) tombol('Tempel Foto', () {
                        if (!sibuk) tempel();
                      }, ikon: Icons.content_paste),
                    ]),
                    const SizedBox(height: 8),
                    Text('Tip: di jendela pilih file, tekan Ctrl+A untuk memilih semua foto di folder.',
                        style: gaya(11, abu)),
                    const SizedBox(height: 16),
                  ],
                  if (s.hasData) Text('${daftar.length} foto', style: gaya(12, slate, FontWeight.w700)),
                  if (s.hasError) const Text('Foto tidak bisa dimuat.'),
                  if (!s.hasData && !s.hasError) const Center(child: CircularProgressIndicator()),
                ]),
              ),
            ),
            // Daftar foto dimuat bertahap saat digulir, jadi 50-100 foto tetap ringan.
            SliverPadding(
              padding: EdgeInsets.fromLTRB(sisi, 0, sisi, 40),
              sliver: SliverGrid.builder(
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 110, mainAxisSpacing: 12, crossAxisSpacing: 12),
                itemCount: daftar.length,
                itemBuilder: (_, i) => kecil(daftar[i].path, i + 1, daftar[i].id),
              ),
            ),
          ]);
        },
      ),
    );
  }
}
