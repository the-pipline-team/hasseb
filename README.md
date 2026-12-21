<div align="center">

<img src="assets/icons/appicon.png" width="88" alt="Hasseb app icon" />

# Hasseb · حاسب

**Offline-First Daily-Limit Expense Tracker for Egyptian University Students**

![Flutter](https://img.shields.io/badge/Flutter-3.50-02569B?logo=flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-3.14-0175C2?logo=dart&logoColor=white)
![Riverpod](https://img.shields.io/badge/Riverpod-3.5-00A8E8)
![GoRouter](https://img.shields.io/badge/GoRouter-18.2-4CAF50)
![Dio](https://img.shields.io/badge/Dio-5.11-FF7043)
![Tests](https://img.shields.io/badge/Tests-559%20Passing-2E7D32)
![Analyze](https://img.shields.io/badge/Analyze-0%20Issues-2E7D32)

[![Download Latest APK](https://img.shields.io/badge/Download-Latest%20Release%20APK-111827?style=for-the-badge&logo=android&logoColor=3DDC84)](https://github.com/the-pipline-team/hasseb/releases/latest)

</div>

---

## App Idea & Problem Solved

Egyptian university students typically receive a fixed **monthly allowance** on a specific day of the month (e.g., the 1st, 15th, or 28th), yet traditional expense trackers only report what was spent after the money is already gone. **Hasseb (حاسب)** flips budgeting from retrospective logging into a real-time daily spending signal.

Given a monthly allowance and a custom allowance reset day (`1–28`), Hasseb dynamically computes a single actionable number every morning—and updates it immediately after every purchase:

```text
dailyTarget    = remainingCycleBudgetBeforeToday / daysLeftInCycle
availableToday = dailyTarget - spentToday
```

- **Exact Integer-Piastre Financial Engine:** All budget math runs in integer piastres (`1 EGP = 100 piastres`) to guarantee zero floating-point rounding drift across cycles, edits, and deletions.
- **100% Offline-First:** Zero accounts, zero cloud lock-in, and instant local startup via per-month `SharedPreferences` JSON partitions backed by a crash-safe `pending_write` journal.
- **Bilingual Quick-Add Parser (`EN / AR / Franco`):** Students log everyday purchases directly from Home in one line (e.g., `Koshary 45`, `كشري 45`, `metro 15`) with automatic title, amount, and category inference.
- **Immutable Foreign-Currency Snapshots:** Logging online subscriptions or purchases in `USD`, `EUR`, `SAR`, `AED`, or `GBP` fetches a live EGP rate via `Dio` and **locks the converted EGP amount, rate, and timestamp** into the expense record so historical budgets never shift when exchange rates fluctuate later.

> **Release APK (`v1.0.0+1`):** Download the signed Android release build directly from [GitHub Releases](https://github.com/the-pipline-team/hasseb/releases/latest).

---

## Screenshots Showcase

### Core User Flow (Light Mode — English)

<table>
  <tr>
    <td align="center" width="33%">
      <img src="docs/screenshots/01_onboarding_light_en.png" width="230" alt="Onboarding light English" /><br />
      <sub><b>1. Onboarding</b><br />Set monthly allowance & cycle day</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/screenshots/02_day_picker_sheet_light_en.png" width="230" alt="Allowance day picker sheet" /><br />
      <sub><b>2. Allowance Day Picker</b><br />Custom reset day sheet (1–28)</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/screenshots/03_home_tight_budget_light_en.png" width="230" alt="Home tight budget state" /><br />
      <sub><b>3. Home — Tight Budget</b><br />Live daily limit, cycle bar & Quick-Add</sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="33%">
      <img src="docs/screenshots/04_home_over_budget_light_en.png" width="230" alt="Home over budget state" /><br />
      <sub><b>4. Home — Over Budget</b><br />Negative daily balance & foreign row</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/screenshots/05_add_expense_foreign_light_en.png" width="230" alt="Add expense live USD conversion" /><br />
      <sub><b>5. Add Expense (Live USD)</b><br />Real-time USD → EGP rate conversion</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/screenshots/06_expense_details_light_en.png" width="230" alt="Expense details EGP" /><br />
      <sub><b>6. Expense Details</b><br />Hero icon, wallet, date, Edit & Delete</sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="33%">
      <img src="docs/screenshots/07_history_light_en.png" width="230" alt="History light English" /><br />
      <sub><b>7. History</b><br />Month switcher, search & category pills</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/screenshots/08_settings_light_en.png" width="230" alt="Settings light English" /><br />
      <sub><b>8. Settings</b><br />Budget, theme, language & live rates</sub>
    </td>
    <td align="center" width="33%"></td>
  </tr>
</table>

### Arabic RTL Localization (Light Mode)

<table>
  <tr>
    <td align="center" width="33%">
      <img src="docs/screenshots/09_home_light_ar_rtl.png" width="230" alt="Home Arabic RTL light" /><br />
      <sub><b>9. Home (Arabic RTL)</b><br />Mirrored layout & BiDi-safe EGP amounts</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/screenshots/10_expense_details_foreign_light_ar_rtl.png" width="230" alt="Expense details locked foreign rate Arabic RTL" /><br />
      <sub><b>10. Locked Rate Snapshot (AR)</b><br />Immutable USD → EGP rate & timestamp</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/screenshots/11_history_light_ar_rtl.png" width="230" alt="History Arabic RTL light" /><br />
      <sub><b>11. History (Arabic RTL)</b><br />Localized dates, filters & dual currencies</sub>
    </td>
  </tr>
</table>

### Dark Mode (English & Arabic RTL)

<table>
  <tr>
    <td align="center" width="33%">
      <img src="docs/screenshots/12_onboarding_dark_en.png" width="230" alt="Onboarding dark English" /><br />
      <sub><b>12. Onboarding (Dark EN)</b><br />Frosted-glass cards & instant AR toggle</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/screenshots/13_onboarding_dark_ar_rtl.png" width="230" alt="Onboarding dark Arabic RTL" /><br />
      <sub><b>13. Onboarding (Dark AR)</b><br />Full RTL setup with day chips</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/screenshots/14_home_dark_ar_rtl.png" width="230" alt="Home dark Arabic RTL" /><br />
      <sub><b>14. Home (Dark AR)</b><br />Daily limit card & atmospheric gradient</sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="33%">
      <img src="docs/screenshots/15_home_quick_add_dark_ar_rtl.png" width="230" alt="Home Quick-Add active dark Arabic" /><br />
      <sub><b>15. Quick-Add Active (Dark AR)</b><br />Keyboard open with auto-hidden nav bar</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/screenshots/16_add_expense_dark_ar_rtl.png" width="230" alt="Add expense dark Arabic top" /><br />
      <sub><b>16. Add Expense — Amount</b><br />Currency picker, title & category grid</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/screenshots/17_add_expense_details_dark_ar_rtl.png" width="230" alt="Add expense dark Arabic lower fields" /><br />
      <sub><b>17. Add Expense — Wallet & Date</b><br />Wallet pills, date presets & note input</sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="33%">
      <img src="docs/screenshots/18_history_dark_ar_rtl.png" width="230" alt="History dark Arabic RTL" /><br />
      <sub><b>18. History (Dark AR)</b><br />Grouped daily totals & delete actions</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/screenshots/19_settings_dark_ar_rtl.png" width="230" alt="Settings dark Arabic RTL" /><br />
      <sub><b>19. Settings (Dark AR)</b><br />Cached rate status, theme & locale</sub>
    </td>
    <td align="center" width="33%"></td>
  </tr>
</table>

---

## 6-Screen Inventory & Navigation

Routing is managed declaratively by `goRouterProvider` (`lib/router.dart`) with a reactive `_RouterRefreshBridge` watching `initialLoadProvider` and `settingsProvider.isOnboarded`. The 3 primary tabs share a `ShellRoute` with a persistent frosted-glass `FloatingNavBar` (automatically hidden whenever the soft keyboard opens), while onboarding and expense flows run as focused top-level routes. Unknown routes render a localized `EmptyView` fallback with a one-tap return to Home.

| # | Screen | Route Path(s) | Navigation Scope | Key Capabilities |
| :-: | :--- | :--- | :--- | :--- |
| 1 | **Onboarding** | `/onboarding` | Top-level (guarded) | First-launch monthly allowance, allowance day (`1–28` chips + bottom sheet), offline-first notice, instant `EN / AR` switcher. |
| 2 | **Home** | `/` | `ShellRoute` (Tab 0) | Real-time daily limit hero card, budget status pill, cycle progress bar, allowance countdown, today's expenses, bilingual Quick-Add bar, pull-to-refresh. |
| 3 | **History** | `/history` | `ShellRoute` (Tab 1) | Calendar month navigator, debounced search, category filter chips, day-grouped ledger, pagination (`loadMore`), delete with Undo, pull-to-refresh. |
| 4 | **Settings** | `/settings` | `ShellRoute` (Tab 2) | Update monthly budget & allowance day, `Light / Dark / System` theme switcher, `English / العربية` toggle, live/cached exchange rate monitor & manual refresh, clear all data. |
| 5 | **Add / Edit Expense** | `/expenses/add`<br>`/expenses/:id/edit` | Top-level | EGP & foreign currencies (`USD, EUR, SAR, AED, GBP`), live rate preview + immutable snapshot lock on save, 8 categories, 3 wallets, date presets & picker, notes. |
| 6 | **Expense Details** | `/expenses/:id` | Top-level | Full receipt view with `Hero` category icon transition, locked foreign-rate breakdown card (rate + timestamp + badge), wallet/date metadata, Edit & Delete with Undo. |

---

## State Flow & Architecture

Hasseb follows a strict **unidirectional Riverpod 3 architecture**: pages never touch `SharedPreferences` or `Dio` directly, services encapsulate persistence and network hardening, serialized notifiers guarantee disk-as-truth consistency, and derived providers compute all financial and filtering projections reactively.

```mermaid
flowchart TB
    subgraph DataSources["1. External Data Sources"]
        SP["SharedPreferences — Per-Month JSON Partitions & pending_write Journal"]
        API["ExchangeRate-API (Dio HTTPS-Only) — open.er-api.com/v6/latest/EGP"]
    end

    subgraph Services["2. Service Layer"]
        SS["StorageService — Atomic Multi-Month Writes, Backups & Platform Resync"]
        CS["CurrencyService (N1-N7) — 24h Cache, Dedup, Bounds & Offline Fallback"]
    end

    subgraph CoreNotifiers["3. Core Riverpod 3 Notifiers (Serialized via SerialQueue)"]
        STR["storageProvider"]
        INIT["initialLoadProvider"]
        SET["settingsProvider"]
        EXP["expensesProvider"]
        TOD["todayProvider (Midnight Timer + Resume Refresh)"]
        CUR["currencyProvider(code) (autoDispose.family + Generation Token)"]
    end

    subgraph Derived["4. Derived Reactive Providers"]
        THM["themeProvider"]
        LOC["localeProvider"]
        DL["dailyLimitProvider & cycleSpentProvider"]
        TDY["todayExpensesProvider"]
        DYS["daysLeftProvider"]
        HF["historyFilterProvider"]
        HM["historyMonthProvider & filteredExpensesProvider"]
    end

    subgraph Presentation["5. Routing & Presentation Layer"]
        GR["GoRouter — Onboarding Guard, ShellRoute & FloatingNavBar"]
        PG["6 Pages — Onboarding, Home, History, Settings, Add/Edit, Details"]
        WD["Presentational Widgets (lib/widgets/) — 100% Pure UI Components"]
    end

    SP <--> SS
    API --> CS
    SS <--> CS

    SS --> STR
    STR --> INIT
    STR --> SET
    STR --> EXP
    SET --> INIT
    EXP --> INIT
    CS --> CUR

    SET --> THM
    SET --> LOC
    SET --> DL
    SET --> DYS
    EXP --> DL
    EXP --> TDY
    EXP --> HM
    TOD --> DL
    TOD --> TDY
    TOD --> DYS
    HF --> HM

    INIT --> GR
    SET --> GR
    THM --> PG
    LOC --> PG
    GR --> PG
    DL --> PG
    TDY --> PG
    DYS --> PG
    HM --> PG
    CUR --> PG
    PG --> WD
    PG -. "add / edit / delete / undo" .-> EXP
    PG -. "update settings" .-> SET
    PG -. "quoteForSave / retry" .-> CUR
```

### Key Reactive Flows

1. **Cold Startup & Onboarding Redirect**
   - `HassebApp` (`lib/app.dart`) gates startup on `initialLoadProvider`, rendering `LoadingView` while `storageProvider` opens `SharedPreferences`, replays any interrupted `pending_write` journal, and loads `settingsProvider` and `expensesProvider` in parallel.
   - If storage fails to open or read, `ErrorView` surfaces a safe localized message with a manual `retry()` (no blind retry loops).
   - Once `initialLoadProvider` resolves, `goRouterProvider` evaluates `_guardRedirect`: users with `isOnboarded == false` are routed to `/onboarding`; once onboarding saves settings, `_RouterRefreshBridge` triggers an immediate redirect to `/`. On app foreground resume (`WidgetsBindingObserver`), `todayProvider.notifier.refresh()` updates the calendar date if midnight passed while sleeping.

2. **Add / Edit Expense + Locked Foreign Snapshot + Cross-Tab Undo**
   - Submitting a form or Quick-Add input validates data via `ExpenseValidator` and dispatches to `expensesProvider`, whose `SerialQueue` serializes every read-modify-write so disk remains the single source of truth.
   - For foreign-currency expenses (`USD, EUR, SAR, AED, GBP`), `AddEditExpensePage` calls `currencyProvider(code).notifier.quoteForSave()` at save time to lock `amountEgp`, `originalAmount`, `originalCurrency`, `exchangeRateUsed`, and `rateTimestamp` immutably onto the `Expense` (preserving the original snapshot on title/note-only edits).
   - Moving an expense across months writes both affected month partitions atomically through the `pending_write` journal. Deleting any expense from Home, History, or Details returns the removed `Expense` record for a timed **Undo** snackbar backed by `expensesProvider.notifier.undo(deleted)`, restoring the exact ID and data cleanly even across tabs.

3. **Live Exchange Rate Refresh with Offline Fallback**
   - `CurrencyService` enforces controls **N1–N7**: cache-recheck after network completion (N1), single shared in-flight request deduplication (N2), strict date/clock-skew validation (N3), `1–1,000 EGP` plausibility bounds (N4), pinned HTTPS-only endpoint with no redirects, status `200`-only, and controlled JSON decoding (N5), sanitized error reporting without leaking raw payloads (N6), and mandatory API attribution + explicit live/cached status separation (N7).
   - `currencyProvider(code)` uses `AsyncNotifierProvider.autoDispose.family` with an incrementing `_generation` token so slow responses can never overwrite newer lookups, plus a 15-minute preview freshness timer. When offline or on network failure, `CurrencyService` falls back seamlessly to the latest valid cached quote with its real timestamp—or throws `AppErrorCode.rateUnavailable` without ever fabricating a rate.

---

## Packages Used

App version: **`1.0.0+1`** · Dart SDK constraint: **`^3.14.2`** (exact constraints from [`pubspec.yaml`](pubspec.yaml)).

### Runtime Dependencies

| Package | Version | Architectural Role |
| :--- | :--- | :--- |
| `material_ui` | `^1.1.0` | Split Material UI package (`package:material_ui/material_ui.dart`) used across the entire app with **zero** `package:flutter/material.dart` imports. |
| `flutter_riverpod` | `^3.5.0` | Unidirectional state management using Riverpod 3 `Notifier` / `AsyncNotifier`, `autoDispose.family`, and derived reactive providers. |
| `go_router` | `^18.2.0` | Declarative routing with `ShellRoute` tab shell, path parameters (`/expenses/:id`), reactive onboarding redirect guard, and 404 fallback. |
| `dio` | `^5.11.1` | Hardened HTTPS client for `https://open.er-api.com/v6/latest/EGP` with strict timeouts, disabled redirects, and injectable `HttpClientAdapter` for testing. |
| `shared_preferences` | `^2.5.6` | Local offline-first persistence storing settings, per-month expense JSON partitions, cached rates, and the crash-recovery journal. |
| `intl` | `^0.20.3` | Locale-aware number/currency formatting and Egyptian Arabic / English date helpers. |

### Dev Dependencies

| Package | Version | Architectural Role |
| :--- | :--- | :--- |
| `flutter_test` | `sdk: flutter` | Unit, widget, provider, and full-flow integration test runner. |
| `shared_preferences_platform_interface` | `2.4.2` | Drives the real `SharedPreferences` implementation over fault-injecting platform stores to verify write-failure resync and recovery. |
| `flutter_lints` | `^6.0.0` | Strict static analysis rules enforced at `0` analyzer issues. |

---

## Engineering Highlights & 7 Bonus Features Implemented

1. **Full Bilingual Localization (`English` / `العربية`) + Complete RTL**
   - Persisted `AppLocale` preference with an instant language switcher in both `Settings` and `Onboarding`, pure-Dart Egyptian Arabic date formatting (`الأحد، 20 ديسمبر`), and BiDi-safe monetary/exchange-rate rendering (`-416.45 ج.م`, `1 USD = EGP 54.14`).
2. **Dark / Light / System Theme Switching**
   - Custom `AppColors` `ThemeExtension`, frosted-glass surface tokens (`AppGlass`), and atmospheric gradient backdrops (`AtmosphericBackground`) with **zero** hardcoded visual colors outside `lib/theme/`.
3. **Hero & Implicit Animations**
   - `Hero` category icon transitions into `ExpenseDetailsPage`, `AnimatedSwitcher` transitions on the daily-limit hero amount and budget status pill, animated cycle progress bar, and animated `FloatingNavBar` active pill.
4. **Pull-to-Refresh Across Primary Screens**
   - `RefreshIndicator` wired across **Home**, **History**, and **Settings** (triggering storage re-sync and live `Dio` exchange-rate refresh).
5. **Custom Bundled Typography (`Inter`)**
   - Bundled `Inter` weights (`400 Regular`, `500 Medium`, `600 SemiBold`) configured with `FontFeature.tabularFigures()` for rock-steady financial alignment, plus `assets/fonts/OFL.txt` license registration.
6. **Comprehensive Automated Test Suite (559 Passing Tests)**
   - Extensive unit, widget, provider, storage corruption & journal recovery, midnight rollover, bilingual Quick-Add parser, and `Dio` security (N1–N7) test coverage.
7. **Clean Layered Architecture & Strict Code Quality**
   - **61/61** reachable `lib/` files with **0 dead code**, **100% presentational isolation** in `lib/widgets/`, integer-piastre financial engine, `flutter analyze` **0 issues**, and `dart format` **100% compliant**.

---

## Project Structure (`lib/`)

```text
lib/
├── main.dart                  # App entry point, OFL license registration, ProviderScope root
├── app.dart                   # HassebApp: startup gate, lifecycle resume date refresh, MaterialApp.router
├── router.dart                # GoRouter routes, ShellRoute + FloatingNavBar, reactive onboarding guard
├── core/                      # Constants, typed AppException, EGP formatter, date cycle & validators
├── enums/                     # ExpenseCategory (8 categories) & Wallet (Cash, Bank Card, Mobile Wallet)
├── l10n/                      # AppStrings bilingual EN/AR localization dictionary & formatters
├── logic/                     # Pure financial engine (daily_limit), history_filter, bilingual quick_add_parser
├── models/                    # Immutable AppSettings, Expense (with locked FX snapshot), CurrencyRate
├── pages/                     # 6 feature screens (onboarding, home, history, settings, add_edit, details) + shared helpers
├── providers/                 # Riverpod 3 core notifiers, SerialQueue, midnight todayProvider & derived selectors
├── services/                  # StorageService (partitioned JSON + journal) & CurrencyService (Dio N1–N7)
├── theme/                     # AppColors ThemeExtension, AppGlass, AppGradients, AppTypography, AppTheme
└── widgets/                   # 100% presentational reusable UI components (cards, nav bar, sheets, state views)
```

---

## Getting Started, Verification & Release Build

### 1. Clone & Install Dependencies

```bash
git clone https://github.com/the-pipline-team/hasseb.git
cd hasseb
flutter pub get
```

### 2. Run Locally

```bash
flutter run
```

### 3. Static Analysis, Formatting & Automated Tests

```bash
flutter analyze
dart format --output=none --set-exit-if-changed lib test
flutter test
```

### 4. Build Release APK

```bash
flutter build apk --release
```

### Attribution

Exchange rates are powered by [Rates By Exchange Rate API](https://www.exchangerate-api.com).

---

## Team & Supervision

- **Team:** **The Pipeline Team** — Faculty of Artificial Intelligence, 3rd Year (General)
- **Supervised by:** Eng. Atef Mousa

| Member Name | Student ID |
| :--- | :---: |
| Mostafa Karam Abdelhady(team leader)| `372` |
| Youssef Mohamed El-Sayed Mohamed | `438` |
| gasser Mohamed Abdelmoaty | `96` |
| Nader El-Sayed Mohamed | `392` |
| Sama Mohamed Helmy | `162` |
| Mariam Emad Tawfik | `363` |
