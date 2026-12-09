# Hasseb — Five-Day Project Pipeline

## 1. Execution principles

- **Day 1, Hour 1 is a lock meeting.** Lock model fields/enums, provider names/types, route paths/arguments, theme token names, shared widget constructors, file owners and Git workflow.
- **P1/P2/P3 build foundations. P4/P5/P6 start with sample data on Day 1.** UI developers must not wait for backend/provider completion.
- **Day 2 is the real-data integration day.** Replace mocks only after public interfaces are published.
- **No shared-file simultaneous editing.** Each file has one owner.
- **The core app is offline-first.** Currency is a separate, non-blocking async feature.
- **Scope freeze at the end of Day 2.** New ideas move to a post-MVP list.

## 2. Critical path

The principal dependency chain is:

`Lock contracts → Enums/Models → Storage → Startup/Core Providers → Derived Providers → Screen integration → Full QA → Release`

In parallel:

`Lock design → Theme tokens → Shared widgets + navigation → Screen styling and shell`

Other parallel branches after the relevant contracts:

- `Expense/Category contracts → Daily-limit pure logic → Daily derived providers → Home`.
- `Expense/Category contracts → Quick Add parser → Home Quick Add`.
- `Expense provider → History filters/pagination → History UI`.
- `CurrencyRate model → CurrencyService → CurrencyProvider → optional currency card`.
- `Expense provider + calendar-month choice → Statistics provider → Statistics UI`.

## 3. Mermaid dependency diagram

```mermaid
flowchart TD
  LOCK[Day 1 Hour 1: Lock contracts] --> ENUMS[T1.1 Enums + data contract]
  ENUMS --> MODELS[T1.2 Models + JSON]
  MODELS --> STORAGE[T1.3 StorageService]
  STORAGE --> START[T1.4 Storage + startup providers]
  START --> EXP[T1.5 Expenses notifier]
  START --> SETTINGS[T1.6 Settings provider]
  EXP --> DAILY[T2.2 Daily derived providers]
  SETTINGS --> DAILY
  ENUMS --> MATH[T2.1 Pure date/daily math]
  MATH --> DAILY
  ENUMS --> PARSER[T2.3 Quick Add parser]
  EXP --> FILTER[T2.4 History filter/pagination]
  MODELS --> CURRENCY[T2.5 CurrencyService]
  STORAGE --> CPROV[T2.6 Currency provider/cache]
  CURRENCY --> CPROV
  EXP --> STATS[T2.7 Statistics providers]

  LOCK --> TOKENS[T3.1 Theme tokens]
  TOKENS --> SHARED[T3.2 Shared widgets]
  TOKENS --> NAV[T3.3 Floating navigation]
  TOKENS --> STATES[T3.5 Loading/empty/error]
  NAV --> ROUTER[T3.6 Router + ShellRoute]
  SETTINGS --> GUARD[T3.7 App root + onboarding guard]
  ROUTER --> GUARD
  START --> GUARD

  DAILY --> HOME[T4 Home integration]
  PARSER --> HOME
  SHARED --> HOME
  STATES --> HOME
  GUARD --> HOME

  EXP --> FORM[T5 Add/Edit integration]
  FILTER --> HISTORY[T5 History integration]
  SHARED --> HISTORY
  STATES --> HISTORY
  EXP --> HISTORY

  STATS --> STATUI[T6 Statistics UI]
  SETTINGS --> SETUI[T6 Settings UI]
  CPROV --> SETUI
  SHARED --> STATUI
  SHARED --> SETUI

  HOME --> QA[Full suite + device QA]
  FORM --> QA
  HISTORY --> QA
  STATUI --> QA
  SETUI --> QA
  GUARD --> QA
  QA --> RELEASE[Day 5 release/demo]
```

## 4. Day-by-day schedule

Use the actual team's working hours. The schedule below uses an 09:00–17:00 day with breaks and checkpoints; adjust clock times while preserving dependency order.

### Day 1 — Contract lock and parallel foundation/mock UI

| Time | P1 Core/Data | P2 Logic/Network | P3 Design/Nav | P4 Home | P5 Expense/History | P6 Stats/Settings/QA |
|---|---|---|---|---|---|---|
| 09:00–10:00 | Lock Expense/Settings/Currency fields and enums | Lock daily result shape, parser result, filter state | Lock routes, token names, shared widget constructors | Confirm Home data requirements | Confirm form fields, edit route, ExpenseRow callbacks | Confirm statistics period, EGP format, Settings fields and test plan |
| 10:00–13:00 | T1.1–T1.2 enums/models | T2.1 pure daily math + test skeleton; T2.3 parser | T3.1 tokens | T4.1 onboarding mock + T4.2 card mock | T5.1 validator + T5.2 form mock | T6.1 formatter + T6.2/T6.3 mock screen shells |
| 14:00–16:00 | T1.3 StorageService | Continue parser/math tests; define currency mapping | T3.2 shared widgets + T3.3 nav skeleton | Home layout with fixture data | History layout/search/filters fixture | Define test cases and replace empty test file plan |
| 16:00–17:00 handoff | Publish model/enums signatures | Publish pure function/result signatures | Publish theme/widget/route API draft | Share data needs + screen mock | Share route/ExpenseRow API needs | Publish EGP/statistics and QA needs |

