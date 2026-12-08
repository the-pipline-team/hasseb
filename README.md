# حاسب | Hasseb

A personal expense tracker for Egyptian university students, built with Flutter.
Hasseb answers one question: **"How much can I spend TODAY?"**

The name carries a double meaning in Arabic — *calculate* and *watch out* (with your money).

---

## 1. Overview

Hasseb lets a student record daily expenses, see where the money goes, and stay inside a monthly budget. It works **fully offline** for all core features: data is stored on the device. The focus stays on app architecture, state management, and a polished UI.

A single optional network feature (live currency rate) is included to demonstrate the course's networking requirements (Dio, JSON parsing, custom exceptions, error handling). The app remains fully usable when offline.

**Why this idea:** it exercises every skill from the course, and the result is useful to real students.

---

## 2. Core Idea and Target User

A student on a fixed allowance cares less about the monthly total than about **today's safe amount**. So the **daily limit is the heart of the app**, not the monthly sum.

**Target user:** Egyptian university student, 18–23, living on a monthly allowance or small income. Typical spending: food, metro/microbus, phone credit and internet, printing and study material, outings, subscriptions. Currency: EGP.

---

## 3. Tech Stack — What We Use and Why

This table maps every course topic to what we actually build.

| # | Course topic | Package / tool | Where it is used in Hasseb |
|---|---|---|---|
| 1 | Dart basics, OOP, enums, null safety, async/await | Dart SDK | `Expense` & `AppSettings` models, `Category`/`Wallet` enums, `async` storage |
| 2 | Stateless / Stateful widgets, `setState` | Flutter | Forms use `StatefulWidget` + `TextEditingController`; most screens are `ConsumerWidget` |
| 3 | Models, `ListView`, search | Flutter | Expense list, grouped-by-day history, live search |
| 4 | State lifecycle, navigation | `go_router` | Shell route + tab navigation |
| 5 | `go_router` detail, **route guards**, forms & validation, Keys | `go_router` | Onboarding redirect guard; form validation; `Dismissible(key: expense.id)` |
| 6 | Networking (`Dio`) + local storage (`SharedPreferences`) | `dio`, `shared_preferences` | Live USD→EGP rate; per-month expense storage |
| 7 | Real API: JSON model, error handling, **pagination** | `dio` + `intl` | `CurrencyService`, `AppException`, history pagination |
| 8 | State management | `flutter_riverpod` | `Provider`, `NotifierProvider`, `FutureProvider`, derived providers |

**Other packages:** `intl` (EGP number formatting), `flutter_slidable` (swipe-to-delete).

**Rule used everywhere:** *watch to show, read to do* — `ref.watch` in `build`, `ref.read` in callbacks.

---

## 4. Scope

| Group | Items |
|---|---|
| **Must build (MVP)** | Expense add/edit/delete, settings (budget + allowance day), daily limit & countdown, Home, quick add, History with search + filters + pagination, statistics, swipe-to-delete with Undo, empty/loading/error states, EGP formatting, live currency rate (Dio), light/dark theme, onboarding |
| **Stretch (only if time remains)** | Need/Want tag, wallet breakdown in statistics, export month as text, weekly chart, reminder when daily limit almost used |
| **Not building** | Bank/SMS integration, receipt scanning, cloud sync, login server, bill splitting, savings goals, recurring expenses, full Arabic localization |

---

## 5. Features and How Each One Works

### 5.1 Expense management
Record title, amount, category, wallet (Cash, Instapay, Vodafone Cash, Visa), date, optional note, and Need/Want flag.
* **Categories:** Food, Microbus/Metro, Credit & Internet, Printing & Study, Outings, Bills, Health, Other.
* A `Form` validates: title required, amount > 0, date not in the future. Saving calls `add`/`update` on `expensesProvider`, which updates the in-memory list and writes only the affected month key.
* **Routes:** `/expenses/add`, `/expenses/:id/edit`.

### 5.2 Settings
Monthly budget, allowance day (1–28), and theme. `settingsProvider` keeps one JSON object under key `settings`. Any change updates every derived provider immediately — Home reacts without refresh.

### 5.3 Daily spending limit (core)
The budget cycle runs from one allowance day to the next. All values come from derived providers:

```text
cycleSpent      = sum of expenses from cycle start up to today
spentToday      = sum of today's expenses
daysLeft        = days from today until next allowance day (min 1, today included)
remainingAtDawn = budget - (cycleSpent - spentToday)
dailyLimit      = remainingAtDawn / daysLeft
availableNow    = max(0, dailyLimit - spentToday)
```

Home shows `availableNow` in large type; it turns coral (`#F2766B`) when `availableNow` is 0 or the cycle total passes the budget. 
* **Edge cases:** On allowance day the cycle has just reset (`daysLeft` = full cycle); negative remaining shows 0 with a warning.

