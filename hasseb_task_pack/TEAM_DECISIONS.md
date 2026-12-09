# Hasseb — Day 1 Lock Meeting Decisions

Use this file during the first team meeting (Day 1, first hour). For every item, record the selected decision, decision owner, and date. Do not start parallel implementation against unresolved public interfaces.

| # | Decision to lock | Recommended starting decision | Owner(s) | Final decision / notes |
|---:|---|---|---|---|
| 1 | Expense fields | `id`, `title`, `amount`, `category`, `wallet`, `isNeed`, `date`, nullable `note` exactly as specification | P1 | OPEN |
| 2 | Category enum | `food, transport, internet, study, outings, bills, health, other` | P1 | OPEN |
| 3 | Wallet enum | `cash, instapay, vodafoneCash, visa` | P1 | OPEN |
| 4 | Need/Want in MVP | Keep required `isNeed` model field; include selector in form only if team agrees MVP UI should expose it. Do not add a separate `ExpenseType` enum without an explicit need. | P1/P5 | OPEN |
| 5 | `expense_type.dart` | Remove from planned implementation unless a concrete approved use exists; do not create duplicate Need/Want concept. | P1 | OPEN |
| 6 | Theme persistence | Store ThemeMode in AppSettings unless P1/P3 identify a concrete reason to split it. Keep one source of truth. | P1/P3 | OPEN |
| 7 | Riverpod 3 provider shapes | Agree exact Notifier/AsyncNotifier/FutureProvider declarations based on installed `flutter_riverpod 3.5.0`; publish signatures. | P1/P2 | OPEN |
| 8 | Startup provider | Choose one startup contract (e.g., FutureProvider/async notifier) that exposes loading/error/data and completes before router redirect reads onboarding state. | P1/P3 | OPEN |
| 9 | Storage keys | `settings` and `expenses_YYYY_MM`; agree how SharedPreferences month keys are enumerated or indexed. | P1 | OPEN |
| 10 | Corrupt storage | Prefer safe defaults for missing data; malformed data must surface a recoverable error and must not silently erase valid unrelated months. | P1/P6 | OPEN |
| 11 | Date convention | Use device-local calendar dates for day grouping and month keys; store sufficient timestamp information for ordering. Confirm timezone policy. | P1/P2/P5 | OPEN |
| 12 | Expense month change | Updating date across month moves ID from old month to new month without duplicates; provider/storage owns the operation. | P1/P5 | OPEN |
| 13 | Allowance day | Valid range strictly 1–28; define cycle boundaries and days-left inclusion with tests. | P1/P2 | OPEN |
| 14 | History/Statistics periods | Calendar month; Home daily limit uses allowance cycle. | P2/P5/P6 | OPEN |
| 15 | Pagination | 30 results initially; reset to first page when month/category/search changes. | P2/P5 | OPEN |
| 16 | Route contract | Keep spec paths; `/expenses/:id/edit` passes ID; Add/Edit and onboarding outside ShellRoute. | P3/P5 | OPEN |
| 17 | Quick Add unknown category | Parse as Other and show edit/review form prefilled with parsed title/amount. | P2/P4/P5 | OPEN |
| 18 | Undo | 3-second snackbar; restore exact Expense and original order; policy for overlapping deletions agreed. | P1/P5 | OPEN |
| 19 | EGP formatting | Standardize on `EGP 1,250`; agree decimals/negative values and reuse one formatter. | P6 | OPEN |
| 20 | Currency cache | Cache only a valid complete rate with update timestamp; agree key and expiry; core flow must not wait for rate. | P1/P2/P6 | OPEN |
| 21 | Currency endpoint mapping | Verify actual `open.er-api.com` response shape before implementing model mapping. | P2 | OPEN |
| 22 | Shared widget ownership | P3 owns shared components and ExpenseRow; feature developers consume the APIs. | P3/P4/P5/P6 | OPEN |
| 23 | Git repository | Confirm or initialize the actual repository/remote before feature branches. Audit reported no Git DB at inspected path. | Team lead | OPEN |
| 24 | Assets/fonts | Use approved Inter font assets and illustrations only if sourced/licensed; don't block core implementation on optional imagery. | P3/P6 | OPEN |
| 25 | MVP freeze | Finish specified MVP first; stretch items stay out of the five-day critical path. | All | OPEN |

## Meeting exit checklist

- [ ] Public model/enums contracts written.
- [ ] Provider names, Riverpod types, methods and return values written.
- [ ] Route paths and route arguments written.
- [ ] Theme token names and shared widget constructor APIs written.
- [ ] File owners confirmed; no duplicate ownership.
- [ ] Git branch/PR strategy confirmed.
- [ ] Each OPEN decision has an owner and deadline; blocking decisions are resolved before dependent tasks start.
