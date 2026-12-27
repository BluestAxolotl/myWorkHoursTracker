import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myworkhourstracker/create_job_profile_page.dart';
import 'package:myworkhourstracker/job_profile.dart';

void main() {
  testWidgets('rate change requires an effective date and confirmation', (
    WidgetTester tester,
  ) async {
    const JobProfile profile = JobProfile(
      id: 1,
      name: 'Store',
      payRate: 18.50,
      payPeriod: PayPeriod.daily,
      overtimePaid: false,
    );

    await tester.pumpWidget(
      const MaterialApp(home: CreateJobProfilePage(initialProfile: profile)),
    );

    final Finder payRateField = find.byWidgetPredicate(
      (Widget widget) =>
          widget is TextField &&
          widget.decoration?.labelText == 'Default pay rate (e.g. 15.00)',
    );
    await tester.enterText(payRateField, '21.00');
    await tester.pumpAndSettle();

    expect(find.text('Effective from'), findsOneWidget);

    await tester.ensureVisible(find.text('Save Changes'));
    await tester.tap(find.text('Save Changes'));
    await tester.pumpAndSettle();

    expect(find.text('Apply pay rate change?'), findsOneWidget);
    expect(
      find.textContaining('Earlier sessions will keep their current rates.'),
      findsOneWidget,
    );

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Edit Job Profile'), findsOneWidget);
  });
}
