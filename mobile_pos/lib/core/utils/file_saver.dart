import 'dart:typed_data';
import 'file_saver_stub.dart'
    if (dart.library.html) 'file_saver_web.dart'
    if (dart.library.io) 'file_saver_io.dart';

Future<String?> downloadOrSaveFile({
  required Uint8List bytes,
  required String fileName,
}) async {
  return saveFileBytes(bytes: bytes, fileName: fileName);
}
