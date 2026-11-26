import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;

import 'job_profile_database.dart';

typedef SaveFilePicker = Future<String?> Function({
  String? dialogTitle,
  String? fileName,
});

class DatabaseExportService {
  static const String defaultFileName = 'mwht_db1.db';

  DatabaseExportService({
    JobProfileDatabase? database,
    SaveFilePicker? saveFilePicker,
  }) : _database = database ?? JobProfileDatabase.instance,
       _saveFilePicker = saveFilePicker ?? _pickSaveFile;

  final JobProfileDatabase _database;
  final SaveFilePicker _saveFilePicker;

  static Future<String?> _pickSaveFile({
    String? dialogTitle,
    String? fileName,
  }) {
    return FilePicker.saveFile(
      dialogTitle: dialogTitle,
      fileName: fileName,
      type: FileType.custom,
      allowedExtensions: <String>['db'],
    );
  }

  Future<String?> exportDatabase() async {
    final String? selectedPath = await _saveFilePicker(
      dialogTitle: 'Export database backup',
      fileName: defaultFileName,
    );

    if (selectedPath == null || selectedPath.trim().isEmpty) {
      return null;
    }

    final String destinationPath = await _withDefaultNameIfNeeded(selectedPath);
    await _database.copyDatabaseTo(destinationPath);
    return destinationPath;
  }

  Future<String> _withDefaultNameIfNeeded(String selectedPath) async {
    final String fileName = p.basename(selectedPath).trim();
    if (fileName.isNotEmpty && fileName != '.' && fileName != p.separator) {
      if (fileName != DatabaseExportService.defaultFileName ||
          !await File(selectedPath).exists()) {
        return selectedPath;
      }
    }

    if (fileName.isNotEmpty && fileName != '.' && fileName != p.separator) {
      final Directory directory = Directory(p.dirname(selectedPath));
      final String nextName = await nextDatabaseCopyName(directory);
      return p.join(directory.path, nextName);
    }

    final Directory directory = Directory(p.dirname(selectedPath));
    final String nextName = await nextDatabaseCopyName(directory);
    return p.join(directory.path, nextName);
  }
}

Future<String> nextDatabaseCopyName(Directory directory) async {
  int highestNumber = 0;
  if (await directory.exists()) {
    await for (final FileSystemEntity entity in directory.list()) {
      if (entity is! File) {
        continue;
      }
      final String name = p.basename(entity.path);
      final RegExpMatch? match = RegExp(r'^mwht_db(\d+)(?:\.db)?$').firstMatch(name);
      if (match != null) {
        highestNumber = highestNumber > int.parse(match.group(1)!)
            ? highestNumber
            : int.parse(match.group(1)!);
      }
    }
  }

  return 'mwht_db${highestNumber + 1}.db';
}