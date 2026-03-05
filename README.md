# FinTrack - Expense Tracker

Modern Flutter expense tracker targeting Android + iOS with dark-first UI. Features:

- Multiple accounts with balances
- Income, expense, and account transfers
- Monthly summaries and transaction list
- Recurring payments/incomes setup
- Loan tracking with outstanding and monthly payment

## Requirements
- Flutter SDK
- Android/iOS toolchains (Android SDK / Xcode) for device builds

## Run
- `flutter pub get`
- `flutter run` (select Android/iOS device; Windows desktop requires Visual Studio toolchain)

## Notes
- Data is in-memory for now; swap to SQLite/Isar later as needed.