### 5.4 Allowance countdown
`'N days to next allowance'`, computed from today's date and the allowance day. Simple derived provider `daysLeftProvider` that also feeds the daily limit.

### 5.5 Home screen
Shows the daily limit card, the countdown, the quick-add field, and today's expenses. It only watches providers; it holds no logic of its own.

### 5.6 Quick add
Student types a short phrase such as `Koshary 45`. A **pure Dart function** `parseQuickAdd(String)` does the work:
1. Convert Arabic digits to English digits.
2. A `RegExp` finds the first number → that is the amount.
3. The leftover text becomes the title.
4. A keyword map picks the category (`koshary`, `lunch`, `sandwich` → Food; `metro`, `microbus` → Microbus/Metro; `recharge`, `internet` → Credit & Internet).
5. No keyword match → category is Other and the edit screen opens so the student can fix it.
6. Defaults: wallet Cash, date today, flag Need.

Because it is a pure function, it is the best place for unit tests.

### 5.7 History: search, filters, pagination
Search by title or note, filter by category, pick a month. `historyFilterProvider` holds the three values; `filteredExpensesProvider` applies them. The list is grouped by day with date headers, and loads **30 expenses per page** with a "Load more" on scroll (client-side pagination).

### 5.8 Statistics
Total and percentage share per category for the selected month. One written insight, e.g. *"You spent 40% of this month on Food."* All values come from derived providers, so the screen contains no calculation code. (Wallet and Need/Want breakdowns are stretch.)

### 5.9 Swipe to delete with Undo
Each History row is a `Dismissible` with `Key(expense.id)`. Swiping deletes through the notifier and shows a `SnackBar` with an Undo button for 3 seconds. Undo re-inserts the same expense object.

### 5.10 Onboarding
Shown on first launch to set budget and allowance day. The router `redirect` sends the user to `/onboarding` while `onboarded` is false — a natural use of `go_router` redirect **without any login**.

### 5.11 Empty, loading, error states, EGP formatting
`initialLoadProvider` is a `FutureProvider` that loads saved data at startup; the UI uses `.when(data, loading, error)` with a retry button. Lists show a friendly empty state. Amounts use `NumberFormat` from `intl`, shown as `EGP 1,250`.

### 5.12 Light and dark themes
`themeProvider` stores light / dark / system. Colors, radius and spacing live in one `theme/` folder as **semantic tokens**, so dark mode only swaps values.

### 5.13 Live currency rate (networking demo)
A small `CurrencyService` fetches the USD→EGP rate from `open.er-api.com` (free, no API key) using `Dio`. The response is parsed into a `CurrencyRate` JSON model. Failures throw a custom `AppException` and the UI shows a retry button. When offline, the card shows the last cached value or a calm "unavailable" state. This single feature covers the course's Dio + JSON + error-handling requirements without breaking the offline-first promise.

---

## 6. Data Model and Storage

```dart
enum Category { food, transport, internet, study, outings, bills, health, other }
enum Wallet   { cash, instapay, vodafoneCash, visa }

class Expense {
  final String id;
  final String title;
  final double amount;
  final Category category;
  final Wallet wallet;
  final bool isNeed;
  final DateTime date;
  final String? note;
  // toJson / fromJson
}

class AppSettings {
  final double monthlyBudget;
  final int allowanceDay;   // 1 to 28
  final ThemeMode themeMode;
  final bool onboarded;
}

class CurrencyRate {
  final String base;        // USD
  final String target;      // EGP
  final double rate;
  final DateTime lastUpdated;
}
```

**Storage rule:** Each month is saved under its own key, e.g. `expenses_2026_12`, as a JSON list. Settings are saved under `settings`. At startup all month keys are loaded into memory (the data is small); on every change only the affected month key is rewritten. This keeps writes light and needs no migration or archiving job.

---

## 7. State Management (Riverpod)

| Provider | Type | Responsibility |
|---|---|---|
| `storageProvider` | `Provider` | Wraps `SharedPreferences` |
| `initialLoadProvider` | `FutureProvider` | Loads settings + expenses at startup |
| `settingsProvider` | `NotifierProvider` | Budget, allowance day, onboarded flag |
| `themeProvider` | `NotifierProvider` | Light / dark / system |
| `expensesProvider` | `NotifierProvider` | add, update, delete, undo; saves per month |
| `historyFilterProvider` | `NotifierProvider` | Month, category, search text, page |
| `filteredExpensesProvider` | `derived Provider` | Expenses after filter + pagination |
| `todayExpensesProvider` | `derived Provider` | Today's list and total |
| `cycleSpentProvider` | `derived Provider` | Spending in current allowance cycle |
| `daysLeftProvider` | `derived Provider` | Days until next allowance |
| `dailyLimitProvider` | `derived Provider` | `availableNow` and the daily limit |
| `categoryTotalsProvider` | `derived Provider` | Per-category totals for Statistics |
| `currencyProvider` | `FutureProvider` | Live USD→EGP rate (Dio) |

