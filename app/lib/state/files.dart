import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

/// Saving and opening export files. One seam so screens stay testable and the
/// platform differences live in the plugin: on the web a save is a browser
/// download and an open is the browser's file dialog; on Android both use the
/// system file picker.
abstract class TendFiles {
  /// Offers [text] as a file called [fileName]. Returns false if the person
  /// cancelled. Throws if the platform could not save it.
  Future<bool> saveText(String fileName, String text);

  /// Lets the person choose a file and returns its text, or null if they
  /// cancelled. Throws a [FormatException] if the file is not UTF-8 text.
  Future<String?> pickText();
}

class PickerFiles implements TendFiles {
  const PickerFiles();

  @override
  Future<bool> saveText(String fileName, String text) async {
    final uri = await FilePicker.saveFile(
      dialogTitle: 'Save your Tend export',
      fileName: fileName,
      bytes: Uint8List.fromList(utf8.encode(text)),
      mimeType: 'application/json',
    );
    return uri != null;
  }

  @override
  Future<String?> pickText() async {
    final file = await FilePicker.pickFile(
      dialogTitle: 'Choose a Tend export',
      type: FileType.custom,
      allowedExtensions: const ['json'],
    );
    if (file == null) return null;
    return utf8.decode(await file.readAsBytes());
  }
}
