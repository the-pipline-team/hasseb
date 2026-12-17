// lib/logic/quick_add_parser.dart
//
// Owner: P2 — Logic and Networking (task P2-T2)
// Used by: P4's Quick Add field on Home.
//
// Turns one line of text into an expense draft:
//   "lunch 35"     → title "lunch",  amount 35,  category food
//   "اوبر ١٢٠"      → title "اوبر",   amount 120, category transport
//   "gift 50"      → title "gift",   amount 50,  category null (unknown)
//
// If the category is unknown, the title is empty, or anything about the
// amount is doubtful (needsReview, see parseQuickAdd), P4 opens the full
// Add/Edit form pre-filled with what we found and the original text
// (isComplete == false). Only a clean "<words> <amount>" or
// "<amount> <words>" line in EGP can be saved straight away.
//
// PURE DART: no Flutter imports.

import '../enums/category.dart';

/// What the parser understood from the text.
class QuickAddResult {
  const QuickAddResult({
    required this.title,
    required this.amount,
    required this.category,
    this.needsReview = false,
    this.input = '',
  });

  final String title;
  final double amount;

  /// `null` when no keyword matched.
  final ExpenseCategory? category;

  /// True when something looks doubtful (see [parseQuickAdd]), so the user
  /// must check the pre-filled form before saving.
  final bool needsReview;

  /// The text exactly as the user typed it, so the form can show it next to
  /// the guessed amount when [needsReview] is true.
  final String input;

  /// True when the expense can be saved straight away without the form.
  bool get isComplete => title.isNotEmpty && category != null && !needsReview;
}

/// Reads [input]. Returns `null` when there is no usable amount: no number,
/// a negative number, less than 0.01 or more than [maxQuickAddAmount].
///
/// RULE: when in doubt, open the form. A wrong amount saved silently is
/// worse than one extra tap.
///
/// The amount is checked AS TYPED, before anything is cleaned up, so the
/// evidence of a doubtful amount is never removed first (audit A2):
/// - it must stand alone: start/space before it ("bus-35" is the one
///   allowed joined form), end/space after it. "lunch.35", "35k", "35%",
///   "\$35", "lunch:-35", "lunch --35" → review;
/// - it must be well formed: "1,500", "1,000.50", "0.5", ".5" are; "0,500",
///   ",5", "12,50", "12.345", "35." are not → review;
/// - only one number, and words on one side only: "2 coffee 15",
///   "lunch 35 CAD", "coffee 35 bucks" → review;
/// - the title must be letters only after the amount is removed:
///   "lunch - 35" leaves "lunch -" → review;
/// - a foreign currency word (tatweel ignored: "ريـال") → review.
QuickAddResult? parseQuickAdd(String input) {
  final text = normalizeDigits(input);

  // Every run of digits with the dots and commas joined to it.
  final runs = _numberRun.allMatches(text).toList();
  if (runs.isEmpty) return null;
  final run = runs.first;
  final token = run.group(0)!;

  final before = run.start > 0 ? text[run.start - 1] : null;
  final beforeBefore = run.start > 1 ? text[run.start - 2] : null;
  final after = run.end < text.length ? text[run.end] : null;

  // A minus sign at the start or after a space means a negative amount
  // ("-35 lunch", "lunch -35"). In "bus-35" the dash is only a separator.
  if (before == '-' && (beforeBefore == null || _isSpace(beforeBefore))) {
    return null;
  }
  final joinedHyphen =
      before == '-' && beforeBefore != null && _isLetter(beforeBefore);

  final amount = _lenientAmount(token);
  if (amount == null || amount < 0.01 || amount > maxQuickAddAmount) {
    return null;
  }

  // The title is the text without the amount (and without the "bus-35"
  // dash). Nothing else is stripped: leftover symbols must stay visible to
  // the letters-only check below.
  final cutStart = joinedHyphen ? run.start - 1 : run.start;
  final title = text
      .replaceRange(cutStart, run.end, ' ')
      .replaceAll(_spaces, ' ')
      .trim();

  final cleanStart = before == null || _isSpace(before) || joinedHyphen;
  final cleanEnd = after == null || _isSpace(after);
  final wordsBefore = _anyLetter.hasMatch(text.substring(0, cutStart));
  final wordsAfter = _anyLetter.hasMatch(text.substring(run.end));

  final needsReview =
      !cleanStart ||
      !cleanEnd ||
      !_wellFormed.hasMatch(token) ||
      runs.length > 1 ||
      (wordsBefore && wordsAfter) ||
      !_lettersOnly.hasMatch(title) ||
      _mentionsForeignCurrency(title);

  return QuickAddResult(
    title: title,
    amount: amount,
    category: guessCategory(title),
    needsReview: needsReview,
    input: input,
  );
}

