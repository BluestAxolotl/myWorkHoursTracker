import 'package:file_picker/file_picker.dart';

import 'job_profile_database.dart';

typedef DatabaseFilePicker = Future<String?> Function();
typedef DatabaseRestore = Future<void> Function(String sourcePath);

class DatabaseImportService {
  DatabaseImportService({
    DatabaseFilePicker? filePicker,
    DatabaseRestore? restoreDatabase,
  }) : _filePicker = filePicker ?? _pickDatabaseFile,
       _restoreDatabase =
           restoreDatabase ?? JobProfileDatabase.instance.importDatabaseFrom;

  final DatabaseFilePicker _filePicker;
  final DatabaseRestore _restoreDatabase;

  static Future<String?> _pickDatabaseFile() async {
    final FilePickerResult? result = await FilePicker.pickFiles(
      dialogTitle: 'Choose database backup',
      type: FileType.custom,
      allowedExtensions: <String>['db'],
      allowMultiple: false,
    );
    if (result == null || result.files.isEmpty) {
      return null;
    }
    return result.files.single.path;
  }

  Future<String?> pickDatabaseFile() async {
    final String? path = await _filePicker();
    if (path == null) {
      return null;
    }
    if (path.trim().isEmpty) {
      throw StateError('The selected database file could not be accessed.');
    }
    return path;
  }

  Future<void> restoreDatabase(String sourcePath) {
    return _restoreDatabase(sourcePath);
  }
}
