import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'api_service.dart';
import 'foto.dart';
import 'foto_banyak_hp.dart' if (dart.library.js_interop) 'foto_banyak_web.dart';
import 'produk_model.dart';
import 'tema.dart';

/// Form tambah/edit produk (khusus admin). Menutup dengan true kalau tersimpan.
class FormProduk extends StatefulWidget {
  const FormProduk({super.key, this.produk});
  final ProdukModel? produk; // null = produk baru
  @override
  State<FormProduk> createState() => _FormProdukState();
}

class _FormProdukState extends State<FormProduk> {
  static const daftarKategori = ['Cetak Digital', 'Bengkel Las', 'Souvenir & Merch'];
  late var kategori = daftarKategori.contains(widget.produk?.kategori)
      ? widget.produk!.kategori
      : daftarKategori.first;
  late final nama = TextEditingController(text: widget.produk?.nama);
  late final spesifikasi = TextEditingController(text: widget.produk?.spesifikasi);
  late final satuan = TextEditingController(text: widget.produk?.satuan ?? 'pcs');
  late final harga = TextEditingController(
      text: widget.produk == null ? '' : (double.tryParse(widget.produk!.harga) ?? 0).round().toString());
  Uint8List? fotoBaru;
  // Foto produk serupa: yang sudah diunggah (bisa ditandai hapus) dan yang baru dipilih.
  var lama = <({String id, String path})>[];
  final hapusId = <String>{};
  final tambahan = <Uint8List>[];
  static const _maksTambahan = 100;
  String? proses; // kemajuan unggah, contoh: Mengunggah foto 5/20
  var sibuk = false;
  String? galat;

  @override
  void initState() {
    super.initState();
    final p = widget.produk;
    if (p != null) {
      ApiService.fotoProduk(p.id).then((daftar) {
        if (!mounted) return;
        setState(() => lama = [for (final f in daftar) (id: '${f['id']}', path: '${f['gambar']}')]);
      }).catchError((_) {});
    }
  }

  @override
  void dispose() {
    for (final c in [nama, spesifikasi, satuan, harga]) {
      c.dispose();
    }
    super.dispose();
  }

  Widget isianTeks(TextEditingController c, String judul, {TextInputType? jenis, int baris = 1}) => TextField(
        controller: c,
        keyboardType: jenis,
        maxLines: baris,
        style: gaya(13),
        decoration: InputDecoration(labelText: judul, border: const OutlineInputBorder()),
      );

  Future<void> tempel() async {
    try {
      final b = await tempelFoto();
      if (!mounted) return;
      if (b == null) return setState(() => galat = 'Belum ada gambar yang disalin.');
      pakai(b);
    } catch (_) {
      if (mounted) setState(() => galat = 'Tidak bisa membaca salinan. Izinkan akses clipboard di browser.');
    }
  }

  Future<void> pilih() async {
    final b = await pilihFoto();
    if (b == null || !mounted) return;
    pakai(b);
  }

  void tambahSerupa(Iterable<Uint8List> daftar) {
    var terlalu = false, penuh = false;
    for (final b in daftar) {
      if (b.length > 5 * 1024 * 1024) {
        terlalu = true;
      } else if (tambahan.length >= _maksTambahan) {
        penuh = true;
      } else {
        tambahan.add(b);
      }
    }
    setState(() => galat = terlalu
        ? 'Foto di atas 5 MB dilewati.'
        : (penuh ? 'Maksimal $_maksTambahan foto tambahan sekali simpan.' : null));
  }

  Future<void> pilihSerupa() async {
    final daftar = await pilihBanyakFoto();
    if (daftar.isEmpty || !mounted) return;
    tambahSerupa(daftar);
  }

  Future<void> tempelSerupa() async {
    try {
      final b = await tempelFoto();
      if (!mounted) return;
      if (b == null) return setState(() => galat = 'Belum ada gambar yang disalin.');
      tambahSerupa([b]);
    } catch (_) {
      if (mounted) setState(() => galat = 'Tidak bisa membaca salinan. Izinkan akses clipboard di browser.');
    }
  }

