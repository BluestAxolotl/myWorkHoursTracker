import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:myworkhourstracker/database_export_service.dart';

void main() {
  test('export passes encrypted bytes to the native save picker', () async {
    final Uint8List expectedBytes = Uint8List.fromList(<int>[1, 2, 3, 4]);
    Uint8List? pickedBytes;
    String? pickedName;

    final DatabaseExportService service = DatabaseExportService(
      readDatabaseBytes: () async => expectedBytes,
      saveFilePicker:
          ({
            String? dialogTitle,
            String? fileName,
            required Uint8List bytes,
          }) async {
            pickedBytes = bytes;
            pickedName = fileName;
            return '/document/primary:Documents/mwht_db1.db';
          },
    );

    final String? result = await service.exportDatabase();

    expect(result, '/document/primary:Documents/mwht_db1.db');
    expect(pickedBytes, same(expectedBytes));
    expect(pickedName, DatabaseExportService.defaultFileName);
  });

  test('cancelled save picker reports no exported path', () async {
    final DatabaseExportService service = DatabaseExportService(
      readDatabaseBytes: () async => Uint8List(0),
      saveFilePicker:
          ({
            String? dialogTitle,
            String? fileName,
            required Uint8List bytes,
          }) async => null,
    );

    expect(await service.exportDatabase(), isNull);
  });
}