---

## 8. Screens and Routes (`go_router`)

| Route | Screen | Notes |
|---|---|---|
| `/onboarding` | Onboarding | Redirect target while `onboarded` is false |
| `/` | Home | Inside the shell with floating bottom nav |
| `/history` | History | Inside the shell |
| `/stats` | Statistics | Inside the shell |
| `/settings` | Settings | Inside the shell |
| `/expenses/add` | Add expense | Outside the shell (full-screen sheet) |
| `/expenses/:id/edit` | Edit expense | Outside the shell |

The four main tabs sit in a `ShellRoute`, which holds the floating bottom navigation.

---

## 9. Project Structure

```text
lib/
  main.dart
  router.dart
  theme/            # semantic color + spacing tokens (light & dark)
  models/           # expense.dart, app_settings.dart, currency_rate.dart
  services/         # storage_service.dart, currency_service.dart (Dio)
  providers/        # auth-free: settings, expenses, theme, currency, filters
  logic/            # daily_limit.dart, quick_add_parser.dart (pure Dart)
  pages/            # onboarding, home, history, stats, settings, add_edit
  widgets/          # glass_card, pill_button, expense_row, chip, floating_nav,
                    # loading_skeleton, empty_state, error_state
```

---

## 10. UI Direction

Soft blue-grey gradient background, frosted-glass cards, rounded pill buttons, and a floating bottom navigation bar. The mood is calm and minimal, with rare coral (`#F2766B`) for warnings and mint (`#5FBF9F`) for good status. Light and dark themes share the same layout. Spacing on an 8px scale, 24px screen margins, 16px between cards. Font: `Inter`.

---

## 11. Team Split (6 people)

| Role | Owns | Starts |
|---|---|---|
| **1. Core and data** | Models, enums, `StorageService`, `expensesProvider`, `settingsProvider`, `initialLoadProvider` | Day 1 |
| **2. Logic** | Derived providers (daily limit, countdown, totals, filters), `parseQuickAdd` + unit tests, `CurrencyService` (Dio), history pagination | Day 1 |
| **3. Design system** | Themes, `GlassCard`, `PillButton`, floating navigation, router + `ShellRoute`, onboarding redirect guard | Day 1 |
| **4. Home and onboarding** | Home screen and onboarding | Day 2 |
| **5. Add/edit and History** | Expense form with validation, History with search, filters, Undo, pagination | Day 2 |
| **6. Stats, settings and QA** | Statistics, settings, empty/error states, EGP formatting, final testing | Day 2 |

> On Day 1, people 4, 5 and 6 build their screens with sample data, then connect the real providers once people 1 and 2 finish.

---

## 12. Five-Day Plan

| Day | Goal |
|---|---|
| **1** | Foundation: models, storage, providers, router, themes, shared widgets; screens with sample data; `CurrencyService` scaffold |
| **2** | Connect screens to real providers; add/save/load working end to end; currency screen live; history pagination working |
| **3** | Home with daily limit and quick add (+ unit tests for the math); History; Statistics |
| **4** | Dark theme, onboarding, empty/error states, number formatting, bug fixes |
| **5** | Test on a real phone, polish the UI, prepare a 3-minute demo (buffer for bugs) |

---

## 13. Working Rules

* One branch per person; every pull request is reviewed by one other person before merging into `main`.
* Agree in the first hour and do not change without telling the team: the `Expense` model and enums, provider names and return types, route names, and the theme tokens.
* Every evening, everyone runs `main` and confirms it builds.
* Scope freeze after Day 2: new ideas go to the stretch list.

---

## 14. Decisions for the First Team Meeting

* **UI language:** One language for the MVP (English labels). Do not build both.
* **Statistics period:** Statistics and History use calendar months; the daily limit uses the allowance cycle. Confirm everyone is happy with this split.
* **Networking:** One live endpoint (currency rate) is added solely to satisfy the course's Dio/JSON/pagination requirements. Everything else stays offline.

---

## 15. Stretch Ideas (only if time remains)

* Need/Want tag surfaced in Statistics.
* Wallet breakdown in Statistics.
* Export the month as a text summary.
* Weekly spending chart.
* Reminder when the daily limit is almost used.

---

## 16. How to Run

```bash
flutter pub get
flutter run
```

First launch shows onboarding (budget + allowance day). The app works offline; the currency card needs internet and degrades gracefully without it.