/// Digits plus any dots and commas joined to them: "35", "1,500", ".5",
/// "1.2,345", "35.", ",5".
final RegExp _numberRun = RegExp(r'[\d.,]*\d[\d.,]*');

/// A well-formed EGP amount: a whole number with no leading zero (or 0),
/// or 1–3 digits then ",000" groups, then up to 2 decimals; or ".5"/".25".
final RegExp _wellFormed = RegExp(
  r'^(?:(?:0|[1-9]\d*|[1-9]\d{0,2}(?:,\d{3})+)(?:\.\d{1,2})?|\.\d{1,2})$',
);

/// Best guess at the amount, even when the token is not well formed, so the
/// form opens pre-filled. A comma is removed only between digit groups:
/// "1,500" → 1500, while "12,50" stays "12" (never misread as 1250).
double? _lenientAmount(String token) {
  final cleaned = token.replaceAll(_groupComma, '');
  final match = _firstNumber.firstMatch(cleaned);
  return match == null ? null : double.parse(match.group(0)!);
}

// Compiled once, not on every keystroke (reviewer #8).
final RegExp _spaces = RegExp(r'\s+');
final RegExp _groupComma = RegExp(r'(?<=\d),(?=\d{3}(?!\d))');
final RegExp _firstNumber = RegExp(r'\d+(\.\d+)?|\.\d+');

bool _isSpace(String char) => char.trim().isEmpty;
bool _isLetter(String char) => _anyLetter.hasMatch(char);

final RegExp _anyLetter = RegExp(r'\p{L}', unicode: true);

/// Letters (any language) and spaces only. `unicode: true` is required,
/// otherwise Dart reads `\p{L}` as the plain letters "p{L}".
final RegExp _lettersOnly = RegExp(r'^[\p{L}\s]+$', unicode: true);

/// Quick Add saves EGP only. Any sign of another currency → form, where P5
/// can choose the currency and get a real rate. Checked on the title (the
/// line without the amount), so placement does not matter: "35 coffee dhs",
/// "lunch JPY 35" and "coffee 35 dhs" are all caught (review round 2).
/// Tatweel (ـ, U+0640) is removed first: "ريـال" → "ريال".
bool _mentionsForeignCurrency(String title) {
  final cleaned = title.replaceAll('ـ', '');
  final lower = cleaned.toLowerCase();
  if (_currencyStems.any(lower.contains)) return true;
  // Split at non-letters AND where Arabic meets Latin, so an Arabic prefix
  // glued to a code is its own word: "بالUSD" → "بال" + "USD" (audit R3-1).
  final spaced = cleaned.replaceAllMapped(_scriptBoundary, (_) => ' ');
  for (final word in spaced.split(_nonLetters)) {
    if (word.isEmpty) continue;
    final w = word.toLowerCase();
    if (_currencyWords.contains(w)) return true;
    if (_isForeignIsoCode(word)) return true;
  }
  return false;
}

/// A foreign currency code (audit R4-1):
/// - ANY standalone three capital Latin letters except EGP, known or not
///   ("XCG", "ZWG", a code added after this list was written). The cost is
///   that brand names like "KFC 35" also open the form once: when in doubt,
///   open the form;
/// - in lower case, only codes in [_isoCodes], and codes that are everyday
///   English words ("try", "top", "pen") never.
bool _isForeignIsoCode(String word) {
  if (word.length != 3 || word.toUpperCase() == 'EGP') return false;
  if (_threeCapitals.hasMatch(word)) return true;
  final upper = word.toUpperCase();
  return _isoCodes.contains(upper) &&
      !_englishWordCodes.contains(word.toLowerCase());
}

final RegExp _threeCapitals = RegExp(r'^[A-Z]{3}$');

final RegExp _scriptBoundary = RegExp(
  r'(?<=[؀-ۿ])(?=[A-Za-z])|(?<=[A-Za-z])(?=[؀-ۿ])',
);
final RegExp _nonLetters = RegExp(r'[^\p{L}]+', unicode: true);

