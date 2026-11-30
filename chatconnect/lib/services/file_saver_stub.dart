import 'dart:typed_data';

/// Downloads a file. Only available in the browser.
void saveFile(Uint8List bytes, String name, String mimeType) =>
    throw UnsupportedError('Downloads only work in the web app.');
