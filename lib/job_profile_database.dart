import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:sqflite_sqlcipher/sqflite.dart';

import 'database_key_manager.dart';
import 'job_profile.dart';
import 'work_session.dart';

class JobProfileDatabase {
  JobProfileDatabase._();

  static final JobProfileDatabase instance = JobProfileDatabase._();

  static const String _databaseName = 'work_hours_tracker.db';
  static const String _jobProfilesTable = 'job_profiles';
  static const String _workSessionsTable = 'work_sessions';
  static const String _tempWorkSessionsTable = 'temp_work_sessions';
  static const int _databaseVersion = 5;

  Database? _database;

  Future<Database> get database async {
    if (_database != null) {
      return _database!;
    }

    final String dbDirectory = await getDatabasesPath();
    final String path = p.join(dbDirectory, _databaseName);
    String? password;
    try {
      password = await DatabaseKeyManager.getDatabasePassword();
      // SQLCipher initialization hook: the resolved password is supplied here when the database connection is opened.
      _database = await _openDatabaseAtPath(path, password);
      await _validateOpenedDatabase(_database!);
    } on DatabaseException {
      if (await databaseExists(path)) {
        await _quarantineUnreadableDatabase(path);
        await DatabaseKeyManager.clearStoredDatabasePassword();
        final String freshPassword =
            await DatabaseKeyManager.getDatabasePassword();
        _database = await _openDatabaseAtPath(path, freshPassword);
        await _validateOpenedDatabase(_database!);
      } else {
        rethrow;
      }
    } finally {
      password = null;
    }
    return _database!;
  }

  Future<String> get databasePath async {
    final String dbDirectory = await getDatabasesPath();
    return p.join(dbDirectory, _databaseName);
  }

  Future<Uint8List> readDatabaseBytes() async {
    final String sourcePath = await databasePath;
    await database;
    await closeDatabase();
    try {
      return await File(sourcePath).readAsBytes();
    } finally {
      await database;
    }
  }

  Future<void> importDatabaseFrom(String sourcePath) async {
    final String targetPath = await databasePath;
    final String absoluteSource = p.normalize(p.absolute(sourcePath));
    final String absoluteTarget = p.normalize(p.absolute(targetPath));
    if (p.equals(absoluteSource, absoluteTarget)) {
      throw ArgumentError('The selected file is the active database.');
    }

    final File sourceFile = File(sourcePath);
    if (!await sourceFile.exists()) {
      throw FileSystemException(
        'The selected database file does not exist.',
        sourcePath,
      );
    }

    await database;
    final String password = await DatabaseKeyManager.getDatabasePassword();
    final String suffix = DateTime.now().microsecondsSinceEpoch.toString();
    final File stagedFile = File('$targetPath.import_$suffix');
    final File rollbackFile = File('$targetPath.rollback_$suffix');
    bool replacementStarted = false;

    try {
      await sourceFile.copy(stagedFile.path);
      final Database stagedDatabase = await openDatabase(
        stagedFile.path,
        password: password,
        readOnly: true,
      );
      try {
        await _validateImportedDatabase(stagedDatabase);
      } finally {
        await stagedDatabase.close();
      }

      await closeDatabase();
      await File(targetPath).copy(rollbackFile.path);
      replacementStarted = true;
      await stagedFile.copy(targetPath);

      final Database importedDatabase = await _openDatabaseAtPath(
        targetPath,
        password,
      );
      try {
        await _validateImportedDatabase(importedDatabase);
      } catch (_) {
        await importedDatabase.close();
        rethrow;
      }
      _database = importedDatabase;
    } catch (_) {
      if (replacementStarted && await rollbackFile.exists()) {
        await closeDatabase();
        await rollbackFile.copy(targetPath);
        await database;
      }
      rethrow;
    } finally {
      if (await stagedFile.exists()) {
        await stagedFile.delete();
      }
      if (await rollbackFile.exists()) {
        await rollbackFile.delete();
      }
    }
  }

  Future<void> closeDatabase() async {
    final Database? db = _database;
    _database = null;
    if (db != null && db.isOpen) {
      await db.close();
    }
  }

  Future<void> _validateOpenedDatabase(Database db) async {
    await db.rawQuery('SELECT 1;');
  }

  Future<Database> _openDatabaseAtPath(String path, String password) {
    return openDatabase(
      path,
      password: password,
      version: _databaseVersion,
      onCreate: (Database db, int version) async {
        await _createSchema(db);
      },
      onUpgrade: (Database db, int oldVersion, int newVersion) async {
        await _upgradeSchema(db, oldVersion, newVersion);
      },
      onOpen: (Database db) async {
        await db.execute('PRAGMA foreign_keys = ON;');
      },
    );
  }

