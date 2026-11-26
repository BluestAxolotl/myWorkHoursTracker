import 'package:flutter_test/flutter_test.dart';
import 'package:myworkhourstracker/database_import_service.dart';

void main() {
  test('picker cancellation does not call the database restore', () async {
    bool restoreCalled = false;
    final DatabaseImportService service = DatabaseImportService(
      filePicker: () async => null,
      restoreDatabase: (String _) async {
        restoreCalled = true;
      },
    );

    expect(await service.pickDatabaseFile(), isNull);
    expect(restoreCalled, isFalse);
  });

  test('restore forwards the selected backup path', () async {
    String? restoredPath;
    final DatabaseImportService service = DatabaseImportService(
      filePicker: () async => '/backups/work-hours.db',
      restoreDatabase: (String path) async {
        restoredPath = path;
      },
    );

    final String? selectedPath = await service.pickDatabaseFile();
    await service.restoreDatabase(selectedPath!);

    expect(restoredPath, '/backups/work-hours.db');
  });
}
