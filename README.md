# KhetKhata

> **हर खेत का हिसाब, हर रुपये का रिकॉर्ड।**

An offline-first, production-grade Android application built with Flutter for Indian farmers to track farm-wise expenses, crop seasons, labour wages, cash ledger, loans, and profit/loss reports.

---

## Features

- **100% Offline-First**: Works completely without internet, login, or cloud servers. No `INTERNET` permission requested.
- **Exact Integer Accounting**: All monetary values are stored and calculated in **integer paise** (zero floating-point rounding errors).
- **5 Primary Sections**:
  1. **Home**: Available cash balance (kept strictly separate from farm profit), total income, expenses, farming cost, payables, receivables, farm-wise summary, recent transactions, and Quick Add.
  2. **खेत (Farms)**: Simple farm creation, 4-tab Farm Detail (Overview, Expenses, Income, History), optional crop seasons, custom expense categories, multiple workers with individual wages, and partial/full payment tracking.
  3. **पैसे (Money)**: Complete cash ledger with Money In, Money Out (including direct payments against pending farm expenses without creating duplicates), and Account Transfers across multiple cash/bank accounts.
  4. **लोग (People)**: Worker, supplier, buyer, and lender ledger with labour payments and loans separately categorized, plus partial settlement support.
  5. **Reports**: Overall, farm-wise, category-wise, monthly, and season-wise reports with date filters and **PDF / CSV export**.
- **Manual Backup & Restore**: Export complete SQLite data to a versioned `.json` backup file and restore safely with schema validation and confirmation.

---

## Architecture & Tech Stack

- **Flutter**: `3.50.0` (Dart `3.14.0`)
- **State Management**: `flutter_riverpod` (`^2.6.1`)
- **Navigation**: `go_router` (`^14.8.1`)
- **Local Database**: `drift` (`^2.24.0`) + `sqlite3_flutter_libs`
- **Exports**: `pdf` (`^3.11.3`), `csv` (`^6.0.0`), `share_plus` (`^10.1.4`), `file_picker` (`^8.1.7`)
- **Structure**: Feature-first modular layout under `lib/core/`, `lib/shared/`, `lib/features/`, and `lib/app/`.

---

## Database Schema

Normalized SQLite tables managed via Drift (`lib/core/database/tables.dart`):

- `CashAccounts`
- `Farms`
- `Seasons`
- `ExpenseCategories`
- `People`
- `FarmExpenses`
- `ExpenseWorkers`
- `IncomeEntries`
- `Loans`
- `LoanRepayments`
- `CashTransactions` (single source of truth for all cash movements, with `idempotencyKey` to prevent duplicate payments)

---

## Setup & Local Verification

```bash
flutter pub get
dart run build_runner build --delete-conflicting-outputs
dart format --output=none --set-exit-if-changed lib test
flutter analyze --no-fatal-infos
flutter test
```

---

## Android Build & Play Store Release Instructions

- **Application ID**: `com.khetkhata.app`
- **compileSdk / targetSdk**: `36` | **minSdk**: `24`
- **AGP**: `9.3.1` | **Gradle**: `9.5.0` | **Kotlin**: `2.4.20` | **Java**: `17`

### Building Locally (on x86_64/macOS/Windows with Android SDK)

```bash
flutter build apk --debug
flutter build apk --release
flutter build appbundle --release
```

### Play Store Release Signing

1. Generate an upload keystore:
   ```bash
   keytool -genkey -v -keystore android/khetkhata-upload-keystore.jks \
     -keyalg RSA -keysize 2048 -validity 10000 -alias upload
   ```
2. Copy `android/key.properties.example` to `android/key.properties` and fill in your credentials (never commit `key.properties` or `.jks` files).
3. For GitHub Actions release signing, configure these repository secrets:
   - `ANDROID_KEYSTORE_BASE64`
   - `ANDROID_STORE_PASSWORD`
   - `ANDROID_KEY_PASSWORD`
   - `ANDROID_KEY_ALIAS`
