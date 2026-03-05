# FinTrack - Expense Tracker

Modern Flutter expense tracker targeting Android + iOS with dark-first UI. Features:

- Multiple accounts with balances and transfers
- Recurring income/expense that auto-posts on due dates
- Borrow / lend tracking with settlement flows
- JSON import/export backups via file dialogs
- Category management and transaction list with date dividers
- Spending reports (monthly by category) with a built-in pie chart
- Local persistence via shared preferences

## Requirements
- Flutter SDK
- Android/iOS toolchains (Android SDK / Xcode) for device builds

## Run
- `flutter pub get`
- `flutter run` (select Android/iOS device; Windows desktop requires Visual Studio toolchain)

## Notes
- Data persists locally with shared preferences; migrate to a database later if needed.
