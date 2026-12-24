# Work Hours Tracker

Work Hours Tracker is an Android app for recording work sessions, organizing work by job profile, and reviewing hours and pay.

## Getting Started

### Device Requirements

- Android device with a PIN, password, pattern, or supported biometric lock
- Android app installation via APK or development build

On first launch, configure the app settings shown by the setup screen. You must choose a date format, time format, and currency. The app will not continue until these required settings are saved.

The app uses your Android device lock to protect its data. It locks after the app is in the background for five minutes. Opening the app again requires device authentication.

## App Settings

Open the sidebar and tap the gear icon to change:

- Date format
- 12-hour or 24-hour time
- Currency
- App accent color
- Light or dark mode

Settings apply to every job profile.

## Job Profiles

### Create a Profile

1. Open the sidebar.
2. Tap **Create Job Profile**.
3. Enter a profile name and pay rate.
4. Choose a pay period and pay-period end.
5. Choose whether overtime is paid, then configure the overtime mode, threshold, and multiplier if needed.
6. Save the profile.

### Edit or Delete a Profile

- Swipe right on a profile in the sidebar to show **Edit**.
- Swipe left to show **Delete**.
- Deleting a profile requires confirmation and also deletes all of that profile's work sessions.

Use the drag handle beside a profile to reorder profiles. The order is saved automatically.

## Recording a Work Session

Open a job profile, then use **Create/Edit Current Work Session**.

The session form includes:

- Date
- Clock-in time
- Clock-out time
- Up to five breaks
- Optional lunch
- A note of up to 200 characters

Use **Save Changes** to keep an in-progress session as a draft. Use **Finish Session** to validate and permanently save the session.

The app prevents times from overlapping within the session and with finalized sessions already recorded for the profile.

## Using the Calendar

Open a job profile to view its calendar. Switch between:

- Daily
- Pay period
- Monthly
- Yearly

Tap a day to view or create sessions for that date.

- Tap a session to view it read-only.
- Swipe left to edit a session.
- Swipe right to delete a session.
- Swipe actions require confirmation for deletion or when saving edits.

Overnight sessions are included on every calendar day they cover.

## Totals and Pay

The profile details page shows regular hours, overtime hours, regular pay, overtime pay, and total pay.

Switch the totals card between:

- **Pay-period** totals
- **Yearly** totals

Daily overtime is calculated per session. Period overtime is calculated across the selected pay-period or yearly total.

## Database Backup and Restore

Open the sidebar, tap the gear icon, and use the app settings page to export or import the database.

- **Export Database** creates a copy of the app data under a name such as `mwht_db1.db`.
- **Import Database** replaces the current profiles and work sessions after confirmation.
- Canceling export or import leaves the current data unchanged.

Backups are tied to the app installation that created them because the database encryption key is stored in Android Keystore. A backup may not restore in another app installation or after the app data is removed.

## Install and Run for Development

Android SDK or an Android emulator/device is required.

```bash
flutter pub get
flutter run
```

Useful checks:

```bash
flutter analyze
flutter test
```

For APK installation and release-build guidance, see [Android deployment](docs/android-deployment.md).

## License

This project is licensed under the [MIT License](LICENSE.md).
