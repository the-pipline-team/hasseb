# Hasseb — Definition of Done

## 1. Global Definition of Done (all tasks)

A task is `DONE` only when all applicable checks are satisfied:

- [ ] The changed code compiles in the shared integration branch.
- [ ] `flutter analyze` completes with no analyzer errors. Warnings are reviewed and either fixed or explicitly justified.
- [ ] UI reads use `ref.watch` in build methods; callbacks/actions use `ref.read` (or the equivalent approved Riverpod 3 access pattern).
- [ ] No hardcoded interface colors. Use semantic theme tokens for both light and dark mode.
- [ ] Any visible data has appropriate loading, empty, and error behavior.
- [ ] Business logic is separated from widgets and covered by tests.
- [ ] Naming, imports, formatting, and file ownership are consistent.
- [ ] No duplicate models/providers/widgets are introduced.
- [ ] No unexpected package/lockfile changes.
- [ ] No login/cloud/Firebase or other out-of-scope feature is introduced.
- [ ] At least one other developer reviewed the PR.
- [ ] Task status and PR link are recorded in `TASKS.md`.

## 2. Task-specific acceptance gates

### Models and enums (P1)
- [ ] JSON round-trip tests preserve every required field.
- [ ] Nullable note is handled.
- [ ] Unknown enum/malformed JSON behavior is deterministic and safe.
- [ ] Date and ID policy documented.

### Storage (P1)
- [ ] Settings stored under `settings`.
- [ ] Expenses stored under `expenses_YYYY_MM`.
- [ ] Startup loads all persisted expense months.
- [ ] Normal mutations rewrite only affected month key.
- [ ] Date change between months updates old and new month keys without duplicates.
- [ ] Missing/corrupt storage behavior is tested and documented.

### Core providers (P1)
- [ ] Add/update/delete/undo work and persist according to contract.
- [ ] Settings budget/allowance/onboarded/theme updates persist.
- [ ] Startup loading completes before onboarding guard reads settings.
- [ ] UI does not directly mutate StorageService.

### Daily-limit logic (P2)
- [ ] Formula matches specification.
- [ ] Tests cover allowance day, day before reset, month rollover, days 1–28, no expenses, over-budget, and today's spend.
- [ ] Date is injectable for deterministic tests.
- [ ] Pure functions do not import Flutter/Riverpod.
- [ ] Home shows available-now separately from target and spent-today.

### Quick Add (P2)
- [ ] Arabic-Indic/Persian digits normalize correctly.
- [ ] First valid amount and remaining title are parsed predictably.
- [ ] Category mapping is tested.
- [ ] Unknown category produces `Other` plus explicit needs-review result.
- [ ] Parser has no UI or state side effects.

### History and pagination (P2/P5)
- [ ] Search checks title and note.
- [ ] Month and category filters combine correctly.
- [ ] Pagination starts with 30 items.
- [ ] Changing any filter resets the page.
- [ ] Load-more does not duplicate rows.
- [ ] Grouping is by local calendar date and newest-first order is stable.

### Currency (P2/P6)
- [ ] Valid JSON maps to `CurrencyRate`.
- [ ] Timeout, non-success response, malformed JSON and offline errors are typed.
- [ ] Loading/error/retry states work.
- [ ] Cached rate is shown only if valid and cache policy permits it.
- [ ] Failure never blocks offline core features or app startup.

### Design system and navigation (P3)
- [ ] Semantic tokens cover light/dark palettes.
- [ ] Shared widgets have documented constructors and callbacks.
- [ ] No hardcoded colors in pages/shared components.
- [ ] Bottom navigation routes to all four shell tabs and reflects active location.
- [ ] Add/Edit and Onboarding are outside shell as agreed.
- [ ] Fresh install redirects to onboarding only after initial load is known.
- [ ] Onboarding completion does not create redirect loops.

### Home and onboarding (P4)
- [ ] Onboarding validates budget > 0 and allowance day 1–28.
- [ ] Home's primary value is `availableNow`.
- [ ] Daily target and today's spent are separately labeled.
- [ ] Adding/deleting an expense updates Home immediately.
- [ ] Quick Add uses P2 parser and P1 expense provider.
- [ ] Mock data removed before merge.

### Add/Edit and delete/Undo (P5)
- [ ] Title required, amount > 0, date not in future.
- [ ] Add and Edit use the same agreed model/validator contract.
- [ ] Edit by ID handles missing record safely.
- [ ] Cross-month movement is performed by provider/storage layer.
- [ ] Dismissible key uses stable expense ID.
- [ ] Undo within 3 seconds restores the same object and ordering.
- [ ] Mock data removed before merge.

### Statistics and Settings (P6)
- [ ] Statistics and History use calendar month; daily Home uses allowance cycle.
- [ ] Category percentages handle zero total and are consistent with totals.
- [ ] Insight reflects top category.
- [ ] Budget and allowance changes update Home-derived values immediately.
- [ ] Theme change applies to full app.
- [ ] EGP formatting is consistent across all pages.

### QA and release (P6, all owners)
- [ ] Every test file contains executable tests; no zero-byte test placeholders remain.
- [ ] `flutter analyze` clean.
- [ ] `flutter test` passes.
- [ ] Integration flow checked on available device/platform.
- [ ] Cold start and first-run onboarding work.
- [ ] Offline core flow works without network.
- [ ] Release build succeeds for agreed target or exact blocker is documented.
- [ ] Demo rehearsed twice.

## 3. Blocker severity

- **P0 blocker:** prevents app launch, data integrity, core expense flow, allowance calculations, or release build.
- **P1 blocker:** breaks a major MVP screen/feature but has a viable isolated workaround.
- **P2 issue:** polish or non-critical edge case that does not compromise required MVP flow.

No P0 issue may be silently accepted at release. P1/P2 issues must be listed in the final QA report.
