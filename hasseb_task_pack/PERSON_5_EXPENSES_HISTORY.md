# Person 5 — Add/Edit Expense and History

**Mission:** Implement expense entry/editing and a complete local transaction History with search, filters, month selection, 30-item pagination, and swipe-to-delete/Undo.

**Owned files:** `lib/core/validators/expense_validator.dart`, `lib/pages/expenses/add_edit_expense_page.dart`, `lib/pages/history/history_page.dart`, `lib/widgets/month_selector.dart`, and tests for form/history behavior.

**Shared component:** P3 owns `lib/widgets/expense_row.dart` implementation/API. P5 defines the callback needs and consumes the stable API; do not both edit this file simultaneously.

## Day 1 rule — mock first

Build the form and History layout with mock data. Keep the fixtures isolated. Do not wait for StorageService or providers. Remove mocks during real integration.

## Task T5.1 — Expense validation

- **Priority/estimate:** P0 · 2h · Day 1.
- **File:** modify `lib/core/validators/expense_validator.dart`.
- **Implement:** required title; amount numeric and > 0; date must not be in the future; required category and wallet; optional note. Return structured field errors so UI can show helper text.
- **Dependencies:** T1.1 field contract.
- **Tests:** empty title, whitespace title, invalid/zero/negative amount, future date, valid past/today, optional note.
- **Acceptance:** validator is independent of widget layout and gives predictable field errors.

## Task T5.2 — Add/Edit Expense page

- **Priority/estimate:** P0 · 4h mock + integration time in T5.6.
- **File:** modify `lib/pages/expenses/add_edit_expense_page.dart`.
- **Implement:** amount-first form; title, category, wallet, date, note, Need/Want field if retained in MVP, Save/Cancel. Support Add and Edit mode. Edit mode receives expense ID from `/expenses/:id/edit`, resolves it from provider, and shows safe missing-ID behavior.
- **Dependencies:** Day 1 model/route contract; real save depends on T1.5 and T3.6.
- **Acceptance:** validation messages are visible and accessible; add calls notifier `add`; edit calls `update`; save returns to prior screen; cross-month edits are handled by P1 provider, not page-local storage logic.

## Task T5.3 — History controls

- **Priority/estimate:** P1 · 3h · Day 1–2.
- **Files:** modify `lib/pages/history/history_page.dart`, `lib/widgets/month_selector.dart`; use P3's `category_chip.dart` instead of reimplementing it.
- **Implement:** selected calendar month; search by title/note; category filter chips; clear/reset action; total for selected month. Keep History on calendar-month semantics, not allowance-cycle semantics.
- **Dependencies:** T2.4 filter-provider contract, T3.1/T3.2 shared components.
- **Acceptance:** search and category/month filters combine; clearing controls resets results and pagination; empty search results show a dedicated state.

## Task T5.4 — Grouped transaction list and pagination UI

- **Priority/estimate:** P1 · 4h · Day 2–3.
- **File:** modify `lib/pages/history/history_page.dart`.
- **Implement:** day headers; newest first; rows using P3's ExpenseRow; first 30 results; Load More or infinite-scroll trigger; preserve filters while loading next page.
- **Dependencies:** T2.4, T3.4/T3.5, T5.3.
- **Acceptance:** 30 initial records; next page appended without duplicates; headings reflect local calendar dates; empty month and no-match search are distinct if useful.

## Task T5.5 — Swipe delete and Undo

- **Priority/estimate:** P1 · 3h · Day 3.
- **Files:** History page integration; coordinate any callback change to `lib/widgets/expense_row.dart` with P3; call P1 `expensesProvider` methods without editing provider implementation.
- **Implement:** `Dismissible` keyed by stable `expense.id` (or the equivalent swipe behavior agreed for flutter_slidable); delete; show SnackBar with Undo for 3 seconds; Undo restores the same Expense and original list order/index.
- **Dependencies:** T1.5, T3.4, T5.4.
- **Tests:** delete removes row; Undo inside 3 seconds restores same record/order; after timeout it remains deleted; multiple deletions follow agreed policy.
- **Acceptance:** no duplicate rows; Undo only available for the expected deletion; provider remains source of truth.

## Task T5.6 — Connect and test form/history against real providers

- **Priority/estimate:** P0 · 4h · Day 3–4.
- **Files:** owned pages, validator, month selector and related tests.
- **Implement:** remove sample fixtures; use `ref.watch` for lists/filter results and `ref.read` in callbacks; connect add/edit/delete/undo; confirm route arguments and month transfer behavior.
- **Acceptance:** add expense appears in Home and History; edit updates in place; changed month moves record; search/filter/pagination work together; empty/loading/error states displayed.

## Handoffs

- Day 1: publish exact required ExpenseRow constructor/callback API to P3; publish route data requirements to P3.
- Day 2: consume P1 expense provider and P2 history provider APIs.
- Day 3: deliver integrated add/edit/history and delete/Undo to P6 for QA.

## Definition of Done

Validator and form tests pass; history filters and pagination do not duplicate rows; swipe key is stable; Undo restores the same data; no direct storage access from UI; no hardcoded colors; analyzer clean.
