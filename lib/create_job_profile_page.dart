import 'dart:math';

import 'package:flutter/material.dart';

import 'job_profile.dart';
import 'job_profile_database.dart';
import 'pay_rate_validation.dart';
import 'work_session.dart';

class CreateJobProfilePage extends StatefulWidget {
  const CreateJobProfilePage({super.key, this.initialProfile});

  final JobProfile? initialProfile;

  @override
  State<CreateJobProfilePage> createState() => _CreateJobProfilePageState();
}

class _CreateJobProfilePageState extends State<CreateJobProfilePage> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _payRateController = TextEditingController();
  final TextEditingController _overtimeThresholdController =
      TextEditingController();
  final TextEditingController _overtimeMultiplierController =
      TextEditingController();
  final TextEditingController _payDayOfMonthController =
      TextEditingController();

  final FocusNode _nameFocusNode = FocusNode();

  bool _nameTouched = false;
  bool _submitAttempted = false;
  bool _isSubmitting = false;
  late DateTime _payRateEffectiveDate;

  PayPeriod? _payPeriod;
  Weekday? _payDayOfWeek;
  int? _payDayOfMonth;

  bool? _overtimePaid;
  OvertimeMode? _overtimeMode;

  bool get _isEditing => widget.initialProfile?.id != null;

  @override
  void initState() {
    super.initState();
    final DateTime now = DateTime.now();
    _payRateEffectiveDate = DateTime(now.year, now.month, now.day);
    _nameFocusNode.addListener(_handleNameBlurValidation);
    _overtimeThresholdController.addListener(_handleOvertimeThresholdChanged);
    _populateFromInitialProfile();
  }

  void _populateFromInitialProfile() {
    final JobProfile? profile = widget.initialProfile;
    if (profile == null) {
      _overtimePaid = false;
      return;
    }

    _nameController.text = profile.name;
    _payRateController.text = profile.payRate.toStringAsFixed(2);
    _payPeriod = profile.payPeriod;
    _payDayOfWeek = profile.payPeriodEndDayOfWeek;
    _payDayOfMonth = profile.payPeriodEndDayOfMonth;
    _payDayOfMonthController.text =
        profile.payPeriodEndDayOfMonth?.toString() ?? '';
    _overtimePaid = profile.overtimePaid;
    _overtimeMode = profile.payPeriod == PayPeriod.daily
        ? OvertimeMode.daily
        : profile.overtimeMode;
    _overtimeThresholdController.text =
        profile.overtimeThresholdHours?.toString() ?? '';
    _overtimeMultiplierController.text =
        profile.overtimeMultiplier?.toStringAsFixed(2) ?? '';
  }

  @override
  void dispose() {
    _overtimeThresholdController.removeListener(
      _handleOvertimeThresholdChanged,
    );
    _nameController.dispose();
    _payRateController.dispose();
    _overtimeThresholdController.dispose();
    _overtimeMultiplierController.dispose();
    _payDayOfMonthController.dispose();
    _nameFocusNode.removeListener(_handleNameBlurValidation);
    _nameFocusNode.dispose();
    super.dispose();
  }

  void _handleNameBlurValidation() {
    if (!_nameFocusNode.hasFocus) {
      setState(() {
        _nameTouched = true;
      });
    }
  }

  void _handleOvertimeThresholdChanged() {
    if (!mounted) {
      return;
    }
    setState(() {});
  }

  bool get _isPayPeriodDaily => _payPeriod == PayPeriod.daily;

  int _maxOvertimeThresholdByPayPeriod() {
    if (_payPeriod == null) {
      return 24;
    }
    return max(23, payPeriodDays(_payPeriod!) * 24);
  }

  List<String> _nameErrors() {
    final String trimmed = _nameController.text.trim();
    if (trimmed.isEmpty || trimmed.length > 30) {
      return <String>['Name should be between 1 and 30 characters.'];
    }
    return <String>[];
  }

  List<String> _payRateErrors() {
    return payRateValidationErrors(_payRateController.text);
  }

  bool get _payRateChanged {
    if (!_isEditing) {
      return false;
    }
    final double? newPayRate = double.tryParse(_payRateController.text.trim());
    return newPayRate != null &&
        newPayRate.isFinite &&
        newPayRate != widget.initialProfile!.payRate;
  }

  Future<void> _pickPayRateEffectiveDate() async {
    final DateTime now = DateTime.now();
    final DateTime today = DateTime(now.year, now.month, now.day);
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _payRateEffectiveDate,
      firstDate: DateTime(1900),
      lastDate: today,
    );
    if (picked != null) {
      setState(() {
        _payRateEffectiveDate = DateTime(picked.year, picked.month, picked.day);
      });
    }
  }

  Future<bool> _confirmPayRateChange(double newPayRate) async {
    return await showDialog<bool>(
          context: context,
          builder: (BuildContext dialogContext) => AlertDialog(
            title: const Text('Apply pay rate change?'),
            content: Text(
              'This will change the pay rate to ${newPayRate.toStringAsFixed(2)} '
              'for all work sessions dated ${formatDateOnly(_payRateEffectiveDate)} '
              'or later, including open drafts. Earlier sessions will keep their '
              'current rates. Are you sure?',
            ),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: const Text('Apply change'),
              ),
            ],
          ),
        ) ??
        false;
  }

  List<String> _payDayOfWeekErrors() {
    if (_payPeriod == null ||
        _payPeriod == PayPeriod.daily ||
        _payPeriod == PayPeriod.monthly) {
      return <String>[];
    }
    if (_payDayOfWeek == null) {
      return <String>['Please choose a pay period end day of the week.'];
    }
    return <String>[];
  }

  List<String> _payDayOfMonthErrors() {
    if (_payPeriod != PayPeriod.monthly) {
      return <String>[];
    }
    final int? day = int.tryParse(_payDayOfMonthController.text.trim());
    if (day == null || day < 1 || day > 31) {
      return <String>['Enter a day between 1 and 31.'];
    }
    return <String>[];
  }

  List<String> _overtimeModeErrors() {
    if (_overtimePaid != true) {
      return <String>[];
    }
    if (_payPeriod == null) {
      return <String>['Please choose a pay period above'];
    }
    return <String>[];
  }

  List<String> _overtimeThresholdErrors() {
    if (_overtimePaid != true || _overtimeMode == null) {
      return <String>[];
    }

    final int? threshold = int.tryParse(
      _overtimeThresholdController.text.trim(),
    );

    if (_overtimeMode == OvertimeMode.daily) {
      if (threshold == null || threshold < 1 || threshold > 23) {
        return <String>['Invalid input. Enter an integer from 1 to 23.'];
      }
      return <String>[];
    }

    final int maxHours = _maxOvertimeThresholdByPayPeriod();
    if (threshold == null || threshold < 23 || threshold > maxHours) {
      return <String>['Invalid input. Enter an integer from 23 to $maxHours.'];
    }
    return <String>[];
  }

  List<String> _overtimeMultiplierErrors() {
    if (_overtimePaid != true || _overtimeMode == null) {
      return <String>[];
    }

    final String raw = _overtimeMultiplierController.text.trim();
    final RegExp twoDecimalsPattern = RegExp(r'^\d+\.\d{2}$');
    final double? value = double.tryParse(raw);

    if (!twoDecimalsPattern.hasMatch(raw)) {
      return <String>['Enter multiplier with exactly two decimal places.'];
    }

    if (value == null || value <= 1.00 || value > 10.00) {
      return <String>['Enter a value greater than 1.00 and up to 10.00.'];
    }

    return <String>[];
  }

  bool _validateRequiredSelections() {
    final bool hasPayPeriod = _payPeriod != null;

    final bool hasValidPayDay;
    if (_payPeriod == PayPeriod.daily) {
      hasValidPayDay = true;
    } else if (_payPeriod == PayPeriod.monthly) {
      hasValidPayDay =
          _payDayOfMonth != null &&
          _payDayOfMonth! >= 1 &&
          _payDayOfMonth! <= 31;
    } else {
      hasValidPayDay = _payDayOfWeek != null;
    }

    final bool hasOvertimeChoice = _overtimePaid != null;
    final bool overtimeSelectionValid =
        _overtimePaid != true || (_isPayPeriodDaily || _overtimeMode != null);

    return hasPayPeriod &&
        hasValidPayDay &&
        hasOvertimeChoice &&
        overtimeSelectionValid;
  }

  Future<void> _handleCreate() async {
    setState(() {
      _submitAttempted = true;
      _nameTouched = true;
    });

    final bool hasNoTextErrors =
        _nameErrors().isEmpty && _payRateErrors().isEmpty;
    final bool hasNoOvertimeErrors =
        _overtimeModeErrors().isEmpty &&
        _overtimeThresholdErrors().isEmpty &&
        _overtimeMultiplierErrors().isEmpty;
    final bool hasAllSelections = _validateRequiredSelections();

    if (!hasNoTextErrors || !hasAllSelections || !hasNoOvertimeErrors) {
      if (!mounted) {
        return;
      }
      // Determine the appropriate error message
      final String errorMessage =
          !hasAllSelections && (!hasNoTextErrors || !hasNoOvertimeErrors)
          ? 'Please fill in required fields and correct errors.'
          : 'Please correct errors before submitting.';

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(errorMessage)));
      return;
    }

    final double payRate = double.parse(_payRateController.text.trim());
    if (_payRateChanged && !await _confirmPayRateChange(payRate)) {
      return;
    }

    final bool overtimePaid = _overtimePaid ?? false;
    final OvertimeMode? overtimeMode = overtimePaid
        ? (_isPayPeriodDaily ? OvertimeMode.daily : _overtimeMode)
        : null;
    final int? overtimeThreshold = overtimePaid
        ? int.tryParse(_overtimeThresholdController.text.trim())
        : null;
    final double? overtimeMultiplier = overtimePaid
        ? double.tryParse(_overtimeMultiplierController.text.trim())
        : null;

    final JobProfile profile = JobProfile(
      id: widget.initialProfile?.id,
      name: _nameController.text.trim(),
      payRate: payRate,
      payPeriod: _payPeriod!,
      payPeriodEndDayOfWeek: _payDayOfWeek,
      payPeriodEndDayOfMonth: _payDayOfMonth,
      overtimePaid: overtimePaid,
      overtimeMode: overtimeMode,
      overtimeThresholdHours: overtimeThreshold,
      overtimeMultiplier: overtimeMultiplier,
    );

    setState(() {
      _isSubmitting = true;
    });

    try {
      final int affectedRows;
      final int profileId;
      if (_isEditing) {
        affectedRows = _payRateChanged
            ? await JobProfileDatabase.instance.updateJobProfileAndApplyPayRate(
                profile: profile,
                effectiveFrom: _payRateEffectiveDate,
              )
            : await JobProfileDatabase.instance.updateJobProfile(profile);
        profileId = profile.id!;
      } else {
        profileId = await JobProfileDatabase.instance.createJobProfile(profile);
        affectedRows = 1;
      }

      if (!mounted) {
        return;
      }
      if (affectedRows == 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not save profile. Please try again.'),
          ),
        );
        return;
      }

      Navigator.of(context).pop<JobProfile>(profile.copyWith(id: profileId));
    } catch (_) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save profile. Please try again.')),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
      }
    }
  }

  Widget _buildErrorList(List<String> errors) {
    if (errors.isEmpty) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: errors
            .map(
              (String message) => Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  message,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                    fontSize: 12,
                  ),
                ),
              ),
            )
            .toList(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final List<String> nameErrors = (_nameTouched || _submitAttempted)
        ? _nameErrors()
        : <String>[];
    final List<String> payRateErrors = _submitAttempted
        ? _payRateErrors()
        : <String>[];
    final List<String> overtimeModeErrors = _submitAttempted
        ? _overtimeModeErrors()
        : <String>[];
    final List<String> overtimeThresholdErrors = _submitAttempted
        ? _overtimeThresholdErrors()
        : <String>[];
    final List<String> overtimeMultiplierErrors = _submitAttempted
        ? _overtimeMultiplierErrors()
        : <String>[];

    final bool showOvertimeThresholdInput =
        _overtimePaid == true &&
        (_isPayPeriodDaily || _overtimeMode != null) &&
        overtimeModeErrors.isEmpty;
    final bool showOvertimeMultiplierInput = showOvertimeThresholdInput;

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? 'Edit Job Profile' : 'Create Job Profile'),
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                TextField(
                  controller: _nameController,
                  focusNode: _nameFocusNode,
                  decoration: const InputDecoration(
                    labelText: 'Job profile name',
                    border: OutlineInputBorder(),
                  ),
                ),
                _buildErrorList(nameErrors),
                const SizedBox(height: 16),
                TextField(
                  controller: _payRateController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Default pay rate (e.g. 15.00)',
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                _buildErrorList(payRateErrors),
                if (_payRateChanged) ...<Widget>[
                  const SizedBox(height: 12),
                  InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Effective from',
                      border: OutlineInputBorder(),
                    ),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: InkWell(
                            onTap: _pickPayRateEffectiveDate,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              child: Text(
                                formatDateOnly(_payRateEffectiveDate),
                              ),
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Choose effective date',
                          onPressed: _pickPayRateEffectiveDate,
                          icon: const Icon(Icons.calendar_month),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Existing sessions on or after this date will receive this rate. Choose today or a past date.',
                  ),
                ],
                const SizedBox(height: 16),
                DropdownButtonFormField<PayPeriod>(
                  initialValue: _payPeriod,
                  decoration: const InputDecoration(
                    labelText: 'Pay period',
                    border: OutlineInputBorder(),
                  ),
                  items: PayPeriod.values
                      .map(
                        (PayPeriod value) => DropdownMenuItem<PayPeriod>(
                          value: value,
                          child: Text(payPeriodLabel(value)),
                        ),
                      )
                      .toList(),
                  onChanged: (PayPeriod? value) {
                    setState(() {
                      _payPeriod = value;
                      if (_payPeriod == PayPeriod.daily) {
                        _payDayOfWeek = null;
                        _payDayOfMonth = null;
                        if (_overtimePaid == true) {
                          _overtimeMode = OvertimeMode.daily;
                        }
                      } else if (_overtimePaid == true) {
                        _overtimeMode = null;
                      }
                      _overtimeThresholdController.clear();
                      _overtimeMultiplierController.clear();
                    });
                  },
                ),
                if (_submitAttempted && _payPeriod == null)
                  _buildErrorList(<String>['Please choose a pay period.']),
                if (_payPeriod == PayPeriod.weekly ||
                    _payPeriod == PayPeriod.biweekly) ...<Widget>[
                  const SizedBox(height: 16),
                  DropdownButtonFormField<Weekday>(
                    initialValue: _payDayOfWeek,
                    decoration: const InputDecoration(
                      labelText: 'Pay period end day of the week',
                      border: OutlineInputBorder(),
                    ),
                    items: Weekday.values
                        .map(
                          (Weekday value) => DropdownMenuItem<Weekday>(
                            value: value,
                            child: Text(weekdayLabel(value)),
                          ),
                        )
                        .toList(),
                    onChanged: (Weekday? value) {
                      setState(() {
                        _payDayOfWeek = value;
                      });
                    },
                  ),
                  _buildErrorList(
                    _submitAttempted ? _payDayOfWeekErrors() : <String>[],
                  ),
                ] else if (_payPeriod == PayPeriod.monthly) ...<Widget>[
                  const SizedBox(height: 16),
                  TextField(
                    controller: _payDayOfMonthController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Pay period end day of the month (1-31)',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (String value) {
                      setState(() {
                        _payDayOfMonth = int.tryParse(value.trim());
                      });
                    },
                  ),
                  _buildErrorList(
                    _submitAttempted ? _payDayOfMonthErrors() : <String>[],
                  ),
                ],
                const SizedBox(height: 16),
                DropdownButtonFormField<bool>(
                  initialValue: _overtimePaid,
                  decoration: const InputDecoration(
                    labelText: 'Overtime paid?',
                    border: OutlineInputBorder(),
                  ),
                  items: const <DropdownMenuItem<bool>>[
                    DropdownMenuItem<bool>(value: true, child: Text('Paid')),
                    DropdownMenuItem<bool>(value: false, child: Text('Unpaid')),
                  ],
                  onChanged: (bool? value) {
                    setState(() {
                      _overtimePaid = value;
                      if (_overtimePaid == true && _isPayPeriodDaily) {
                        _overtimeMode = OvertimeMode.daily;
                      }
                      if (_overtimePaid != true) {
                        _overtimeMode = null;
                        _overtimeThresholdController.clear();
                        _overtimeMultiplierController.clear();
                      }
                    });
                  },
                ),
                if (_submitAttempted && _overtimePaid == null)
                  _buildErrorList(<String>[
                    'Please choose paid or unpaid overtime.',
                  ]),
                if (_overtimePaid == true) ...<Widget>[
                  const SizedBox(height: 16),
                  if (_isPayPeriodDaily)
                    const InputDecorator(
                      decoration: InputDecoration(
                        labelText: 'Overtime applies',
                        border: OutlineInputBorder(),
                      ),
                      child: Text('Daily'),
                    )
                  else
                    DropdownButtonFormField<OvertimeMode>(
                      initialValue: _overtimeMode,
                      decoration: InputDecoration(
                        labelText: 'Overtime applies',
                        border: const OutlineInputBorder(),
                        fillColor: _payPeriod == null
                            ? Theme.of(
                                context,
                              ).colorScheme.surfaceContainerHighest
                            : null,
                        filled: _payPeriod == null,
                      ),
                      items: OvertimeMode.values
                          .map(
                            (OvertimeMode mode) =>
                                DropdownMenuItem<OvertimeMode>(
                                  value: mode,
                                  child: Text(overtimeModeLabel(mode)),
                                ),
                          )
                          .toList(),
                      onChanged: _payPeriod == null
                          ? null
                          : (OvertimeMode? value) {
                              setState(() {
                                _overtimeMode = value;
                                _overtimeThresholdController.clear();
                                _overtimeMultiplierController.clear();
                              });
                            },
                    ),
                  _buildErrorList(overtimeModeErrors),
                ],
                if (showOvertimeThresholdInput) ...<Widget>[
                  const SizedBox(height: 16),
                  TextField(
                    controller: _overtimeThresholdController,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText:
                          _isPayPeriodDaily ||
                              _overtimeMode == OvertimeMode.daily
                          ? 'Hours before overtime (1-23)'
                          : 'Hours before overtime (23-${_maxOvertimeThresholdByPayPeriod()})',
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  _buildErrorList(overtimeThresholdErrors),
                ],
                if (showOvertimeMultiplierInput) ...<Widget>[
                  const SizedBox(height: 16),
                  TextField(
                    controller: _overtimeMultiplierController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Overtime multiplier (> 1.00 - 10.00)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  _buildErrorList(overtimeMultiplierErrors),
                ],
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: _isSubmitting ? null : _handleCreate,
                  child: Text(
                    _isSubmitting
                        ? (_isEditing ? 'Saving...' : 'Creating...')
                        : (_isEditing ? 'Save Changes' : 'Create'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
