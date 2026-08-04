import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';

Future<String?> saveFileBytes({
  required Uint8List bytes,
  required String fileName,
}) async {
  try {
    final result = await FilePicker.saveFile(
      dialogTitle: 'Save Stock Tracking Image',
      fileName: fileName,
      type: FileType.custom,
      allowedExtensions: ['png'],
      bytes: bytes,
    );
    if (result != null) {
      final file = File(result);
      if (!await file.exists() || (await file.length()) == 0) {
        await file.writeAsBytes(bytes);
      }
      return result;
    }
    return null;
  } catch (e) {
    return null;
  }
}