/// Active ISO 4217 currency codes, checked against the ISO 4217 list as of
/// December 2026 (includes XCG, amendment 176, and ZWG, amendment 177).
/// Used for LOWER-CASE matching; capitals are caught without a list.
const Set<String> _isoCodes = {
  'AED', 'AFN', 'ALL', 'AMD', 'ANG', 'AOA', 'ARS', 'AUD', 'AWG', 'AZN', //
  'BAM', 'BBD', 'BDT', 'BGN', 'BHD', 'BIF', 'BMD', 'BND', 'BOB', 'BOV', //
  'BRL', 'BSD', 'BTN', 'BWP', 'BYN', 'BZD', 'CAD', 'CDF', 'CHE', 'CHF', //
  'CHW', 'CLF', 'CLP', 'CNY', 'COP', 'COU', 'CRC', 'CUC', 'CUP', 'CVE', //
  'CZK', 'DJF', 'DKK', 'DOP', 'DZD', 'EGP', 'ERN', 'ETB', 'EUR', 'FJD', //
  'FKP', 'GBP', 'GEL', 'GHS', 'GIP', 'GMD', 'GNF', 'GTQ', 'GYD', 'HKD', //
  'HNL', 'HTG', 'HUF', 'IDR', 'ILS', 'INR', 'IQD', 'IRR', 'ISK', 'JMD', //
  'JOD', 'JPY', 'KES', 'KGS', 'KHR', 'KMF', 'KPW', 'KRW', 'KWD', 'KYD', //
  'KZT', 'LAK', 'LBP', 'LKR', 'LRD', 'LSL', 'LYD', 'MAD', 'MDL', 'MGA', //
  'MKD', 'MMK', 'MNT', 'MOP', 'MRU', 'MUR', 'MVR', 'MWK', 'MXN', 'MXV', //
  'MYR', 'MZN', 'NAD', 'NGN', 'NIO', 'NOK', 'NPR', 'NZD', 'OMR', 'PAB', //
  'PEN', 'PGK', 'PHP', 'PKR', 'PLN', 'PYG', 'QAR', 'RON', 'RSD', 'RUB', //
  'RWF', 'SAR', 'SBD', 'SCR', 'SDG', 'SEK', 'SGD', 'SHP', 'SLE', 'SLL', //
  'SOS', 'SRD', 'SSP', 'STN', 'SVC', 'SYP', 'SZL', 'THB', 'TJS', 'TMT', //
  'TND', 'TOP', 'TRY', 'TTD', 'TWD', 'TZS', 'UAH', 'UGX', 'USD', 'USN', //
  'UYI', 'UYU', 'UYW', 'UZS', 'VED', 'VES', 'VND', 'VUV', 'WST', 'XAF', //
  'XAG', 'XAU', 'XCD', 'XCG', 'XDR', 'XOF', 'XPF', 'YER', 'ZAR', 'ZMW', //
  'ZWG', 'ZWL', //
};

/// ISO codes that are also common words in lower case.
const Set<String> _englishWordCodes = {
  'all', 'bob', 'cop', 'cup', 'gel', 'mad', 'mop', 'pen', 'top', 'try', //
  'sos', 'ron', 'nad', 'bam', 'php', 'ang', 'ils', 'cve', 'kes', 'lak', //
};

/// Matched anywhere inside a word ("dollars", "بالدولار", "dolar").
const List<String> _currencyStems = [
  'dollar', 'dolar', 'doller', 'euro', 'riyal', 'riyals', 'dirham', 'derham',
  'sterling', 'dinar', 'yen', 'yuan', 'rupee', 'lira', 'franc', 'buck', //
  'peso', //
  'دولار', 'يورو', 'ريال', 'درهم', 'استرليني', 'دينار', 'ليرة',
  // Arabic broken plurals do not contain the singular (reviewer #2):
  // دراهم ≠ …درهم…, دنانير ≠ …دينار…, ليرات ≠ …ليرة….
  'دراهم', 'دنانير', 'ليرات', 'ليره', 'يوان', 'روبية', 'روبيه', 'فرنك',
  'بيزو',
];

/// Matched only as whole words, because they are short: ISO codes the app
/// supports plus common ones it does not, and short local aliases.
const Set<String> _currencyWords = {
  'usd', 'eur', 'gbp', 'sar', 'aed', //
  'jpy', 'cny', 'cad', 'aud', 'chf', 'kwd', 'qar', 'bhd', 'omr', 'jod', //
  'inr', 'rub', 'sek', 'nok', 'dkk', 'nzd', 'hkd', 'sgd', 'zar', //
  'dh', 'dhs', 'sr', 'rs', 'quid', 'usdt', //
  // Whole words only: as stems they would hit "trial" or "material".
  'rial', 'rials', 'ryal', 'ryals', 'ين', //
};

/// Blocks typos like "lunch 350000000". P5's form allows anything valid.
const double maxQuickAddAmount = 1000000;

