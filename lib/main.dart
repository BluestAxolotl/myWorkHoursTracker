import 'package:flutter/material.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'create_job_profile_page.dart';
import 'database_export_service.dart';
import 'database_import_service.dart';
import 'job_profile.dart';
import 'job_profile_database.dart';
import 'job_profile_details_page.dart';
import 'security_gate.dart';

// A list of options for each app setting
const List<String> _dateFormats = <String>[
  'MM/DD/YYYY',
  'DD/MM/YYYY',
  'YYYY-MM-DD',
];

const List<String> _timeFormats = <String>['12 hr', '24 hr'];
const int _defaultThemeSeedColor = 0xFF3F51B5;
const String _creditsCurrency = 'credits';
const List<String> _currencySymbols = <String>[
  r'$', // r (raw string) escapes the dollar sign
  '€',
  '£',
  '¥',
  '₹',
  '₩',
  '₱',
  '₽',
  '฿',
  '₫',
  '₴',
  '₦',
  '₪',
  _creditsCurrency,
];

void main() {
  runApp(const MyApp());
}

class AppSettings {
  const AppSettings({
    required this.dateFormat,
    required this.timeFormat,
    required this.currencySymbol,
    this.themeSeedColor = _defaultThemeSeedColor,
    this.isDarkMode = false,
  });

  final String dateFormat;
  final String timeFormat;
  final String currencySymbol;
  final int themeSeedColor;
  final bool isDarkMode;
  String get currencyDisplaySymbol =>
      currencySymbol == _creditsCurrency ? '' : currencySymbol;

  static const AppSettings fallback = AppSettings(
    dateFormat: 'MM/DD/YYYY',
    timeFormat: '12 hr',
    currencySymbol: r'$',
  );
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  AppSettings _themeSettings = AppSettings.fallback;