  void pakai(Uint8List b) {
    if (b.length > 5 * 1024 * 1024) return setState(() => galat = 'Ukuran foto maksimal 5 MB.');
    setState(() {
      fotoBaru = b;
      galat = null;
    });
  }

  Future<void> simpan() async {
    final angka = int.tryParse(harga.text.trim());
    if (nama.text.trim().isEmpty || satuan.text.trim().isEmpty) {
      return setState(() => galat = 'Nama produk dan satuan wajib diisi.');
    }
    if (angka == null || angka < 0) {
      return setState(() => galat = 'Harga diisi angka saja, tanpa titik. Contoh: 25000');
    }
    setState(() {
      sibuk = true;
      galat = null;
    });
    try {
      await ApiService.simpanProduk({
        if (widget.produk != null) 'id': widget.produk!.id,
        'kategori': kategori,
        'nama': nama.text.trim(),
        'spesifikasi': spesifikasi.text.trim(),
        'harga': angka,
        'satuan': satuan.text.trim(),
        if (fotoBaru != null) 'foto': base64Encode(fotoBaru!),
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          sibuk = false;
          galat = '$e'.replaceFirst('Exception: ', '');
        });
      }
      return;
    }
    // Produk sudah tersimpan. Lanjut foto produk serupa (tambah dan hapus).
    final pesan = ScaffoldMessenger.of(context);
    var gagal = 0;
    if (tambahan.isNotEmpty || hapusId.isNotEmpty) {
      try {
        var id = widget.produk?.id;
        if (id == null) {
          // Produk baru: cari id-nya dari daftar produk (yang terbaru dengan nama itu).
          final semua = await ApiService.produk();
          final cocok = semua.where((p) => p.nama == nama.text.trim() && p.kategori == kategori).toList()
            ..sort((x, y) => (int.tryParse(y.id) ?? 0).compareTo(int.tryParse(x.id) ?? 0));
          id = cocok.isEmpty ? null : cocok.first.id;
        }
        if (id == null) {
          gagal = tambahan.length;
        } else {
          for (var i = 0; i < tambahan.length; i++) {
            if (mounted) setState(() => proses = 'Mengunggah foto ${i + 1}/${tambahan.length}...');
            try {
              await ApiService.tambahFoto(id, base64Encode(tambahan[i]));
            } catch (_) {
              gagal++;
            }
          }
          for (final f in hapusId) {
            try {
              await ApiService.hapusFoto(f);
            } catch (_) {}
          }
        }
      } catch (_) {
        gagal = tambahan.length;
      }
    }
    if (gagal > 0) {
      pesan.showSnackBar(SnackBar(content: Text('Produk tersimpan, tetapi $gagal foto serupa gagal diunggah.')));
    }
    if (mounted) Navigator.of(context).pop(true);
  }

  Widget _mini(Widget isi, VoidCallback hapus) => SizedBox(
        width: 72,
        height: 72,
        child: Stack(fit: StackFit.expand, children: [
          ClipRRect(borderRadius: BorderRadius.circular(8), child: isi),
          Positioned(
            right: 2,
            top: 2,
            child: InkWell(
              onTap: sibuk ? null : hapus,
              child: const CircleAvatar(
                  radius: 10, backgroundColor: Color(0xFFDC2626), child: Icon(Icons.close, size: 13, color: Colors.white)),
            ),
          ),
        ]),
      );

  /// Foto produk serupa: yang sudah ada, yang baru dipilih, lalu tombol tambah.
  Widget _bagianSerupa() => Container(
        padding: const EdgeInsets.all(12),
        decoration: kotak(latar),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 10, children: [
          Row(spacing: 6, children: [
            const Icon(Icons.collections_outlined, size: 18, color: indigo),
            Text('Foto Produk Serupa', style: gaya(13, indigoTua, FontWeight.w800)),
          ]),
          Text('Foto tambahan yang tampil di halaman "Lihat Produk Serupa". Bisa pilih banyak sekaligus (tahan Ctrl atau Ctrl+A, maksimal 100). '
              'Foto baru diunggah saat menekan Simpan.',
              style: gaya(11, abu)),
          if (lama.isNotEmpty || tambahan.isNotEmpty)
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final f in lama)
                if (!hapusId.contains(f.id)) _mini(gambar(f.path), () => setState(() => hapusId.add(f.id))),
              for (var i = 0; i < tambahan.length; i++)
                _mini(Image.memory(tambahan[i], fit: BoxFit.cover), () => setState(() => tambahan.removeAt(i))),
            ]),
          Row(spacing: 8, children: [
            Expanded(
                child: _Ubin(
                    ikon: Icons.add_photo_alternate_outlined,
                    teks: 'Tambah Foto',
                    aksi: sibuk ? null : pilihSerupa)),
            if (kIsWeb)
              Expanded(
                  child: _Ubin(
                      ikon: Icons.content_paste_go_outlined, teks: 'Tempel', aksi: sibuk ? null : tempelSerupa)),
          ]),
        ]),
      );

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.produk == null ? 'Tambah Produk' : 'Edit Produk'),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(top: 6),
            child: Column(mainAxisSize: MainAxisSize.min, spacing: 12, children: [
              Container(
                height: 150,
                width: double.infinity,
                clipBehavior: Clip.antiAlias,
                decoration: kotak(latar),
                child: fotoBaru != null
                    ? Image.memory(fotoBaru!, fit: BoxFit.contain)
                    : widget.produk != null
                        ? gambar(widget.produk!.gambar, fit: BoxFit.contain)
                        : Center(child: Text('Belum ada foto', style: gaya(12, abu))),
              ),
              Row(spacing: 8, children: [
                Expanded(
                    child: _Ubin(
                        ikon: Icons.add_photo_alternate_outlined,
                        teks: fotoBaru != null || widget.produk != null ? 'Ganti Foto' : 'Pilih Foto',
                        aksi: sibuk ? null : pilih)),
                if (kIsWeb)
                  Expanded(
                      child: _Ubin(
                          ikon: Icons.content_paste_go_outlined, teks: 'Tempel', aksi: sibuk ? null : tempel)),
              ]),
              DropdownButtonFormField<String>(
                initialValue: kategori,
                decoration: const InputDecoration(labelText: 'Kategori', border: OutlineInputBorder()),
                items: [for (final k in daftarKategori) DropdownMenuItem(value: k, child: Text(k))],
                onChanged: (v) => kategori = v!,
              ),
              isianTeks(nama, 'Nama produk'),
              isianTeks(spesifikasi, 'Deskripsi', baris: 2),
              isianTeks(harga, 'Harga (Rp)', jenis: TextInputType.number),
              isianTeks(satuan, 'Satuan (pcs, meter, box, ...)'),
              _bagianSerupa(),
              if (galat != null) Text(galat!, style: gaya(12, const Color(0xFFDC2626), FontWeight.w600)),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: sibuk ? null : () => Navigator.of(context).pop(false), child: const Text('Batal')),
          FilledButton(onPressed: sibuk ? null : simpan, child: Text(sibuk ? (proses ?? 'Menyimpan...') : 'Simpan')),
        ],
      );
}

/// Ubin tombol foto: ikon di atas, tulisan di bawah.
class _Ubin extends StatelessWidget {
  const _Ubin({required this.ikon, required this.teks, required this.aksi});
  final IconData ikon;
  final String teks;
  final VoidCallback? aksi;
  @override
  Widget build(BuildContext context) {
    final c = aksi == null ? const Color(0xFF94A3B8) : indigo;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: aksi,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: kotak(Colors.white, aksi == null ? garis : c.withAlpha(110), 12),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(ikon, size: 22, color: c),
          const SizedBox(height: 4),
          Text(teks, style: gaya(12, c, FontWeight.w700)),
        ]),
      ),
    );
  }
}