/// Converts Arabic (٠١٢) and Persian (۰۱۲) digits to 0-9, the Arabic
/// decimal mark (٫) to a dot and the Arabic thousands mark (٬) to a comma.
String normalizeDigits(String input) {
  final buffer = StringBuffer();
  for (final rune in input.runes) {
    if (rune >= 0x0660 && rune <= 0x0669) {
      buffer.writeCharCode(0x30 + rune - 0x0660); // Arabic-Indic digit
    } else if (rune >= 0x06F0 && rune <= 0x06F9) {
      buffer.writeCharCode(0x30 + rune - 0x06F0); // Persian digit
    } else if (rune == 0x066B) {
      buffer.write('.'); // Arabic decimal separator ٫
    } else if (rune == 0x066C) {
      buffer.write(','); // Arabic thousands separator ٬
    } else {
      buffer.writeCharCode(rune);
    }
  }
  return buffer.toString();
}

/// Finds a category from keywords in [title], or `null` if none match.
ExpenseCategory? guessCategory(String title) {
  for (final word in title.toLowerCase().split(' ')) {
    // Also try without the Arabic "ال" (the): "الأكل" → "أكل".
    final bare = word.startsWith('ال') && word.length > 3
        ? word.substring(2)
        : word;
    final category = _keywords[word] ?? _keywords[bare];
    if (category != null) return category;
  }
  return null;
}

/// Common words students type, in English, Arabic and Franco-Arabic.
const Map<String, ExpenseCategory> _keywords = {
  // Food
  'food': ExpenseCategory.food, 'lunch': ExpenseCategory.food,
  'breakfast': ExpenseCategory.food, 'dinner': ExpenseCategory.food,
  'coffee': ExpenseCategory.food, 'snack': ExpenseCategory.food,
  'koshary': ExpenseCategory.food, 'tea': ExpenseCategory.food,
  'أكل': ExpenseCategory.food, 'اكل': ExpenseCategory.food,
  'غدا': ExpenseCategory.food, 'فطار': ExpenseCategory.food,
  'عشا': ExpenseCategory.food, 'قهوة': ExpenseCategory.food,
  'كشري': ExpenseCategory.food, 'شاي': ExpenseCategory.food,
  'akl': ExpenseCategory.food, 'fetar': ExpenseCategory.food,
  // Transport
  'uber': ExpenseCategory.transport, 'taxi': ExpenseCategory.transport,
  'metro': ExpenseCategory.transport, 'bus': ExpenseCategory.transport,
  'transport': ExpenseCategory.transport,
  'اوبر': ExpenseCategory.transport, 'أوبر': ExpenseCategory.transport,
  'مترو': ExpenseCategory.transport, 'مواصلات': ExpenseCategory.transport,
  'ميكروباص': ExpenseCategory.transport, 'تاكسي': ExpenseCategory.transport,
  'mwaslat': ExpenseCategory.transport,
  // Phone & internet
  'recharge': ExpenseCategory.phoneInternet,
  'internet': ExpenseCategory.phoneInternet,
  'data': ExpenseCategory.phoneInternet, 'phone': ExpenseCategory.phoneInternet,
  'رصيد': ExpenseCategory.phoneInternet, 'باقة': ExpenseCategory.phoneInternet,
  'نت': ExpenseCategory.phoneInternet, 'raseed': ExpenseCategory.phoneInternet,
  // Study materials
  'book': ExpenseCategory.studyMaterials,
  'print': ExpenseCategory.studyMaterials,
  'notes': ExpenseCategory.studyMaterials,
  'copies': ExpenseCategory.studyMaterials,
  'كتاب': ExpenseCategory.studyMaterials,
  'ملزمة': ExpenseCategory.studyMaterials,
  'طباعة': ExpenseCategory.studyMaterials,
  'ورق': ExpenseCategory.studyMaterials,
  'malzama': ExpenseCategory.studyMaterials,
  // Outings
  'cinema': ExpenseCategory.outings, 'movie': ExpenseCategory.outings,
  'outing': ExpenseCategory.outings, 'سينما': ExpenseCategory.outings,
  'خروجة': ExpenseCategory.outings, 'khoroga': ExpenseCategory.outings,
  // Bills
  'bill': ExpenseCategory.bills, 'rent': ExpenseCategory.bills,
  'electricity': ExpenseCategory.bills, 'فاتورة': ExpenseCategory.bills,
  'كهربا': ExpenseCategory.bills, 'ايجار': ExpenseCategory.bills,
  // Health
  'medicine': ExpenseCategory.health, 'pharmacy': ExpenseCategory.health,
  'doctor': ExpenseCategory.health, 'دوا': ExpenseCategory.health,
  'صيدلية': ExpenseCategory.health, 'دكتور': ExpenseCategory.health,
};