**Day 1 exit gate:** Contracts are written down; no one is coding against guessed APIs. Screen builders have working mock layouts. P1 has begun storage; P2 has pure logic underway; P3 has tokens/shared components underway.

### Day 2 — Core providers and real-data integration

| Phase | P1 | P2 | P3 | P4 | P5 | P6 |
|---|---|---|---|---|---|---|
| Morning | Finish T1.3; implement T1.4 startup providers | Finish T2.1/T2.3; start T2.2/T2.4 | T3.2/T3.3; begin T3.6 router | Connect onboarding to settings if ready; prepare Home provider adapter | Wire Add/Edit to expense provider when available; start History filters | Connect Settings to real state; connect formatter |
| Afternoon | T1.5 expense notifier + T1.6 settings provider | Finish derived providers/filter pagination; T2.5 CurrencyService | T3.4 ExpenseRow; T3.5 states; T3.6/T3.7 shell and guard | T4.2/T4.3/T4.4 real component wiring | T5.3/T5.4 real filter/list wiring | T6.2/T6.3 real derived/settings values; start test repair |
| End-of-day checkpoint | Core provider PR ready | Logic/provider PR ready | Theme/router/shared widget PR ready | Home integration PR or named blockers | Add/Edit/History integration PR or named blockers | Statistics/Settings integration PR or named blockers |

**Day 2 exit gate:** Real provider signatures are frozen. Each page has at least one end-to-end path using real data. Any unready provider must have a named owner, ETA within the same project day, and temporary adapter contract.

### Day 3 — Complete feature flows

| P1 | P2 | P3 | P4 | P5 | P6 |
|---|---|---|---|---|---|
| Fix storage/provider issues; validate month moves, persistence and Undo support | Finish currency provider/cache and Statistics provider; filter/pagination edge tests | Fix router and shared widget API defects; light/dark shell consistency | Complete Home composition, quick add and live daily card | Complete grouped History, pagination, swipe delete and Undo; finish form save/edit flow | Complete Statistics and Settings integration; currency UI; EGP across screens |

**Day 3 exit gate:** Add expense → Home amount changes → History displays it → Statistics updates. Edit/delete/Undo work with persisted data. Currency still must not block core use.

### Day 4 — Edge cases, themes, states and regression

| P1 | P2 | P3 | P4 | P5 | P6 |
|---|---|---|---|---|---|
| Corrupt/missing storage; cross-month update; startup recovery | Allowance boundaries; Arabic digits; filter reset; pagination duplicates; currency errors | Dark theme; guard loops; loading/empty/error shared components | Onboarding/Home state polish; remove all mocks | Validation, future date, no-results, grouping, Undo timing and persistence | Full test suite repair; offline currency tests; regression dashboard; collect P0/P1 defects |

**Day 4 exit gate:** Scope freeze. Every feature is implemented or its exclusion/blocker is explicit. Test suite is executable. No new feature requests enter MVP.

### Day 5 — Release verification and demo

| Time | P1 | P2 | P3 | P4 | P5 | P6 |
|---|---|---|---|---|---|---|
| 09:00–11:00 | Verify storage on device | Verify formulas/parser/currency | Verify navigation/theme on device | Rehearse onboarding/Home/Quick Add | Rehearse add/edit/history/Undo | Run analyze, full test suite and integration flow |
| 11:00–14:00 | Fix owned data defects | Fix owned logic/network defects | Fix owned design/router defects | Fix Home UI defects | Fix form/history defects | Run target release build; update QA report/docs |
| 14:00–16:00 | Final smoke checks | Review PRs | Review PRs | Demo practice | Demo scenario data | Final release gate and presentation |

**Day 5 release gate:** Clean analyzer; tests pass or explicitly documented device/tooling blocker; app opens on cold start; offline core flow works; release build succeeds; 3-minute demo rehearsed twice.

## 5. Integration checkpoints and handoff contracts

- **H1 — End Day 1:** data model, enum, provider names/types, route paths, theme tokens, shared widget constructors written and shared.
- **H2 — Mid Day 2:** P1's settings/expense provider API, P2's daily/history provider API, P3's router/shared component API available.
- **H3 — End Day 2:** UI pages connected to real state or marked with a specific blocking task.
- **H4 — End Day 3:** primary user flows integrated end-to-end.
- **H5 — End Day 4:** scope frozen, regression suite executable.
- **H6 — Day 5:** release build and demo sign-off.

## 6. Scope control

MVP only. Defer stretch items if the five-day critical path is at risk: wallet breakdown in Statistics, Need/Want analytics, weekly chart, text export, and spending reminders. Do not introduce login, cloud sync, bank/SMS integration, receipt scanning, recurring expenses, or full Arabic localization.
