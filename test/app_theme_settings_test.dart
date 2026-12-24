import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myworkhourstracker/main.dart';

void main() {
  testWidgets('accent color and dark mode selection are saved together', (
    WidgetTester tester,
  ) async {
    AppSettings? savedSettings;
    await tester.pumpWidget(
      MaterialApp(
        home: SettingsPage(
          initialSettings: AppSettings.fallback,
          onSavedInline: (AppSettings settings) async {
            savedSettings = settings;
          },
        ),
      ),
    );

    final ChoiceChip defaultAccent = tester.widget(
      find.widgetWithText(ChoiceChip, 'Indigo'),
    );
    expect(defaultAccent.selected, isTrue);
    final SegmentedButton<bool> defaultModeSelector = tester.widget(
      find.byType(SegmentedButton<bool>),
    );
    expect(defaultModeSelector.selected, <bool>{false});

    await tester.ensureVisible(find.text('Teal'));
    await tester.tap(find.text('Teal'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Dark Mode'));
    await tester.tap(find.text('Dark Mode'));
    await tester.pumpAndSettle();

    final SegmentedButton<bool> darkModeSelector = tester.widget(
      find.byType(SegmentedButton<bool>),
    );
    expect(darkModeSelector.selected, <bool>{true});

    await tester.ensureVisible(find.text('Save Settings'));
    await tester.tap(find.text('Save Settings'));
    await tester.pumpAndSettle();

    expect(savedSettings, isNotNull);
    expect(savedSettings!.isDarkMode, isTrue);
    expect(savedSettings!.themeSeedColor, 0xFF00796B);
  });

  testWidgets('light mode preserves the selected accent color', (
    WidgetTester tester,
  ) async {
    AppSettings? savedSettings;
    await tester.pumpWidget(
      MaterialApp(
        home: SettingsPage(
          initialSettings: const AppSettings(
            dateFormat: 'MM/DD/YYYY',
            timeFormat: '12 hr',
            currencySymbol: r'$',
            themeSeedColor: 0xFF00796B,
            isDarkMode: true,
          ),
          onSavedInline: (AppSettings settings) async {
            savedSettings = settings;
          },
        ),
      ),
    );

    await tester.ensureVisible(find.text('Light Mode'));
    await tester.tap(find.text('Light Mode'));
    await tester.pumpAndSettle();

    final SegmentedButton<bool> lightModeSelector = tester.widget(
      find.byType(SegmentedButton<bool>),
    );
    expect(lightModeSelector.selected, <bool>{false});

    await tester.ensureVisible(find.text('Save Settings'));
    await tester.tap(find.text('Save Settings'));
    await tester.pumpAndSettle();

    expect(savedSettings, isNotNull);
    expect(savedSettings!.isDarkMode, isFalse);
    expect(savedSettings!.themeSeedColor, 0xFF00796B);
  });
}
