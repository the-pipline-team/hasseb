import 'package:material_ui/material_ui.dart';

import '../core/errors/app_exception.dart';
import '../core/formatters/egp_formatter.dart';
import '../core/validators/expense_validator.dart';
import '../enums/category.dart';
import '../enums/wallet.dart';
import '../models/app_settings.dart';

/// Strongly-typed English and Arabic localization strings, pure-Dart date
/// formatters (requiring no `intl` locale initialization), and localized
/// error/validation helpers.
final class AppStrings {
  const AppStrings._({required this.isArabic});

  /// English strings (default fallback).
  static const AppStrings en = AppStrings._(isArabic: false);

  /// Egyptian / Modern Standard Arabic strings.
  static const AppStrings ar = AppStrings._(isArabic: true);

  /// Whether this bundle is Arabic (`ar`).
  final bool isArabic;

  /// Resolves [AppStrings] from the nearest [Localizations] ancestor, safely
  /// falling back to [AppStrings.en] in isolated widget tests without one.
  static AppStrings of(BuildContext context) {
    final locale = Localizations.maybeLocaleOf(context);
    return locale?.languageCode == AppLocale.ar.code ? ar : en;
  }

  /// Resolves [AppStrings] directly from an [AppLocale].
  static AppStrings forLocale(AppLocale locale) =>
      locale == AppLocale.ar ? ar : en;

  // ---------------------------------------------------------------------------
  // Pure-Dart date & time formatting (no initializeDateFormatting needed)
  // ---------------------------------------------------------------------------

