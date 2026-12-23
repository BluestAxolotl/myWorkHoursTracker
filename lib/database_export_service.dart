import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

import 'job_profile_database.dart';

typedef SaveFilePicker =
    Future<String?> Function({
      String? dialogTitle,
      String? fileName,
      required Uint8List bytes,
    });
typedef DatabaseBytesReader = Future<Uint8List> Function();

class DatabaseExportService {
  static const String defaultFileName = 'mwht_db1.db';

  DatabaseExportService({
    DatabaseBytesReader? readDatabaseBytes,
    SaveFilePicker? saveFilePicker,
  }) : _readDatabaseBytes =
           readDatabaseBytes ?? JobProfileDatabase.instance.readDatabaseBytes,
       _saveFilePicker = saveFilePicker ?? _pickSaveFile;

  final DatabaseBytesReader _readDatabaseBytes;
  final SaveFilePicker _saveFilePicker;

  static Future<String?> _pickSaveFile({
    String? dialogTitle,
    String? fileName,
    required Uint8List bytes,
  }) {
    return FilePicker.saveFile(
      dialogTitle: dialogTitle,
      fileName: fileName,
      type: FileType.custom,
      allowedExtensions: <String>['db'],
      bytes: bytes,
    );
  }

  Future<String?> exportDatabase() async {
    final Uint8List databaseBytes = await _readDatabaseBytes();
    final String? selectedPath = await _saveFilePicker(
      dialogTitle: 'Export database backup',
      fileName: defaultFileName,
      bytes: databaseBytes,
    );

    if (selectedPath == null || selectedPath.trim().isEmpty) {
      return null;
    }

    return selectedPath;
  }
}
