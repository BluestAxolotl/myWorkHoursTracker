import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:myworkhourstracker/database_export_service.dart';

void main() {
  test('nextDatabaseCopyName returns the first unused sequential name', () async {
    final Directory directory = await Directory.systemTemp.createTemp('mwht_export_test_');
    addTearDown(() => directory.delete(recursive: true));
    await File('${directory.path}${Platform.pathSeparator}mwht_db1.db').create();
    await File('${directory.path}${Platform.pathSeparator}mwht_db2').create();
    await File('${directory.path}${Platform.pathSeparator}mwht_db4.db').create();

    expect(await nextDatabaseCopyName(directory), 'mwht_db5.db');
  });

  test('nextDatabaseCopyName starts at one for an empty directory', () async {
    final Directory directory = await Directory.systemTemp.createTemp('mwht_export_test_');
    addTearDown(() => directory.delete(recursive: true));

    expect(await nextDatabaseCopyName(directory), 'mwht_db1.db');
  });
}