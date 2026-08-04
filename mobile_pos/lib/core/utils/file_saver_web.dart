import 'dart:convert';
import 'dart:html' as html;
import 'dart:typed_data';

Future<String?> saveFileBytes({
  required Uint8List bytes,
  required String fileName,
}) async {
  try {
    final base64Data = base64Encode(bytes);
    final dataUrl = 'data:image/png;base64,$base64Data';
    
    final anchor = html.AnchorElement(href: dataUrl)
      ..target = '_blank'
      ..download = fileName
      ..style.display = 'none';
      
    html.document.body?.children.add(anchor);
    anchor.click();
    anchor.remove();
    
    return 'Downloaded to Downloads folder';
  } catch (e) {
    print('Web download error: $e');
    return null;
  }
}

