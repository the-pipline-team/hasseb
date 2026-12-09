# Hasseb — Team Task Pack

This pack converts the repository audit into an executable plan for six developers over five days.

## Contents

- `TASKS.md` — master task register, ownership matrix, dependencies, and status tracking.
- `PERSON_1_CORE_DATA.md` — models, enums, persistence, and core providers.
- `PERSON_2_LOGIC_NETWORKING.md` — allowance math, parser, filters, pagination, currency, and derived statistics.
- `PERSON_3_DESIGN_ROUTER.md` — theme tokens, shared widgets, navigation, router, app root, and route guard.
- `PERSON_4_HOME_ONBOARDING.md` — onboarding and Home dashboard.
- `PERSON_5_EXPENSES_HISTORY.md` — expense form, history, filters UI, pagination UI, delete/Undo integration.
- `PERSON_6_STATS_SETTINGS_QA.md` — statistics/settings UI, EGP formatter, QA, and demo/release.
- `PROJECT_PIPELINE.md` — five-day execution schedule and critical path.
- `INTEGRATION_GUIDE.md` — branch, ownership, interfaces, PR, and merge workflow.
- `DEFINITION_OF_DONE.md` — shared and task-level quality gates.
- `TEAM_DECISIONS.md` — decisions to lock before parallel implementation.

## How to use

1. Copy these Markdown files into the Hasseb repository root or a `/project_docs` folder.
2. Hold the Day 1, Hour 1 lock meeting and record decisions in `TEAM_DECISIONS.md`.
3. Each developer works only from their person file and the master task register.
4. Update task status in `TASKS.md` at the end of each work block: `TODO`, `IN_PROGRESS`, `BLOCKED`, `IN_REVIEW`, or `DONE`.
5. Do not treat the report's clean analyzer result as evidence that the app is implemented. The audit found scaffold/demo code and empty placeholders.

## Audit baseline (from Copilot report)

- Flutter `3.50.2`; Dart `3.14.2`.
- Direct dependencies include `flutter_riverpod 3.5.0`, `go_router 18.2.0`, `dio 5.11.1`, `shared_preferences 2.5.6`, `intl 0.20.3`, and `flutter_slidable 5.2.0`.
- 58 Dart files were reported: 51 under `lib/`, 6 test files, and one integration test. 56 Dart files were empty; `lib/main.dart` was a generated counter app; `test/widget_test.dart` was a generated counter test.
- `flutter analyze` reported no issues at audit time.
- Full `flutter test` failed to load because the empty test files did not define test `main()` functions. The generated counter widget test passed separately.
- The report found no Git repository at the inspected path. Confirm the actual team checkout before assuming this is still true.
- The project specification PDF was not found by Copilot inside that repository. The user-provided specification in this conversation is the source of the product requirements.

All status values are a planning baseline, not live repository state. Re-run checks in the real shared checkout before assigning implementation status.