  static const List<String> _enFullMonths = <String>[
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  static const List<String> _enShortMonths = <String>[
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  static const List<String> _arMonths = <String>[
    'يناير',
    'فبراير',
    'مارس',
    'أبريل',
    'مايو',
    'يونيو',
    'يوليو',
    'أغسطس',
    'سبتمبر',
    'أكتوبر',
    'نوفمبر',
    'ديسمبر',
  ];

  /// Indexed by `DateTime.weekday - 1` (`0` = Monday .. `6` = Sunday).
  static const List<String> _enShortWeekdays = <String>[
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ];

  /// Indexed by `DateTime.weekday - 1` (`0` = Monday .. `6` = Sunday).
  static const List<String> _arWeekdays = <String>[
    'الاثنين',
    'الثلاثاء',
    'الأربعاء',
    'الخميس',
    'الجمعة',
    'السبت',
    'الأحد',
  ];

  /// Formats e.g. `Fri, Dec 18` (EN) or `الجمعة، 18 ديسمبر` (AR).
  String formatHeaderDate(DateTime date) {
    final weekday = isArabic
        ? _arWeekdays[date.weekday - 1]
        : _enShortWeekdays[date.weekday - 1];
    final month = isArabic
        ? _arMonths[date.month - 1]
        : _enShortMonths[date.month - 1];
    return isArabic
        ? '$weekday، ${date.day} $month'
        : '$weekday, $month ${date.day}';
  }

  /// Formats e.g. `Dec 20` (EN) or `20 ديسمبر` (AR).
  String formatShortMonthDay(DateTime date) {
    final month = isArabic
        ? _arMonths[date.month - 1]
        : _enShortMonths[date.month - 1];
    return isArabic ? '${date.day} $month' : '$month ${date.day}';
  }

  /// Formats e.g. `14:30` in local time using Western digits.
  String formatTime(DateTime date) {
    final local = date.toLocal();
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  /// Formats e.g. `December 2026` (EN) or `ديسمبر 2026` (AR).
  String formatFullMonthYear(int year, int month) {
    final monthName = isArabic
        ? _arMonths[month - 1]
        : _enFullMonths[month - 1];
    return '$monthName $year';
  }

  /// Formats e.g. `Dec 2026` (EN) or `ديسمبر 2026` (AR).
  String formatCompactMonthYear(int year, int month) {
    final monthName = isArabic
        ? _arMonths[month - 1]
        : _enShortMonths[month - 1];
    return '$monthName $year';
  }

  /// Formats e.g. `Dec 18, 10:30` (EN) or `18 ديسمبر، 10:30` (AR) in local time.
  String formatRateTimestamp(DateTime timestamp) {
    final local = timestamp.toLocal();
    final month = isArabic
        ? _arMonths[local.month - 1]
        : _enShortMonths[local.month - 1];
    final time = formatTime(local);
    return isArabic
        ? '${local.day} $month، $time'
        : '$month ${local.day}, $time';
  }

  /// Formats e.g. `Fri, Dec 18, 2026 · 14:30` (EN) or
  /// `الجمعة، 18 ديسمبر 2026 · 14:30` (AR) in local time.
  String formatFullDateTime(DateTime date) {
    final local = date.toLocal();
    final weekday = isArabic
        ? _arWeekdays[local.weekday - 1]
        : _enShortWeekdays[local.weekday - 1];
    final month = isArabic
        ? _arMonths[local.month - 1]
        : _enShortMonths[local.month - 1];
    final time = formatTime(local);
    return isArabic
        ? '$weekday، ${local.day} $month ${local.year} · $time'
        : '$weekday, $month ${local.day}, ${local.year} · $time';
  }

  // ---------------------------------------------------------------------------
  // Money & number formatting (Western digits, BiDi-safe in RTL)
  // ---------------------------------------------------------------------------

  /// Input prefix for EGP budget fields (`'EGP '` in EN, `'ج.م '` in AR).
  String get egpInputPrefix => isArabic ? 'ج.م ' : EgpFormatter.egpPrefix;

  /// Formats an EGP amount with 2 decimals:
  /// - EN: `EGP 1,550.00` / `-EGP 20.00`
  /// - AR: `1,550.00 ج.م` / `\u200E-20.00 ج.م`
  String formatEgp(double amount) {
    if (!isArabic) return EgpFormatter.egp(amount);
    final digits = EgpFormatter.egp(amount.abs())
        .replaceFirst(EgpFormatter.egpPrefix, '');
    final sign = amount.isNegative ? '\u200E-' : '';
    return '$sign$digits ج.م';
  }

  /// Formats an EGP amount with no decimals:
  /// - EN: `EGP 1,550` / `-EGP 20`
  /// - AR: `1,550 ج.م` / `\u200E-20 ج.م`
  String formatCompactEgp(double amount) {
    if (!isArabic) return EgpFormatter.compact(amount);
    final digits = EgpFormatter.compact(amount.abs())
        .replaceFirst(EgpFormatter.egpPrefix, '');
    final sign = amount.isNegative ? '\u200E-' : '';
    return '$sign$digits ج.م';
  }

  /// Formats a money amount in [currencyCode], using Arabic `ج.م` for EGP and
  /// ISO code formatting for foreign currencies.
  String formatMoney(double amount, String currencyCode) {
    if (isArabic && currencyCode.toUpperCase() == 'EGP') {
      return formatEgp(amount);
    }
    return EgpFormatter.money(amount, currencyCode);
  }

  // ---------------------------------------------------------------------------
  // Domain enum labels
  // ---------------------------------------------------------------------------

  String categoryLabel(ExpenseCategory category) =>
      isArabic ? category.arabicLabel : category.label;

  String walletLabel(Wallet wallet) =>
      isArabic ? wallet.arabicLabel : wallet.label;

  String shortWalletLabel(Wallet wallet) {
    if (isArabic) {
      return switch (wallet) {
        Wallet.cash => 'كاش',
        Wallet.card => 'كارت',
        Wallet.mobileWallet => 'محفظة',
      };
    }
    return switch (wallet) {
      Wallet.cash => 'Cash',
      Wallet.card => 'Card',
      Wallet.mobileWallet => 'Wallet',
    };
  }

  String currencyName(String code) {
    if (isArabic) {
      return switch (code) {
        'EGP' => 'جنيه مصري',
        'USD' => 'دولار أمريكي',
        'EUR' => 'يورو',
        'SAR' => 'ريال سعودي',
        'AED' => 'درهم إماراتي',
        'GBP' => 'جنيه إسترليني',
        _ => code,
      };
    }
    return switch (code) {
      'EGP' => 'Egyptian Pound',
      'USD' => 'US Dollar',
      'EUR' => 'Euro',
      'SAR' => 'Saudi Riyal',
      'AED' => 'UAE Dirham',
      'GBP' => 'British Pound',
      _ => code,
    };
  }

  // ---------------------------------------------------------------------------
  // Error & validation localization
  // ---------------------------------------------------------------------------

  String errorMessage(AppErrorCode code) {
    if (!isArabic) {
      return AppException(code, '').userMessage;
    }
    return switch (code) {
      AppErrorCode.storageRead => 'تعذّر قراءة بياناتك المحفوظة.',
      AppErrorCode.storageWrite => 'تعذّر الحفظ. حاول مرة أخرى.',
      AppErrorCode.corruptData =>
        'بعض البيانات المحفوظة تالفة ولم يتم تحميلها.',
      AppErrorCode.invalidData => 'هذه البيانات غير صالحة.',
      AppErrorCode.notFound => 'هذا العنصر لم يعد موجوداً.',
      AppErrorCode.network => 'لا يوجد اتصال بالإنترنت.',
      AppErrorCode.timeout => 'استغرق الطلب وقتاً طويلاً.',
      AppErrorCode.server => 'تواجه خدمة أسعار الصرف مشكلة حالياً.',
      AppErrorCode.malformedResponse =>
        'أرسلت خدمة أسعار الصرف استجابة غير متوقعة.',
      AppErrorCode.unsupportedCurrency => 'هذه العملة غير مدعومة.',
      AppErrorCode.rateUnavailable => 'لا يتوفر سعر صرف حالياً.',
      AppErrorCode.unknown => 'حدث خطأ ما.',
    };
  }

  String friendlyError(Object error, {required String fallback}) {
    if (error is AppException) return errorMessage(error.code);
    return fallback;
  }

  String? validateTitle(String? value) {
    final result = ExpenseValidator.title(value);
    if (result == null || !isArabic) return result;
    if (result == 'Title is required') return 'العنوان مطلوب';
    return 'العنوان بحد أقصى ${ExpenseValidator.maxTitleLength} حرفاً';
  }

  String? validateAmount(String? value) {
    final result = ExpenseValidator.amount(value);
    if (result == null || !isArabic) return result;
    return switch (result) {
      'Amount is required' => 'المبلغ مطلوب',
      'Enter a valid amount' => 'أدخل مبلغاً صحيحاً',
      'Enter an amount greater than 0' => 'أدخل مبلغاً أكبر من 0',
      'Use at most 2 decimal places' => 'استخدم رقمين عشريين كحد أقصى',
      'Amount is too large' => 'المبلغ كبير جداً',
      _ => result,
    };
  }

  String? validateMonthlyBudget(String? value) {
    final result = ExpenseValidator.monthlyBudget(value);
    if (result == null || !isArabic) return result;
    return switch (result) {
      'Budget is required' => 'الميزانية مطلوبة',
      'Enter a valid budget' => 'أدخل ميزانية صحيحة',
      'Enter a budget greater than 0' => 'أدخل ميزانية أكبر من 0',
      'Use at most 2 decimal places' => 'استخدم رقمين عشريين كحد أقصى',
      'Budget is too large' => 'الميزانية كبيرة جداً',
      _ => result,
    };
  }

  String? validateNote(String? value) {
    final result = ExpenseValidator.note(value);
    if (result == null || !isArabic) return result;
    return 'الملاحظة بحد أقصى ${ExpenseValidator.maxNoteLength} حرفاً';
  }

  // ---------------------------------------------------------------------------
  // App shell, startup & navigation
  // ---------------------------------------------------------------------------

  String get appTitle => isArabic ? 'حاسب' : 'Hasseb';
  String get brandTitle => isArabic ? 'حاسب · Hasseb' : 'Hasseb · حاسب';
  String get loadingYourData =>
      isArabic ? 'جاري تحميل بياناتك...' : 'Loading your data...';
  String get couldNotLoadYourData =>
      isArabic ? 'تعذّر تحميل بياناتك.' : 'Could not load your data.';
  String get tryAgain => isArabic ? 'حاول مرة أخرى' : 'Try again';

  String get pageNotFoundTitle =>
      isArabic ? 'الصفحة غير موجودة' : 'Page not found';
  String get pageNotFoundSubtitle => isArabic
      ? 'الصفحة التي طلبتها غير موجودة.'
      : 'The page you requested does not exist.';
  String get goHome => isArabic ? 'العودة للرئيسية' : 'Go Home';

  String get navHome => isArabic ? 'الرئيسية' : 'Home';
  String get navHistory => isArabic ? 'السجل' : 'History';
  String get navSettings => isArabic ? 'الإعدادات' : 'Settings';

  // ---------------------------------------------------------------------------
  // Onboarding
  // ---------------------------------------------------------------------------

  String get quickLanguageSwitchLabel => isArabic ? 'English' : 'العربية';
  String get quickLanguageSwitchSemantics =>
      isArabic ? 'التبديل إلى الإنجليزية' : 'Switch to Arabic';
  String get offlineFirst => isArabic ? 'يعمل بدون إنترنت' : 'Offline-first';
  String get stepOneOfOne => isArabic ? 'الخطوة 1 من 1' : 'Step 1 of 1';
  String get setYourCycle => isArabic ? 'اضبط دورتك الشهرية' : 'Set your cycle';
  String get monthlyAllowance =>
      isArabic ? 'المصروف الشهري' : 'Monthly allowance';
  String get dailyTargetAutoAdjusts => isArabic
      ? 'يتحدّث حد الصرف اليومي تلقائياً كل يوم حسب مصاريفك.'
      : 'Your daily spending target adjusts automatically each day.';
  String get allowanceDay => isArabic ? 'يوم نزول المصروف' : 'Allowance day';
  String get orChooseAnyDay =>
      isArabic ? 'أو اختر أي يوم من 1 إلى 28' : 'Or choose any day 1–28';
  String get privacyNote => isArabic
      ? 'كل بياناتك محفوظة على هاتفك فقط. لا حاجة لحساب.'
      : 'Everything stays on your phone. No account needed.';
  String get saving => isArabic ? 'جاري الحفظ...' : 'Saving...';
  String get saveAndStartTracking =>
      isArabic ? 'احفظ وابدأ المتابعة' : 'Save & start tracking';
  String get couldNotSaveBudget => isArabic
      ? 'تعذّر حفظ ميزانيتك. حاول مرة أخرى.'
      : 'Could not save your budget. Please try again.';

  String everyOrdinalDay(int day) {
    if (isArabic) return 'كل يوم $day';
    return 'Every ${_ordinalEn(day)}';
  }

  String dayNumber(int day) => isArabic ? 'يوم $day' : 'Day $day';

  String get chooseAllowanceDayTitle =>
      isArabic ? 'اختر يوم نزول المصروف' : 'Choose allowance day';

  String chooseAllowanceDaySubtitle(int minDay, int maxDay) => isArabic
      ? 'اختر أي يوم من $minDay إلى $maxDay ليبدأ شهرك الجديد فيه دائماً.'
      : 'Pick any day from $minDay to $maxDay so every month has a reset date.';

  // ---------------------------------------------------------------------------
  // Home
  // ---------------------------------------------------------------------------

  String get today => isArabic ? 'اليوم' : 'Today';
  String get yesterday => isArabic ? 'أمس' : 'Yesterday';
  String get used => isArabic ? 'مستخدم' : 'used';
  String get dismiss => isArabic ? 'إخفاء' : 'Dismiss';
  String get couldNotDismissWarnings =>
      isArabic ? 'تعذّر إخفاء التنبيهات.' : 'Could not dismiss warnings.';
  String get quickAddNeedsReview => isArabic
      ? 'استخدم "إضافة مصروف" للعملات الأجنبية أو الصيغ الخاصة.'
      : 'Use "Add expense" for foreign currency or special formats.';
  String get quickAddInvalid => isArabic
      ? 'أدخل الوصف والمبلغ، مثل "كشري 45"'
      : 'Enter a title and amount, like "Koshary 45"';
  String addedExpenseSnack(String title, String formattedAmount) => isArabic
      ? 'تمت إضافة "$title" ($formattedAmount)'
      : 'Added "$title" ($formattedAmount)';
  String get couldNotSaveExpense =>
      isArabic ? 'تعذّر حفظ المصروف.' : 'Could not save expense.';
  String deletedExpenseSnack(String title) =>
      isArabic ? 'تم حذف "$title"' : 'Deleted "$title"';
  String get undo => isArabic ? 'تراجع' : 'Undo';
  String get couldNotDeleteExpense =>
      isArabic ? 'تعذّر حذف المصروف.' : 'Could not delete expense.';
  String get couldNotRestoreExpense =>
      isArabic ? 'تعذّر استعادة المصروف.' : 'Could not restore expense.';
  String get couldNotRefreshBudget =>
      isArabic ? 'تعذّر تحديث ميزانيتك.' : 'Could not refresh your budget.';
  String get couldNotLoadBudget =>
      isArabic ? 'تعذّر تحميل ميزانيتك.' : 'Could not load your budget.';
  String get calculatingDailyTarget => isArabic
      ? 'جاري حساب حدّك اليومي...'
      : 'Calculating your daily target...';

  String get statusOnTrack => isArabic ? 'في الأمان' : 'On track';
  String get statusTightBudget => isArabic ? 'الميزانية ضيقة' : 'Tight budget';
  String get statusOverBudget => isArabic ? 'تخطيت الميزانية' : 'Over budget';

  String get availableToSpendNow =>
      isArabic ? 'المتاح للصرف الآن' : 'Available to spend now';
  String get dailyTarget => isArabic ? 'الحد اليومي' : 'Daily target';
  String get spentToday => isArabic ? 'صُرف اليوم' : 'Spent today';
  String get remainingCycleBudget =>
      isArabic ? 'المتبقي من ميزانية الشهر' : 'Remaining cycle budget';
  String get addExpense => isArabic ? 'إضافة مصروف' : 'Add expense';
  String get addButtonMeta => isArabic ? '30 ثانية' : '30 sec';

  String remainingCycleSummary({
    required double remainingInCycle,
    required double monthlyBudget,
    required int daysLeft,
  }) {
    final budgetDigits = EgpFormatter.compact(monthlyBudget)
        .replaceFirst(EgpFormatter.egpPrefix, '');
    if (!isArabic) {
      final remainingCompact = EgpFormatter.compact(remainingInCycle);
      final daysWord = daysLeft == 1 ? 'day' : 'days';
      return '$remainingCompact / $budgetDigits · $daysLeft $daysWord left';
    }
    final remainingCompact = formatCompactEgp(remainingInCycle);
    return '$remainingCompact / $budgetDigits · متبقي ${_formatArabicDays(daysLeft)}';
  }

  String nextAllowanceCountdown(int daysLeft) {
    final safeDays = daysLeft < 0 ? 0 : daysLeft;
    if (!isArabic) {
      return 'Next allowance in $safeDays ${safeDays == 1 ? 'day' : 'days'}';
    }
    return 'المصروف القادم خلال ${_formatArabicDays(safeDays)}';
  }

  String get todaysExpenses => isArabic ? 'مصاريف اليوم' : "Today's expenses";
  String get viewAll => isArabic ? 'عرض الكل' : 'View all';
  String get noExpensesTodayTitle =>
      isArabic ? 'لا توجد مصاريف اليوم' : 'No expenses today';
  String get noExpensesTodaySubtitle => isArabic
      ? 'سجّل أول مصروف للحفاظ على دقة حدّك اليومي.'
      : 'Log your first expense to keep your daily target accurate.';
  String get quickAddHint =>
      isArabic ? 'إضافة سريعة: كشري 45...' : 'Add: Koshary 45...';
  String get quickAddTooltip => isArabic ? 'إضافة سريعة' : 'Quick add';
  String get quickAddSemantics =>
      isArabic ? 'إضافة مصروف سريع' : 'Quick add expense';

  // ---------------------------------------------------------------------------
  // History
  // ---------------------------------------------------------------------------

  String get calendarMonth => isArabic ? 'الشهر الميلادي' : 'Calendar month';
  String get history => isArabic ? 'السجل' : 'History';
  String get previousMonth => isArabic ? 'الشهر السابق' : 'Previous month';
  String get nextMonth => isArabic ? 'الشهر التالي' : 'Next month';
  String get backToCurrentMonth =>
      isArabic ? 'العودة للشهر الحالي' : 'Back to current month';
  String tapToJumpCurrentMonth(String fullMonthLabel) => isArabic
      ? '$fullMonthLabel، اضغط للعودة للشهر الحالي'
      : '$fullMonthLabel, tap to jump to current month';
  String get loadingExpenses =>
      isArabic ? 'جاري تحميل المصاريف...' : 'Loading expenses...';
  String get couldNotLoadExpenses =>
      isArabic ? 'تعذّر تحميل مصاريفك.' : 'Could not load your expenses.';
  String get couldNotRefreshExpenses =>
      isArabic ? 'تعذّر تحديث مصاريفك.' : 'Could not refresh your expenses.';
  String get noExpensesThisMonth =>
      isArabic ? 'لا توجد مصاريف هذا الشهر' : 'No expenses this month';
  String noExpensesInMonth(String monthLabel) =>
      isArabic ? 'لا توجد مصاريف في $monthLabel' : 'No expenses in $monthLabel';
  String get logExpenseToStartHistory => isArabic
      ? 'سجّل مصروفاً لبدء متابعة سجل مصاريفك.'
      : 'Log an expense to start tracking your spending history.';
  String get nothingRecordedDuringMonth => isArabic
      ? 'لم يتم تسجيل أي مصاريف خلال هذا الشهر.'
      : 'Nothing was recorded during this month.';
  String get searchHint =>
      isArabic ? 'ابحث بالعنوان أو الملاحظة...' : 'Search title or note...';
  String get clearSearch => isArabic ? 'مسح البحث' : 'Clear search';
  String get allCategories => isArabic ? 'الكل' : 'All';
  String expenseCount(int count) {
    if (!isArabic) {
      return '$count ${count == 1 ? 'expense' : 'expenses'}';
    }
    if (count == 0) return '0 مصروف';
    if (count == 1) return 'مصروف واحد';
    if (count == 2) return 'مصروفان';
    if (count >= 3 && count <= 10) return '$count مصاريف';
    return '$count مصروفاً';
  }

  String get clear => isArabic ? 'مسح' : 'Clear';
  String get noMatchingExpenses =>
      isArabic ? 'لا توجد مصاريف مطابقة' : 'No matching expenses';
  String get tryDifferentKeyword => isArabic
      ? 'جرّب كلمة بحث أخرى أو امسح الفلاتر الحالية.'
      : 'Try a different keyword or clear your active filters.';
  String get clearFilters => isArabic ? 'مسح الفلاتر' : 'Clear filters';

  // ---------------------------------------------------------------------------
  // Add / Edit Expense
  // ---------------------------------------------------------------------------

  String get editExpense => isArabic ? 'تعديل المصروف' : 'Edit expense';
  String get close => isArabic ? 'إغلاق' : 'Close';
  String get loadingExpense =>
      isArabic ? 'جاري تحميل المصروف...' : 'Loading expense...';
  String get couldNotLoadExpense =>
      isArabic ? 'تعذّر تحميل المصروف.' : 'Could not load expense.';
  String get expenseNotFound =>
      isArabic ? 'المصروف غير موجود' : 'Expense not found';
  String get mayHaveBeenDeleted =>
      isArabic ? 'ربما تم حذفه.' : 'It may have been deleted.';
  String get goBack => isArabic ? 'رجوع' : 'Go back';
  String get amount => isArabic ? 'المبلغ' : 'Amount';
  String selectCurrencySemantics(String code) =>
      isArabic ? 'اختر العملة، $code' : 'Select currency, $code';
  String get defaultCurrency =>
      isArabic ? 'العملة الافتراضية' : 'Default currency';
  String get savedRate => isArabic ? 'سعر محفوظ' : 'Saved rate';
  String get refresh => isArabic ? 'تحديث' : 'Refresh';
  String get refreshRate => isArabic ? 'تحديث السعر' : 'Refresh rate';
  String quotedAt(String timestamp) =>
      isArabic ? 'وقت السعر $timestamp' : 'Quoted $timestamp';
  String fetchingLiveRate(String code) => isArabic
      ? 'جاري جلب سعر $code المباشر...'
      : 'Fetching live $code rate...';
  String couldNotLoadCurrencyRate(String code) =>
      isArabic ? 'تعذّر تحميل سعر $code.' : "Couldn't load $code rate.";
  String get retry => isArabic ? 'إعادة المحاولة' : 'Retry';
  String get retryOrSwitchToEgp => isArabic
      ? 'أعد المحاولة عند توفر الإنترنت أو حوّل إلى الجنيه للحفظ بدون إنترنت.'
      : 'Retry when online or switch to EGP to save offline.';
  String get rateStatusLive => isArabic ? 'مباشر' : 'Live';
  String get rateStatusCached => isArabic ? 'محفوظ' : 'Cached';
  String get rateStatusUpdating => isArabic ? 'جاري التحديث' : 'Updating';
  String get rateStatusUnavailable => isArabic ? 'غير متاح' : 'Unavailable';
  String get phoneClockBehindWarning => isArabic
      ? 'يبدو أن ساعة هاتفك متأخرة عن توقيت سعر الصرف هذا.'
      : 'Your phone clock appears behind this rate timestamp.';
  String rateAtAttribution(String timestamp, String attribution) => isArabic
      ? 'السعر $timestamp · $attribution'
      : 'Rate $timestamp · $attribution';
  String get titleLabel => isArabic ? 'العنوان' : 'Title';
  String get titleHint => isArabic
      ? 'كشري، تذكرة مترو، سبوتيفاي...'
      : 'Koshary, Metro ticket, Spotify...';
  String get categoryLabelHeading => isArabic ? 'الفئة' : 'Category';
  String get walletLabelHeading => isArabic ? 'المحفظة' : 'Wallet';
  String get dateLabelHeading => isArabic ? 'التاريخ' : 'Date';
  String pickDateSemantics(String dateText) =>
      isArabic ? 'اختر التاريخ، $dateText' : 'Pick date, $dateText';
  String get optionalNote => isArabic ? 'ملاحظة اختيارية' : 'Optional note';
  String get noteHint => isArabic
      ? 'أضف ملاحظة أو مرجع فاتورة أو تفاصيل المشاركة...'
      : 'Add a note, receipt reference, or split info...';
  String get saveChanges => isArabic ? 'حفظ التعديلات' : 'Save changes';
  String get saveExpense => isArabic ? 'حفظ المصروف' : 'Save expense';
  String savedExpenseSnack(String title, String formattedAmount) => isArabic
      ? 'تم حفظ "$title" ($formattedAmount)'
      : 'Saved "$title" ($formattedAmount)';
  String updatedExpenseSnack(String title) =>
      isArabic ? 'تم تحديث "$title"' : 'Updated "$title"';
  String get couldNotSaveExpenseRetry => isArabic
      ? 'تعذّر حفظ المصروف. حاول مرة أخرى.'
      : 'Could not save expense. Please try again.';
  String get checkDeviceClockTitle =>
      isArabic ? 'تحقق من ساعة الهاتف' : 'Check device clock';
  String checkDeviceClockBody({
    required String currencyCode,
    required String timestamp,
    required String rateText,
  }) => isArabic
      ? 'سعر $currencyCode المباشر مؤرّخ في $timestamp وهو متقدم عن ساعة هاتفك. '
            'هل تريد الحفظ بسعر 1 $currencyCode = $rateText EGP على أي حال؟'
      : 'The live $currencyCode rate is timestamped $timestamp, which is ahead '
            'of your device clock. Save using 1 $currencyCode = $rateText EGP anyway?';
  String get cancel => isArabic ? 'إلغاء' : 'Cancel';
  String get useRate => isArabic ? 'استخدم السعر' : 'Use rate';
  String get selectCurrencyTitle =>
      isArabic ? 'اختر العملة' : 'Select currency';
  String get selectCurrencySubtitle => isArabic
      ? 'يتم تحويل العملات الأجنبية للجنيه بأسعار مباشرة أو محفوظة.'
      : 'Foreign currencies convert to EGP using live or cached rates.';

  // ---------------------------------------------------------------------------
  // Expense Details
  // ---------------------------------------------------------------------------

  String get back => isArabic ? 'رجوع' : 'Back';
  String get expenseDetails => isArabic ? 'تفاصيل المصروف' : 'Expense details';
  String get thisExpenseMayHaveBeenDeleted => isArabic
      ? 'ربما تم حذف هذا المصروف.'
      : 'This expense may have been deleted.';
  String originalAmount(String formattedMoney) => isArabic
      ? 'المبلغ الأصلي $formattedMoney'
      : 'Original amount $formattedMoney';
  String get savedEgpAmount =>
      isArabic ? 'المبلغ المحفوظ بالجنيه' : 'Saved EGP amount';
  String get rateUsed => isArabic ? 'السعر المستخدم' : 'Rate used';
  String get rateTimestamp => isArabic ? 'توقيت السعر' : 'Rate timestamp';
  String get lockedSnapshot => isArabic ? 'سعر مثبّت' : 'Locked snapshot';
  String get note => isArabic ? 'ملاحظة' : 'Note';
  String get edit => isArabic ? 'تعديل' : 'Edit';
  String get delete => isArabic ? 'حذف' : 'Delete';
  String get deleting => isArabic ? 'جاري الحذف...' : 'Deleting...';
  String get deleteExpenseTitle =>
      isArabic ? 'حذف المصروف؟' : 'Delete expense?';
  String deleteExpenseBody(String title, String formattedAmount) => isArabic
      ? 'هل تريد حذف "$title" ($formattedAmount) من مصاريفك؟'
      : 'Remove "$title" ($formattedAmount) from your expenses?';

  // ---------------------------------------------------------------------------
  // Settings
  // ---------------------------------------------------------------------------

  String get preferences => isArabic ? 'التفضيلات' : 'Preferences';
  String get settings => isArabic ? 'الإعدادات' : 'Settings';
  String get loadingSettings =>
      isArabic ? 'جاري تحميل الإعدادات...' : 'Loading settings...';
  String get couldNotLoadSettings =>
      isArabic ? 'تعذّر تحميل إعداداتك.' : 'Could not load your settings.';
  String get couldNotRefreshSettings =>
      isArabic ? 'تعذّر تحديث الإعدادات.' : 'Could not refresh settings.';
  String get monthlyBudgetLabel =>
      isArabic ? 'الميزانية الشهرية (ج.م)' : 'Monthly budget (EGP)';
  String get save => isArabic ? 'حفظ' : 'Save';
  String get monthlyBudgetUpdated =>
      isArabic ? 'تم تحديث الميزانية الشهرية' : 'Monthly budget updated';
  String get couldNotUpdateBudget => isArabic
      ? 'تعذّر تحديث الميزانية الشهرية.'
      : 'Could not update monthly budget.';
  String get cycleResetsMonthly =>
      isArabic ? 'تتجدد الدورة شهرياً' : 'Cycle resets monthly';
  String allowanceDaySemantics(int day) =>
      isArabic ? 'يوم نزول المصروف، يوم $day' : 'Allowance day, Day $day';
  String allowanceDayUpdated(int day) => isArabic
      ? 'تم ضبط يوم المصروف على يوم $day'
      : 'Allowance day set to Day $day';
  String get couldNotUpdateAllowanceDay =>
      isArabic ? 'تعذّر تحديث يوم المصروف.' : 'Could not update allowance day.';
  String get theme => isArabic ? 'المظهر' : 'Theme';
  String get themeLight => isArabic ? 'فاتح' : 'Light';
  String get themeDark => isArabic ? 'داكن' : 'Dark';
  String get themeSystem => isArabic ? 'النظام' : 'System';
  String themeOptionSemantics(String label) =>
      isArabic ? 'مظهر $label' : '$label theme';
  String get couldNotUpdateTheme =>
      isArabic ? 'تعذّر تحديث المظهر.' : 'Could not update theme.';

  String get language => isArabic ? 'اللغة' : 'Language';
  String get languageEnglish => 'English';
  String get languageArabic => 'العربية';
  String languageOptionSemantics(String label) =>
      isArabic ? 'لغة $label' : '$label language';
  String get couldNotUpdateLanguage =>
      isArabic ? 'تعذّر تحديث اللغة.' : 'Could not update language.';

  String get currencyRates => isArabic ? 'أسعار الصرف' : 'Currency rates';
  String get refreshing => isArabic ? 'جاري التحديث...' : 'Refreshing...';
  String get refreshRates => isArabic ? 'تحديث الأسعار' : 'Refresh rates';
  String updatedAtAttribution(String timestamp, String attribution) => isArabic
      ? 'آخر تحديث $timestamp · $attribution'
      : 'Updated $timestamp · $attribution';
  String get liveRatesUnavailableOffline => isArabic
      ? 'الأسعار المباشرة غير متاحة بدون إنترنت.'
      : 'Live rates unavailable offline.';
  String get egpTrackingWorksOffline => isArabic
      ? 'متابعة الجنيه تعمل بدون إنترنت. أعد المحاولة عند الاتصال.'
      : 'EGP tracking works offline. Retry when connected.';
  String get fetchingLatestUsdRate => isArabic
      ? 'جاري جلب أحدث سعر صرف للدولار...'
      : 'Fetching latest USD exchange rate...';
  String get couldNotRefreshRates => isArabic
      ? 'تعذّر تحديث أسعار الصرف.'
      : 'Could not refresh exchange rates.';
  String get clearData => isArabic ? 'مسح البيانات' : 'Clear data';
  String get clearingData =>
      isArabic ? 'جاري مسح البيانات...' : 'Clearing data...';
  String get clearAllDataTitle =>
      isArabic ? 'مسح جميع البيانات؟' : 'Clear all data?';
  String get clearAllDataBody => isArabic
      ? 'سيتم حذف جميع المصاريف المحفوظة وإعدادات الميزانية الشهرية وأسعار '
            'الصرف المحفوظة نهائياً. ستعود إلى شاشة الإعداد.'
      : 'This permanently deletes all saved expenses, your monthly budget '
            'settings, and cached exchange rates. You will return to setup.';
  String get couldNotClearData =>
      isArabic ? 'تعذّر مسح بياناتك.' : 'Could not clear your data.';

  // ---------------------------------------------------------------------------
  // Private helpers
  // ---------------------------------------------------------------------------

  static String _ordinalEn(int day) {
    final mod100 = day % 100;
    if (mod100 >= 11 && mod100 <= 13) return '${day}th';
    return switch (day % 10) {
      1 => '${day}st',
      2 => '${day}nd',
      3 => '${day}rd',
      _ => '${day}th',
    };
  }

  static String _formatArabicDays(int days) {
    if (days <= 0) return '0 يوم';
    if (days == 1) return 'يوم واحد';
    if (days == 2) return 'يومان';
    if (days <= 10) return '$days أيام';
    return '$days يوماً';
  }
}
