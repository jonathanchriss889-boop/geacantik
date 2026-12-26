import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';
import 'package:web/web.dart' as web;

/// Membuka dialog pilih file di browser dan boleh memilih banyak foto sekaligus.
/// Daftar kosong kalau dibatalkan.
Future<List<Uint8List>> pilihBanyakFoto() {
  final selesai = Completer<List<Uint8List>>();
  final input = web.HTMLInputElement()
    ..type = 'file'
    ..multiple = true
    ..accept = 'image/jpeg,image/png,image/webp';
  input.addEventListener(
      'change',
      ((web.Event _) {
        final files = input.files;
        if (files == null || files.length == 0) {
          selesai.complete(<Uint8List>[]);
          return;
        }
        Future.wait([
          for (var i = 0; i < files.length; i++)
            files.item(i)!.arrayBuffer().toDart.then((b) => b.toDart.asUint8List()),
        ]).then(selesai.complete);
      }).toJS);
  input.addEventListener('cancel', ((web.Event _) => selesai.complete(<Uint8List>[])).toJS);
  input.click();
  return selesai.future;
}