  Future<void> _validateImportedDatabase(Database db) async {
    await _validateOpenedDatabase(db);
    final List<Map<String, Object?>> tables = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table';",
    );
    final Set<String> tableNames = tables
        .map((Map<String, Object?> row) => row['name'])
        .whereType<String>()
        .toSet();
    const Set<String> requiredTables = <String>{
      _jobProfilesTable,
      _workSessionsTable,
      _tempWorkSessionsTable,
    };
    if (!tableNames.containsAll(requiredTables)) {
      throw const FormatException(
        'The selected file is not a work-hours database.',
      );
    }

    final List<Map<String, Object?>> integrity = await db.rawQuery(
      'PRAGMA integrity_check;',
    );
    if (integrity.isEmpty || integrity.first.values.first != 'ok') {
      throw const FormatException(
        'The selected database failed its integrity check.',
      );
    }
  }

  Future<void> _quarantineUnreadableDatabase(String path) async {
    final File databaseFile = File(path);
    if (!await databaseFile.exists()) {
      return;
    }

    final String backupPath =
        '$path.unreadable_${DateTime.now().millisecondsSinceEpoch}';
    try {
      await databaseFile.rename(backupPath);
    } on FileSystemException {
      await databaseFile.delete();
    }
  }

  Future<void> _createSchema(Database db) async {
    await db.execute('''
      CREATE TABLE $_jobProfilesTable (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        pay_rate TEXT NOT NULL,
        pay_period TEXT NOT NULL,
        pay_period_end_day_of_week TEXT,
        pay_period_end_day_of_month INTEGER,
        overtime_paid INTEGER NOT NULL,
        overtime_mode TEXT,
        overtime_threshold_hours INTEGER,
        overtime_multiplier TEXT,
        created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
      )
    ''');

    await db.execute('''
      CREATE TABLE $_workSessionsTable (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        job_profile_id INTEGER NOT NULL,
        session_date TEXT NOT NULL,
        pay_rate TEXT NOT NULL,
        clock_in_time TEXT,
        clock_out_time TEXT,
        break_count INTEGER NOT NULL DEFAULT 0,
        break1_start_time TEXT,
        break1_end_time TEXT,
        break2_start_time TEXT,
        break2_end_time TEXT,
        break3_start_time TEXT,
        break3_end_time TEXT,
        break4_start_time TEXT,
        break4_end_time TEXT,
        break5_start_time TEXT,
        break5_end_time TEXT,
        has_lunch INTEGER NOT NULL DEFAULT 0,
        lunch_start_time TEXT,
        lunch_end_time TEXT,
        note TEXT,
        created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
        FOREIGN KEY(job_profile_id) REFERENCES $_jobProfilesTable(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE $_tempWorkSessionsTable (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        job_profile_id INTEGER NOT NULL UNIQUE,
        session_date TEXT NOT NULL,
        pay_rate TEXT NOT NULL,
        clock_in_time TEXT,
        clock_out_time TEXT,
        break_count INTEGER NOT NULL DEFAULT 0,
        break1_start_time TEXT,
        break1_end_time TEXT,
        break2_start_time TEXT,
        break2_end_time TEXT,
        break3_start_time TEXT,
        break3_end_time TEXT,
        break4_start_time TEXT,
        break4_end_time TEXT,
        break5_start_time TEXT,
        break5_end_time TEXT,
        has_lunch INTEGER NOT NULL DEFAULT 0,
        lunch_start_time TEXT,
        lunch_end_time TEXT,
        note TEXT,
        updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
        FOREIGN KEY(job_profile_id) REFERENCES $_jobProfilesTable(id) ON DELETE CASCADE
      )
    ''');
  }

  Future<void> _upgradeSchema(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    if (oldVersion < 4) {
      // Migrate job_profiles table: rename pay_day_* columns to pay_period_end_*
      await db.execute('''
        CREATE TABLE ${_jobProfilesTable}_new (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          name TEXT NOT NULL,
          pay_rate TEXT NOT NULL,
          pay_period TEXT NOT NULL,
          pay_period_end_day_of_week TEXT,
          pay_period_end_day_of_month INTEGER,
          overtime_paid INTEGER NOT NULL,
          overtime_mode TEXT,
          overtime_threshold_hours INTEGER,
          overtime_multiplier TEXT,
          created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
        )
      ''');

      // Copy data from old table, mapping old column names to new ones
      await db.execute('''
        INSERT INTO ${_jobProfilesTable}_new (
          id, name, pay_rate, pay_period, 
          pay_period_end_day_of_week, pay_period_end_day_of_month,
          overtime_paid, overtime_mode, overtime_threshold_hours, 
          overtime_multiplier, created_at
        )
        SELECT 
          id, name, pay_rate, pay_period,
          pay_day_of_week, pay_day_of_month,
          overtime_paid, overtime_mode, overtime_threshold_hours,
          overtime_multiplier, created_at
        FROM $_jobProfilesTable
      ''');

      // Drop old table and rename new one
      await db.execute('DROP TABLE $_jobProfilesTable');
      await db.execute(
        'ALTER TABLE ${_jobProfilesTable}_new RENAME TO $_jobProfilesTable',
      );

      // Recreate other tables
      await db.execute('DROP TABLE IF EXISTS $_tempWorkSessionsTable');
      await db.execute('DROP TABLE IF EXISTS $_workSessionsTable');

      await db.execute('''
        CREATE TABLE $_workSessionsTable (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          job_profile_id INTEGER NOT NULL,
          session_date TEXT NOT NULL,
          clock_in_time TEXT,
          clock_out_time TEXT,
          break_count INTEGER NOT NULL DEFAULT 0,
          break1_start_time TEXT,
          break1_end_time TEXT,
          break2_start_time TEXT,
          break2_end_time TEXT,
          break3_start_time TEXT,
          break3_end_time TEXT,
          break4_start_time TEXT,
          break4_end_time TEXT,
          break5_start_time TEXT,
          break5_end_time TEXT,
          has_lunch INTEGER NOT NULL DEFAULT 0,
          lunch_start_time TEXT,
          lunch_end_time TEXT,
          note TEXT,
          created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
          FOREIGN KEY(job_profile_id) REFERENCES $_jobProfilesTable(id) ON DELETE CASCADE
        )
      ''');

      await db.execute('''
        CREATE TABLE $_tempWorkSessionsTable (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          job_profile_id INTEGER NOT NULL UNIQUE,
          session_date TEXT NOT NULL,
          clock_in_time TEXT,
          clock_out_time TEXT,
          break_count INTEGER NOT NULL DEFAULT 0,
          break1_start_time TEXT,
          break1_end_time TEXT,
          break2_start_time TEXT,
          break2_end_time TEXT,
          break3_start_time TEXT,
          break3_end_time TEXT,
          break4_start_time TEXT,
          break4_end_time TEXT,
          break5_start_time TEXT,
          break5_end_time TEXT,
          has_lunch INTEGER NOT NULL DEFAULT 0,
          lunch_start_time TEXT,
          lunch_end_time TEXT,
          note TEXT,
          updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
          FOREIGN KEY(job_profile_id) REFERENCES $_jobProfilesTable(id) ON DELETE CASCADE
        )
      ''');
    }

    if (oldVersion < 5) {
      await db.execute(
        "ALTER TABLE $_workSessionsTable ADD COLUMN pay_rate TEXT NOT NULL DEFAULT '0.00'",
      );
      await db.execute(
        "ALTER TABLE $_tempWorkSessionsTable ADD COLUMN pay_rate TEXT NOT NULL DEFAULT '0.00'",
      );
      await db.execute('''
        UPDATE $_workSessionsTable
        SET pay_rate = COALESCE(
          (SELECT pay_rate FROM $_jobProfilesTable
           WHERE $_jobProfilesTable.id = $_workSessionsTable.job_profile_id),
          '0.00'
        )
      ''');
      await db.execute('''
        UPDATE $_tempWorkSessionsTable
        SET pay_rate = COALESCE(
          (SELECT pay_rate FROM $_jobProfilesTable
           WHERE $_jobProfilesTable.id = $_tempWorkSessionsTable.job_profile_id),
          '0.00'
        )
      ''');
    }

    if (newVersion > _databaseVersion) {
      return;
    }
  }

  Future<List<JobProfile>> getAllJobProfiles() async {
    final Database db = await database;
    final List<Map<String, Object?>> rows = await db.query(
      _jobProfilesTable,
      orderBy: 'id ASC',
    );
    return rows.map(JobProfile.fromMap).toList();
  }

  Future<int> createJobProfile(JobProfile profile) async {
    final Database db = await database;
    return db.insert(_jobProfilesTable, profile.toMap());
  }

  Future<int> updateJobProfile(JobProfile profile) async {
    final int? id = profile.id;
    if (id == null) {
      throw ArgumentError('Cannot update a job profile without an id.');
    }

    final Database db = await database;
    return db.update(
      _jobProfilesTable,
      profile.toMap(),
      where: 'id = ?',
      whereArgs: <Object>[id],
    );
  }

  Future<int> updateJobProfileAndApplyPayRate({
    required JobProfile profile,
    required DateTime effectiveFrom,
  }) async {
    final int? id = profile.id;
    if (id == null) {
      throw ArgumentError('Cannot update a job profile without an id.');
    }

    final Database db = await database;
    final String effectiveDate = formatDateOnly(effectiveFrom);
    return db.transaction<int>((Transaction txn) async {
      final int profileRows = await txn.update(
        _jobProfilesTable,
        profile.toMap(),
        where: 'id = ?',
        whereArgs: <Object>[id],
      );
      if (profileRows == 0) {
        return 0;
      }

      final Map<String, Object?> rate = <String, Object?>{
        'pay_rate': profile.payRate.toStringAsFixed(2),
      };
      await txn.update(
        _workSessionsTable,
        rate,
        where: 'job_profile_id = ? AND session_date >= ?',
        whereArgs: <Object>[id, effectiveDate],
      );
      await txn.update(
        _tempWorkSessionsTable,
        rate,
        where: 'job_profile_id = ? AND session_date >= ?',
        whereArgs: <Object>[id, effectiveDate],
      );

      return profileRows;
    });
  }

  Future<JobProfile?> getJobProfileById(int id) async {
    final Database db = await database;
    final List<Map<String, Object?>> rows = await db.query(
      _jobProfilesTable,
      where: 'id = ?',
      whereArgs: <Object>[id],
      limit: 1,
    );
    return rows.isEmpty ? null : JobProfile.fromMap(rows.first);
  }

  Future<int> deleteJobProfile(int id) async {
    final Database db = await database;
    return db.transaction<int>((Transaction txn) async {
      await txn.delete(
        _tempWorkSessionsTable,
        where: 'job_profile_id = ?',
        whereArgs: <Object>[id],
      );
      await txn.delete(
        _workSessionsTable,
        where: 'job_profile_id = ?',
        whereArgs: <Object>[id],
      );
      return txn.delete(
        _jobProfilesTable,
        where: 'id = ?',
        whereArgs: <Object>[id],
      );
    });
  }

  Future<int> deleteFinalizedWorkSession(int id) async {
    final Database db = await database;
    return db.delete(
      _workSessionsTable,
      where: 'id = ?',
      whereArgs: <Object>[id],
    );
  }

  Future<bool> hasOpenWorkSessionDraft(int jobProfileId) async {
    final Database db = await database;
    final int? count = Sqflite.firstIntValue(
      await db.rawQuery(
        'SELECT COUNT(*) FROM $_tempWorkSessionsTable WHERE job_profile_id = ?',
        <Object>[jobProfileId],
      ),
    );
    return (count ?? 0) > 0;
  }

  Future<WorkSession?> getOpenWorkSessionDraft(int jobProfileId) async {
    final Database db = await database;
    final List<Map<String, Object?>> rows = await db.query(
      _tempWorkSessionsTable,
      where: 'job_profile_id = ?',
      whereArgs: <Object>[jobProfileId],
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    return WorkSession.fromMap(rows.first);
  }

  Future<WorkSession?> getMostRecentFinalizedWorkSession(
    int jobProfileId,
  ) async {
    final Database db = await database;
    final List<Map<String, Object?>> rows = await db.query(
      _workSessionsTable,
      where: 'job_profile_id = ?',
      whereArgs: <Object>[jobProfileId],
      orderBy: 'session_date DESC, id DESC',
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    return WorkSession.fromMap(rows.first);
  }

  Future<List<WorkSession>> getFinalizedWorkSessionsForProfile(
    int jobProfileId,
  ) async {
    final Database db = await database;
    final List<Map<String, Object?>> rows = await db.query(
      _workSessionsTable,
      where: 'job_profile_id = ?',
      whereArgs: <Object>[jobProfileId],
      orderBy: 'session_date DESC, id DESC',
    );
    return rows.map(WorkSession.fromMap).toList();
  }

  Future<void> saveOpenWorkSessionDraft(WorkSession session) async {
    final Database db = await database;
    final Map<String, Object?> values = session.toMap()
      ..remove('id')
      ..['updated_at'] = DateTime.now().toIso8601String();

    await db.insert(
      _tempWorkSessionsTable,
      values,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteOpenWorkSessionDraft(int jobProfileId) async {
    final Database db = await database;
    await db.delete(
      _tempWorkSessionsTable,
      where: 'job_profile_id = ?',
      whereArgs: <Object>[jobProfileId],
    );
  }

  Future<void> insertFinalizedWorkSession(WorkSession session) async {
    final Database db = await database;
    final Map<String, Object?> values = session.toMap()..remove('id');
    await db.insert(_workSessionsTable, values);
  }

  Future<void> updateFinalizedWorkSession(WorkSession session) async {
    final Database db = await database;
    if (session.id == null) {
      throw ArgumentError('Cannot update a session without an ID');
    }
    final Map<String, Object?> values = session.toMap()..remove('id');
    await db.update(
      _workSessionsTable,
      values,
      where: 'id = ?',
      whereArgs: <Object>[session.id!],
    );
  }
}
