# Hasseb — Integration and Git Workflow

## 1. Repository initialization check

The Copilot audit reported that the inspected project path had no Git database. Confirm this in the team's actual shared checkout before doing work. If still absent, the team lead should initialize or clone the intended repository before creating branches. Do not assume an existing remote or push to an unknown destination.

Recommended branches:

- `main` — releasable state only.
- `develop` — optional shared integration branch if the team agrees to use it.
- If the team chooses not to use `develop`, merge reviewed feature PRs into `main` only when they keep the app compiling.

Feature branches:

- `feature/person1-core-data`
- `feature/person2-logic-network`
- `feature/person3-design-navigation`
- `feature/person4-home-onboarding`
- `feature/person5-expenses-history`
- `feature/person6-stats-settings-qa`

## 2. File ownership matrix

| Files | Owner | Consumers |
|---|---|---|
| `lib/models/**`, `lib/enums/category.dart`, `lib/enums/wallet.dart` | P1 | all |
| `lib/services/storage_service.dart`, storage constants/errors | P1; exception type co-designed with P2 | P2/P1 |
| `lib/providers/storage_provider.dart`, `expenses_provider.dart`, `settings_provider.dart`, `initial_load_provider.dart` | P1 | all feature developers |
| `lib/logic/**`, `lib/core/utils/date_cycle_utils.dart` | P2 | P4/P5 |
| `lib/providers/daily_limit_providers.dart`, `history_filter_provider.dart`, `history_providers.dart`, `statistics_providers.dart`, `currency_provider.dart` | P2 | P4/P5/P6 |
| `lib/services/currency_service.dart` | P2 | P6 |
| `lib/theme/**` | P3 | all |
| `lib/widgets/glass_card.dart`, `pill_button.dart`, `category_chip.dart`, `floating_nav_bar.dart`, `expense_row.dart`, loading/empty/error components | P3 | P4/P5/P6 |
| `lib/app.dart`, `lib/router.dart`, `lib/main.dart` | P3 | all |
| Onboarding/Home page and daily-limit/countdown/quick-add widgets | P4 | P1/P2/P3 consumers |
| Validator, Add/Edit page, History page and month selector | P5 | P1/P2/P3 consumers |
| EGP formatter, Statistics page, Settings page, QA docs/tests | P6, with test ownership shared by underlying feature owner | all |

A developer may not edit another owner's file directly on their feature branch without agreement. API changes should first be discussed, then implemented by the file owner or in a coordinated PR.

## 3. Interface contracts to publish on Day 1

### Models

- Exact `Expense`, `AppSettings`, and `CurrencyRate` constructors/fields.
- Enum values and JSON mapping.
- ID generation strategy.
- Date/time and local-day convention.

### Providers

- Provider name and Riverpod 3 provider type.
- State/return type and methods.
- Whether mutations are synchronous or asynchronous.
- Loading/error behavior and startup dependencies.
- Filter state fields and pagination response shape.

### Navigation

- Exact route paths.
- Add/Edit route path parameter and missing-ID behavior.
- Whether Add/Edit pages sit outside ShellRoute.
- Redirect behavior while startup data is loading.

### Shared widgets/theme

- Semantic token names.
- `GlassCard`, `PillButton`, `CategoryChip`, `ExpenseRow` constructors.
- Callback types and ownership of swipe/Undo interaction.
- Loading/empty/error widget APIs.

## 4. PR workflow

For every task:

1. Create/use the developer's feature branch.
2. Keep commits focused on the assigned task.
3. Before PR, sync with the integration branch and resolve conflicts locally.
4. Run `flutter analyze` and relevant tests.
5. Include task IDs in PR title, e.g. `T1.3: Add monthly SharedPreferences storage`.
6. PR description must include: files changed, implementation summary, tests run/results, screenshots for UI changes, and any decisions/blockers.
7. At least one other developer reviews the PR. Prefer a consuming developer for public API changes.
8. Merge only if the integration app still compiles and relevant tests pass.
9. Update task status in `TASKS.md`.

No one merges an unreviewed PR directly to the shared integration branch.

## 5. Suggested review pairings

| Author | First-choice reviewer | Reason |
|---|---|---|
| P1 | P2 or P3 | provider/model contracts affect logic and app startup |
| P2 | P1 or P5 | derived provider and filter contracts affect persistence/UI |
| P3 | P1 or P4 | app/router/theme contract affects startup and screens |
| P4 | P2 or P3 | Home depends on calculations and design system |
| P5 | P1 or P2 | form/history depends on model/provider/filter APIs |
| P6 | P3 or P2 | theme/formatting/provider UI and QA integration |

## 6. Integration sequence

1. P1 merges enums/models and storage foundation.
2. P2 merges pure calculations/parser using locked model contracts; provider portions merge once P1 providers are available.
3. P3 merges theme tokens/shared widgets, then router/app root after startup/settings contracts exist.
4. P1 merges expenses/settings/startup providers.
5. P2 merges daily/history/statistics/currency providers.
6. P4, P5, and P6 merge page integrations in small PRs, not one giant last-minute merge.
7. P6 merges test suite and QA corrections with underlying owners' approval.

This sequence is a dependency guide, not a reason to block parallel mock-UI work.

## 7. Conflict prevention rules

- Never rename a model field, enum value, provider or route without team agreement.
- Do not let two people commit changes to the same shared file concurrently.
- Do not duplicate shared UI components inside feature pages.
- Do not create a second provider to work around an API mismatch; ask the owner to lock the API.
- Mock data stays isolated and must be removed before feature completion.
- No package additions/removals or lockfile changes without an explicit approved task.
- Do not put currency fetch in app startup or make core screens wait for it.

## 8. Commands/checks

Run from the project root after syncing:

```bash
flutter analyze
flutter test
```

Run integration tests on the available target device using the project's Flutter integration-test setup. Build the agreed target platform for release before sign-off. Record exact command, device/platform, and result in the PR or QA report.