  void _updateThemeSettings(AppSettings settings) {
    setState(() {
      _themeSettings = settings;
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Work Hours Tracker',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Color(_themeSettings.themeSeedColor),
          brightness: _themeSettings.isDarkMode
              ? Brightness.dark
              : Brightness.light,
        ),
      ),
      home: SecurityGate(
        child: HomeScreen(onSettingsChanged: _updateThemeSettings),
      ),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.onSettingsChanged});

  final ValueChanged<AppSettings> onSettingsChanged;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const String _dateFormatKey = 'app_settings_date_format';
  static const String _timeFormatKey = 'app_settings_time_format';
  static const String _currencySymbolKey = 'app_settings_currency_symbol';
  static const String _themeSeedColorKey = 'app_settings_theme_seed_color';
  static const String _darkModeKey = 'app_settings_dark_mode';
  static const String _jobProfileOrderKey = 'job_profile_order_v1';

  bool _isLoading = true;
  bool _isRetryingProfileLoad = false;
  bool _isRefreshingProfilePage = false;
  bool _profileLoadFailed = false;
  bool _showSettingsAsHome = false;
  AppSettings _settings = AppSettings.fallback;
  List<JobProfile> _jobProfiles = <JobProfile>[];
  int? _selectedProfileId;
  int _databaseImportRevision = 0;
  int _profilePageRefreshRevision = 0;
  @override
  void initState() {
    super.initState();
    _loadInitialState();
  }

  Future<void> _loadInitialState() async {
    AppSettings loadedSettings = AppSettings.fallback;
    bool hasInitializedSettings = false;

    try {
      // Fetching app settings from shared preferences
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? savedDateFormat = prefs.getString(_dateFormatKey);
      final String? savedTimeFormat = prefs.getString(_timeFormatKey);
      final String? savedCurrencySymbol = prefs.getString(_currencySymbolKey);
      final int? savedThemeSeedColor = prefs.getInt(_themeSeedColorKey);
      final bool? savedDarkMode = prefs.getBool(_darkModeKey);

      // True if all settings are non-null
      hasInitializedSettings =
          savedDateFormat != null &&
          savedTimeFormat != null &&
          savedCurrencySymbol != null;

      // Fill in settings that were able to be fatched, and fallback to defaults for any that were not
      loadedSettings = AppSettings(
        dateFormat: savedDateFormat ?? AppSettings.fallback.dateFormat,
        timeFormat: savedTimeFormat ?? AppSettings.fallback.timeFormat,
        currencySymbol:
            savedCurrencySymbol ?? AppSettings.fallback.currencySymbol,
        themeSeedColor:
            savedThemeSeedColor ?? AppSettings.fallback.themeSeedColor,
        isDarkMode: savedDarkMode ?? AppSettings.fallback.isDarkMode,
      );
    } catch (_) {
      // If any error occurs during loading (e.g. data corruption), fallback to defaults
      loadedSettings = AppSettings.fallback;
      hasInitializedSettings = false;
    }

    List<JobProfile> loadedProfiles = <JobProfile>[];
    bool profileLoadFailed = false;
    try {
      loadedProfiles = await JobProfileDatabase.instance.getAllJobProfiles();
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final List<String> savedOrderRaw =
          prefs.getStringList(_jobProfileOrderKey) ?? <String>[];
      final List<int> savedOrder = savedOrderRaw
          .map(int.tryParse)
          .whereType<int>()
          .toList();
      loadedProfiles = _applySavedProfileOrder(loadedProfiles, savedOrder);
    } catch (_) {
      profileLoadFailed = true;
      loadedProfiles = <JobProfile>[];
    }

    if (!mounted) {
      return;
    }
    widget.onSettingsChanged(loadedSettings);
    // Update state with loaded settings and profiles. If settings were never initialized, show settings page as home, otherwise show main screen.
    setState(() {
      _settings = loadedSettings;
      _jobProfiles = loadedProfiles;
      _profileLoadFailed = profileLoadFailed;
      _selectedProfileId = loadedProfiles.isEmpty
          ? null
          : loadedProfiles.first.id;
      // User is taken to app settings on first launch or if settings failed to load, otherwise show main screen
      _showSettingsAsHome = !hasInitializedSettings;
      _isLoading = false;
    });

    await _persistProfileOrder(loadedProfiles);
  }

  List<JobProfile> _applySavedProfileOrder(
    List<JobProfile> profiles,
    List<int> orderedIds,
  ) {
    if (profiles.isEmpty || orderedIds.isEmpty) {
      return profiles;
    }

    final Map<int, JobProfile> byId = <int, JobProfile>{
      for (final JobProfile profile in profiles)
        if (profile.id != null) profile.id!: profile,
    };

    final Set<int> seen = <int>{};
    final List<JobProfile> reordered = <JobProfile>[];

    for (final int id in orderedIds) {
      final JobProfile? profile = byId[id];
      if (profile != null) {
        reordered.add(profile);
        seen.add(id);
      }
    }

    for (final JobProfile profile in profiles) {
      final int? id = profile.id;
      if (id == null || !seen.contains(id)) {
        reordered.add(profile);
      }
    }

    return reordered;
  }

  Future<void> _persistProfileOrder(List<JobProfile> profiles) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final List<String> orderedIds = profiles
          .map((JobProfile profile) => profile.id)
          .whereType<int>()
          .map((int id) => id.toString())
          .toList();
      await prefs.setStringList(_jobProfileOrderKey, orderedIds);
    } catch (_) {
      // Best effort only; sidebar still works without persistence.
    }
  }

  Future<void> _refreshProfilesAfterDatabaseImport() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.remove(_jobProfileOrderKey);
    } catch (_) {}
    if (mounted) {
      setState(() {
        _selectedProfileId = null;
        _databaseImportRevision++;
      });
    }
    await _refreshProfilesFromDb();
  }

  Future<void> _saveSettings(AppSettings settings) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(_dateFormatKey, settings.dateFormat);
      await prefs.setString(_timeFormatKey, settings.timeFormat);
      await prefs.setString(_currencySymbolKey, settings.currencySymbol);
      await prefs.setInt(_themeSeedColorKey, settings.themeSeedColor);
      await prefs.setBool(_darkModeKey, settings.isDarkMode);
    } catch (_) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Settings could not be saved. Please try again.'),
        ),
      );
      return;
    }

    if (!mounted) {
      return;
    }
    widget.onSettingsChanged(settings);
    // Update settings in state and return to main screen if we were on the settings page as home
    setState(() {
      _settings = settings;
      _showSettingsAsHome = false;
    });
  }

  Future<void> _refreshProfilesFromDb() async {
    try {
      final List<JobProfile> profilesFromDb = await JobProfileDatabase.instance
          .getAllJobProfiles();
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final List<String> savedOrderRaw =
          prefs.getStringList(_jobProfileOrderKey) ?? <String>[];
      final List<int> savedOrder = savedOrderRaw
          .map(int.tryParse)
          .whereType<int>()
          .toList();
      final List<JobProfile> profiles = _applySavedProfileOrder(
        profilesFromDb,
        savedOrder,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _jobProfiles = profiles;
        _profileLoadFailed = false;
        if (_jobProfiles.isEmpty) {
          _selectedProfileId = null;
          return;
        }
        final bool selectedExists = _jobProfiles.any(
          (JobProfile p) => p.id == _selectedProfileId,
        );
        if (!selectedExists) {
          _selectedProfileId = _jobProfiles.first.id;
        }
      });
      await _persistProfileOrder(profiles);
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _profileLoadFailed = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not load job profiles from local database.'),
        ),
      );
    }
  }

  Future<void> _retryLoadingProfiles() async {
    if (_isRetryingProfileLoad) {
      return;
    }

    setState(() {
      _isRetryingProfileLoad = true;
    });
    try {
      await _refreshProfilesFromDb();
    } finally {
      if (mounted) {
        setState(() {
          _isRetryingProfileLoad = false;
        });
      }
    }
  }

  Future<void> _refreshProfilePage() async {
    if (_isRefreshingProfilePage) {
      return;
    }

    setState(() {
      _isRefreshingProfilePage = true;
    });
    try {
      await _refreshProfilesFromDb();
      if (mounted) {
        setState(() {
          _profilePageRefreshRevision++;
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isRefreshingProfilePage = false;
        });
      }
    }
  }

  Future<void> _openCreateJobProfile() async {
    final JobProfile? created = await Navigator.of(context).push<JobProfile>(
      MaterialPageRoute<JobProfile>(
        builder: (BuildContext context) => const CreateJobProfilePage(),
      ),
    );

    if (created == null) {
      return;
    }

    await _refreshProfilesFromDb();

    if (!mounted) {
      return;
    }

    setState(() {
      _selectedProfileId = created.id;
    });
  }

  Future<void> _openEditJobProfile(JobProfile profile) async {
    final int? id = profile.id;
    if (id == null) {
      return;
    }

    final JobProfile? updated = await Navigator.of(context).push<JobProfile>(
      MaterialPageRoute<JobProfile>(
        builder: (BuildContext context) =>
            CreateJobProfilePage(initialProfile: profile),
      ),
    );

    if (updated == null) {
      return;
    }

    await _refreshProfilesFromDb();

    if (!mounted) {
      return;
    }

    setState(() {
      _selectedProfileId = updated.id;
    });
  }

  Future<void> _deleteProfileById(int id) async {
    final int index = _jobProfiles.indexWhere(
      (JobProfile profile) => profile.id == id,
    );
    if (index == -1) {
      return;
    }

    try {
      await JobProfileDatabase.instance.deleteJobProfile(id);
      await _refreshProfilesFromDb();
    } catch (_) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not delete profile.')),
      );
    }
  }

  Future<void> _confirmAndDeleteProfile(JobProfile profile) async {
    final int? id = profile.id;
    if (id == null) {
      return;
    }

    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('Delete job profile?'),
          content: Text(
            'Delete "${profile.name}" and all associated work sessions?',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );

    if (confirmed == true) {
      await _deleteProfileById(id);
    }
  }

  Future<void> _reorderSidebarProfiles(int oldIndex, int newIndex) async {
    final int targetIndex = newIndex > oldIndex ? newIndex - 1 : newIndex;
    if (oldIndex == targetIndex ||
        oldIndex < 0 ||
        targetIndex < 0 ||
        oldIndex >= _jobProfiles.length ||
        targetIndex >= _jobProfiles.length) {
      return;
    }

    setState(() {
      final JobProfile moved = _jobProfiles.removeAt(oldIndex);
      _jobProfiles.insert(targetIndex, moved);
    });

    await _persistProfileOrder(_jobProfiles);
  }

  // Opens the settings page and waits for it to pop with updated settings, then saves those settings if they are not null.
  Future<void> _openSettingsPage() async {
    final AppSettings? savedSettings = await Navigator.of(context)
        .push<AppSettings>(
          MaterialPageRoute<AppSettings>(
            builder: (BuildContext context) => SettingsPage(
              initialSettings: _settings,
              onDatabaseImported: _refreshProfilesAfterDatabaseImport,
            ),
          ),
        );

    if (savedSettings == null) {
      return;
    }

    await _saveSettings(savedSettings);
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (_showSettingsAsHome) {
      return SettingsPage(
        initialSettings: _settings,
        onSavedInline: (AppSettings settings) async {
          await _saveSettings(settings);
        },
        onDatabaseImported: _refreshProfilesAfterDatabaseImport,
      );
    }

    final JobProfile? selectedProfile = _selectedProfileId == null
        ? null
        : _jobProfiles
              .where((JobProfile profile) => profile.id == _selectedProfileId)
              .cast<JobProfile?>()
              .firstOrNull;

    // Long form page title is job profile name but app name otherwise
    final String pageTitle = selectedProfile?.name ?? 'Work Hours Tracker';

    return Scaffold(
      appBar: AppBar(title: Text(pageTitle)),
      drawer: Drawer(
        child: SafeArea(
          child: Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        const Expanded(
                          child: Text(
                            'Job Profiles',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'App Settings',
                          onPressed: () {
                            Navigator.of(context).pop();
                            _openSettingsPage();
                          },
                          icon: const Icon(Icons.settings),
                        ),
                      ],
                    ),
                    // Show drag to reorder hint if there are multiple profiles
                    if (_jobProfiles.length > 1)
                      const Padding(
                        padding: EdgeInsets.only(left: 2, top: 2),
                        child: Text(
                          'Drag profile rows to reorder',
                          style: TextStyle(fontSize: 12, color: Colors.black54),
                        ),
                      ),
                    if (_jobProfiles.isNotEmpty)
                      const Padding(
                        padding: EdgeInsets.only(left: 2, top: 2),
                        child: Text(
                          'Swipe right to edit, left to delete',
                          style: TextStyle(fontSize: 12, color: Colors.black54),
                        ),
                      ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: SlidableAutoCloseBehavior(
                  closeWhenTapped: true,
                  child: ReorderableListView.builder(
                    buildDefaultDragHandles: false,
                    itemCount: _jobProfiles.length,
                    onReorder: _reorderSidebarProfiles,
                    itemBuilder: (BuildContext context, int index) {
                      final JobProfile profile = _jobProfiles[index];
                      final int? profileId = profile.id;

                      final Widget listTile = ListTile(
                        selected: _selectedProfileId == profile.id,
                        title: Text(profile.name),
                        onTap: () {
                          setState(() {
                            _selectedProfileId = profile.id;
                          });
                          Navigator.of(context).pop();
                        },
                        trailing: ReorderableDragStartListener(
                          index: index,
                          child: const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 8),
                            child: Icon(Icons.drag_handle),
                          ),
                        ),
                      );

                      if (profileId == null) {
                        return SizedBox(
                          key: ValueKey<int?>(profile.id),
                          child: listTile,
                        );
                      }

                      return Slidable(
                        key: ValueKey<int?>(profile.id),
                        startActionPane: ActionPane(
                          motion: const ScrollMotion(),
                          extentRatio: 0.22,
                          children: <Widget>[
                            CustomSlidableAction(
                              onPressed: (_) {
                                _openEditJobProfile(profile);
                              },
                              backgroundColor: Theme.of(
                                context,
                              ).colorScheme.primary,
                              foregroundColor: Theme.of(
                                context,
                              ).colorScheme.onPrimary,
                              padding: const EdgeInsets.all(10),
                              borderRadius: BorderRadius.circular(8),
                              child: const Center(
                                child: SizedBox.square(
                                  dimension: 24,
                                  child: Icon(Icons.edit),
                                ),
                              ),
                            ),
                          ],
                        ),
                        endActionPane: ActionPane(
                          motion: const ScrollMotion(),
                          extentRatio: 0.22,
                          children: <Widget>[
                            CustomSlidableAction(
                              onPressed: (_) {
                                _confirmAndDeleteProfile(profile);
                              },
                              backgroundColor: Theme.of(
                                context,
                              ).colorScheme.error,
                              foregroundColor: Theme.of(
                                context,
                              ).colorScheme.onError,
                              padding: const EdgeInsets.all(10),
                              borderRadius: BorderRadius.circular(8),
                              child: const Center(
                                child: SizedBox.square(
                                  dimension: 24,
                                  child: Icon(Icons.delete),
                                ),
                              ),
                            ),
                          ],
                        ),
                        child: listTile,
                      );
                    },
                  ),
                ),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.add),
                title: const Text('Create Job Profile'),
                onTap: () {
                  Navigator.of(context).pop();
                  _openCreateJobProfile();
                },
              ),
              ListTile(
                leading: const Icon(Icons.upload_file),
                title: const Text('Import Job Profile'),
                onTap: () {
                  // Placeholder for upcoming import flow.
                },
              ),
            ],
          ),
        ),
      ),
      body: _jobProfiles.isEmpty
          ? _profileLoadFailed
                ? Padding(
                    padding: const EdgeInsets.all(20),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          const Text(
                            'Could not load job profiles. Please try again.',
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 16),
                          OutlinedButton.icon(
                            onPressed: _isRetryingProfileLoad
                                ? null
                                : _retryLoadingProfiles,
                            icon: _isRetryingProfileLoad
                                ? const SizedBox.square(
                                    dimension: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.refresh),
                            label: Text(
                              _isRetryingProfileLoad ? 'Retrying...' : 'Retry',
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : const Padding(
                    padding: EdgeInsets.all(20),
                    child: Center(
                      child: Text(
                        'No job profiles yet. Open the sidebar to add one.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
          : selectedProfile == null
          ? const Padding(
              padding: EdgeInsets.all(20),
              child: Center(
                child: Text('Select a job profile from the sidebar.'),
              ),
            )
          : RefreshIndicator(
              onRefresh: _refreshProfilePage,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(20),
                child: JobProfileLongForm(
                  key: ValueKey<String>(
                    '$_databaseImportRevision-$_profilePageRefreshRevision',
                  ),
                  profile: selectedProfile,
                  appSettings: _settings,
                ),
              ),
            ),
    );
  }
}

extension _FirstOrNullExtension<T> on Iterable<T> {
  T? get firstOrNull {
    if (isEmpty) {
      return null;
    }
    return first;
  }
}

// Separate page for editing app settings, which can be used both as a standalone page or as a home screen for first time users who haven't initialized settings yet.
class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    required this.initialSettings,
    this.onSavedInline,
    this.onDatabaseImported,
  });

  final AppSettings initialSettings;
  final Future<void> Function(AppSettings settings)? onSavedInline;
  final Future<void> Function()? onDatabaseImported;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  String? _selectedDateFormat;
  String? _selectedTimeFormat;
  String? _selectedCurrency;
  late int _selectedThemeSeedColor;
  late bool _isDarkMode;
  bool _isExporting = false;
  bool _isImporting = false;

  @override
  void initState() {
    super.initState();
    _selectedDateFormat = widget.initialSettings.dateFormat;
    _selectedTimeFormat = widget.initialSettings.timeFormat;
    _selectedCurrency = widget.initialSettings.currencySymbol;
    _selectedThemeSeedColor = widget.initialSettings.themeSeedColor;
    _isDarkMode = widget.initialSettings.isDarkMode;
  }

  Future<void> _chooseAccentColor() async {
    final Color? selectedColor = await showDialog<Color>(
      context: context,
      builder: (BuildContext context) =>
          _ThemeColorPickerDialog(initialColor: Color(_selectedThemeSeedColor)),
    );
    if (selectedColor == null || !mounted) {
      return;
    }

    setState(() {
      _selectedThemeSeedColor = selectedColor.toARGB32();
    });
  }

  Future<void> _handleSave() async {
    final FormState? formState = _formKey.currentState;
    if (formState == null || !formState.validate()) {
      return;
    }

    final AppSettings updated = AppSettings(
      dateFormat: _selectedDateFormat!,
      timeFormat: _selectedTimeFormat!,
      currencySymbol: _selectedCurrency!,
      themeSeedColor: _selectedThemeSeedColor,
      isDarkMode: _isDarkMode,
    );

    if (widget.onSavedInline != null) {
      await widget.onSavedInline!(updated);
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Settings saved.')));
      return;
    }

    if (!mounted) {
      return;
    }
    Navigator.of(context).pop<AppSettings>(updated);
  }

  Future<void> _handleExportDatabase() async {
    if (_isExporting || _isImporting) {
      return;
    }

    setState(() {
      _isExporting = true;
    });

    String? exportedPath;
    Object? exportError;
    try {
      exportedPath = await DatabaseExportService().exportDatabase();
    } catch (error) {
      exportError = error;
    }

    if (!mounted) {
      return;
    }

    setState(() {
      _isExporting = false;
    });

    final String message;
    if (exportError != null) {
      message = 'Database export failed. Please try again.';
    } else if (exportedPath == null) {
      message = 'Database export cancelled.';
    } else {
      message = 'Database exported successfully.';
    }
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _handleImportDatabase() async {
    if (_isExporting || _isImporting) {
      return;
    }

    setState(() {
      _isImporting = true;
    });

    String message;
    try {
      final DatabaseImportService importService = DatabaseImportService();
      final String? sourcePath = await importService.pickDatabaseFile();
      if (sourcePath == null) {
        message = 'Database import cancelled.';
      } else {
        if (!mounted) {
          return;
        }
        final bool? confirmed = await showDialog<bool>(
          context: context,
          builder: (BuildContext dialogContext) => AlertDialog(
            title: const Text('Replace current database?'),
            content: const Text(
              'Importing this backup replaces all current job profiles and work sessions. Only a backup created by this installation can be restored.',
            ),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: const Text('Replace'),
              ),
            ],
          ),
        );

        if (confirmed != true) {
          message = 'Database import cancelled.';
        } else {
          await importService.restoreDatabase(sourcePath);
          await widget.onDatabaseImported?.call();
          message = 'Database imported successfully.';
        }
      }
    } catch (_) {
      message =
          'Database import failed. Use a valid backup created by this installation.';
    }

    if (!mounted) {
      return;
    }
    setState(() {
      _isImporting = false;
    });
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('App Settings')),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: ListView(
            children: <Widget>[
              DropdownButtonFormField<String>(
                initialValue: _selectedDateFormat,
                decoration: const InputDecoration(
                  labelText: 'Date format',
                  border: OutlineInputBorder(),
                ),
                items: _dateFormats
                    .map(
                      (String format) => DropdownMenuItem<String>(
                        value: format,
                        child: Text(format),
                      ),
                    )
                    .toList(),
                onChanged: (String? value) {
                  setState(() {
                    _selectedDateFormat = value;
                  });
                },
                validator: (String? value) {
                  if (value == null || value.isEmpty) {
                    return 'Please select a date format.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: _selectedTimeFormat,
                decoration: const InputDecoration(
                  labelText: 'Time format',
                  border: OutlineInputBorder(),
                ),
                items: _timeFormats
                    .map(
                      (String format) => DropdownMenuItem<String>(
                        value: format,
                        child: Text(format),
                      ),
                    )
                    .toList(),
                onChanged: (String? value) {
                  setState(() {
                    _selectedTimeFormat = value;
                  });
                },
                validator: (String? value) {
                  if (value == null || value.isEmpty) {
                    return 'Please select a time format.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              FormField<String>(
                initialValue: _selectedCurrency,
                validator: (String? value) {
                  if (value == null || value.isEmpty) {
                    return 'Please select a currency.';
                  }
                  return null;
                },
                builder: (FormFieldState<String> field) {
                  return Autocomplete<String>(
                    initialValue: TextEditingValue(text: field.value ?? ''),
                    optionsBuilder: (TextEditingValue textEditingValue) {
                      final String query = textEditingValue.text.trim();
                      if (query.isEmpty) {
                        return _currencySymbols;
                      }
                      return _currencySymbols.where((String symbol) {
                        return symbol.contains(query);
                      });
                    },
                    displayStringForOption: (String option) => option,
                    onSelected: (String selection) {
                      setState(() {
                        _selectedCurrency = selection;
                      });
                      field.didChange(selection);
                    },
                    fieldViewBuilder:
                        (
                          BuildContext context,
                          TextEditingController textEditingController,
                          FocusNode focusNode,
                          VoidCallback onFieldSubmitted,
                        ) {
                          return TextFormField(
                            controller: textEditingController,
                            focusNode: focusNode,
                            decoration: InputDecoration(
                              labelText: 'Currency',
                              border: const OutlineInputBorder(),
                              suffixIcon: IconButton(
                                tooltip: 'Show currency options',
                                onPressed: () {
                                  FocusScope.of(
                                    context,
                                  ).requestFocus(focusNode);
                                },
                                icon: const Icon(Icons.arrow_drop_down),
                              ),
                            ),
                            onChanged: (String value) {
                              if (value != field.value) {
                                setState(() {
                                  _selectedCurrency = null;
                                });
                                field.didChange(null);
                              }
                            },
                            onFieldSubmitted: (_) => onFieldSubmitted(),
                          );
                        },
                    optionsViewBuilder:
                        (
                          BuildContext context,
                          AutocompleteOnSelected<String> onSelected,
                          Iterable<String> options,
                        ) {
                          return Align(
                            alignment: Alignment.topLeft,
                            child: Material(
                              elevation: 4,
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxHeight: 220,
                                ),
                                child: ListView.builder(
                                  padding: EdgeInsets.zero,
                                  itemCount: options.length,
                                  itemBuilder:
                                      (BuildContext context, int index) {
                                        final String option = options.elementAt(
                                          index,
                                        );
                                        return ListTile(
                                          title: Text(option),
                                          onTap: () => onSelected(option),
                                        );
                                      },
                                ),
                              ),
                            ),
                          );
                        },
                  );
                },
              ),
              const SizedBox(height: 24),
              Text(
                'Customize UI Color Theme',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                key: const ValueKey<String>('theme_color_button'),
                onPressed: _chooseAccentColor,
                icon: Icon(
                  Icons.palette_outlined,
                  color: Color(_selectedThemeSeedColor),
                ),
                label: Text(
                  'Choose accent color  #${_selectedThemeSeedColor.toRadixString(16).substring(2).toUpperCase()}',
                ),
              ),
              const SizedBox(height: 12),
              SegmentedButton<bool>(
                segments: const <ButtonSegment<bool>>[
                  ButtonSegment<bool>(
                    value: false,
                    label: Text('Light Mode'),
                    icon: Icon(Icons.light_mode),
                  ),
                  ButtonSegment<bool>(
                    value: true,
                    label: Text('Dark Mode'),
                    icon: Icon(Icons.dark_mode),
                  ),
                ],
                selected: <bool>{_isDarkMode},
                onSelectionChanged: (Set<bool> selection) {
                  setState(() {
                    _isDarkMode = selection.single;
                  });
                },
              ),
              const SizedBox(height: 24),
              OutlinedButton.icon(
                onPressed: _isExporting || _isImporting
                    ? null
                    : _handleImportDatabase,
                icon: _isImporting
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.upload_file),
                label: Text(
                  _isImporting ? 'Importing database...' : 'Import Database',
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _isExporting || _isImporting
                    ? null
                    : _handleExportDatabase,
                icon: _isExporting
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.download),
                label: Text(
                  _isExporting ? 'Exporting database...' : 'Export Database',
                ),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _handleSave,
                child: const Text('Save Settings'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ThemeColorPickerDialog extends StatefulWidget {
  const _ThemeColorPickerDialog({required this.initialColor});

  final Color initialColor;

  @override
  State<_ThemeColorPickerDialog> createState() =>
      _ThemeColorPickerDialogState();
}

class _ThemeColorPickerDialogState extends State<_ThemeColorPickerDialog> {
  late HSVColor _selectedColor;

  @override
  void initState() {
    super.initState();
    _selectedColor = HSVColor.fromColor(widget.initialColor);
  }

  @override
  Widget build(BuildContext context) {
    final Color color = _selectedColor.toColor();
    final String hexColor = color
        .toARGB32()
        .toRadixString(16)
        .substring(2)
        .toUpperCase();

    return AlertDialog(
      title: const Text('Choose accent color'),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Row(
              children: <Widget>[
                CircleAvatar(backgroundColor: color, radius: 20),
                const SizedBox(width: 12),
                Text('#$hexColor'),
              ],
            ),
            const SizedBox(height: 16),
            _SaturationValuePicker(
              key: const ValueKey<String>('theme_color_sv_picker'),
              color: _selectedColor,
              onChanged: (HSVColor color) {
                setState(() {
                  _selectedColor = color;
                });
              },
            ),
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                const Text('Hue'),
                Expanded(
                  child: Stack(
                    alignment: Alignment.center,
                    children: <Widget>[
                      Positioned(
                        left: 12,
                        right: 12,
                        child: Container(
                          height: 6,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(3),
                            gradient: const LinearGradient(
                              colors: <Color>[
                                Colors.red,
                                Colors.yellow,
                                Colors.green,
                                Colors.cyan,
                                Colors.blue,
                                Color(0xFFFF00FF),
                                Colors.red,
                              ],
                            ),
                          ),
                        ),
                      ),
                      SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          activeTrackColor: Colors.transparent,
                          inactiveTrackColor: Colors.transparent,
                          thumbColor: color,
                        ),
                        child: Slider(
                          key: const ValueKey<String>('theme_color_hue_slider'),
                          value: _selectedColor.hue
                              .clamp(0.0, 360.0)
                              .toDouble(),
                          min: 0,
                          max: 360,
                          divisions: 360,
                          onChanged: (double hue) {
                            setState(() {
                              _selectedColor = _selectedColor.withHue(hue);
                            });
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop<Color>(color),
          child: const Text('Use Color'),
        ),
      ],
    );
  }
}

class _SaturationValuePicker extends StatelessWidget {
  const _SaturationValuePicker({
    super.key,
    required this.color,
    required this.onChanged,
  });

  final HSVColor color;
  final ValueChanged<HSVColor> onChanged;

  HSVColor _colorAt(Offset position, Size size) {
    final double saturation = (position.dx / size.width)
        .clamp(0.0, 1.0)
        .toDouble();
    final double value = (1 - position.dy / size.height)
        .clamp(0.0, 1.0)
        .toDouble();
    return color.withSaturation(saturation).withValue(value);
  }

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 2,
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final Size size = constraints.biggest;
          return ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (TapDownDetails details) {
                onChanged(_colorAt(details.localPosition, size));
              },
              onPanDown: (DragDownDetails details) {
                onChanged(_colorAt(details.localPosition, size));
              },
              onPanUpdate: (DragUpdateDetails details) {
                onChanged(_colorAt(details.localPosition, size));
              },
              child: CustomPaint(
                painter: _SaturationValuePickerPainter(color),
                child: const SizedBox.expand(),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _SaturationValuePickerPainter extends CustomPainter {
  const _SaturationValuePickerPainter(this.color);

  final HSVColor color;

  @override
  void paint(Canvas canvas, Size size) {
    final Rect rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()..color = HSVColor.fromAHSV(1, color.hue, 1, 1).toColor(),
    );
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          colors: <Color>[Colors.white, Colors.transparent],
        ).createShader(rect),
    );
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[Colors.transparent, Colors.black],
        ).createShader(rect),
    );

    final Offset selector = Offset(
      color.saturation * size.width,
      (1 - color.value) * size.height,
    );
    canvas.drawCircle(
      selector,
      8,
      Paint()
        ..color = Colors.black
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    canvas.drawCircle(
      selector,
      6,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_SaturationValuePickerPainter oldDelegate) {
    return oldDelegate.color != color;
  }
}
