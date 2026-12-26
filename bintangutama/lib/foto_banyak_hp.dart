import 'dart:typed_data';
import 'package:image_picker/image_picker.dart';

/// Memilih banyak foto sekaligus dari galeri HP. Daftar kosong kalau dibatalkan.
Future<List<Uint8List>> pilihBanyakFoto() async {
  final files = await ImagePicker().pickMultiImage(maxWidth: 1600, imageQuality: 85);
  return [for (final f in files) await f.readAsBytes()];
}
