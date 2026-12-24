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

    expect(find.text('Choose accent color  #3F51B5'), findsOneWidget);
    final SegmentedButton<bool> defaultModeSelector = tester.widget(
      find.byType(SegmentedButton<bool>),
    );
    expect(defaultModeSelector.selected, <bool>{false});

    await tester.ensureVisible(
      find.byKey(const ValueKey<String>('theme_color_button')),
    );
    await tester.tap(find.byKey(const ValueKey<String>('theme_color_button')));
    await tester.pumpAndSettle();

    await tester.drag(
      find.byKey(const ValueKey<String>('theme_color_hue_slider')),
      const Offset(-300, 0),
    );
    await tester.pumpAndSettle();
    final Rect colorAreaRect = tester.getRect(
      find.byKey(const ValueKey<String>('theme_color_sv_picker')),
    );
    await tester.tapAt(Offset(colorAreaRect.right - 1, colorAreaRect.top + 1));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use Color'));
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
    final HSVColor chosenColor = HSVColor.fromColor(
      Color(savedSettings!.themeSeedColor),
    );
    expect(chosenColor.hue, lessThan(5));
    expect(chosenColor.saturation, greaterThan(0.9));
    expect(chosenColor.value, greaterThan(0.9));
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
            themeSeedColor: 0xFF30A0E0,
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
    expect(savedSettings!.themeSeedColor, 0xFF30A0E0);
  });
}
