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
// If the category is unknown or the title is empty, P4 opens the full
// Add/Edit form pre-filled with what we found (isComplete == false).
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
  });

  final String title;
  final double amount;

  /// `null` when no keyword matched.
  final ExpenseCategory? category;

  /// True when something looks doubtful (see [parseQuickAdd]), so the user
  /// must check the pre-filled form before saving.
  final bool needsReview;

  /// True when the expense can be saved straight away without the form.
  bool get isComplete => title.isNotEmpty && category != null && !needsReview;
}

/// Reads [input]. Returns `null` when there is no usable amount: no number,
/// a negative number, less than 0.01 or more than [maxQuickAddAmount].
///
/// RULE: when in doubt, open the form. A wrong amount saved silently is
/// worse than one extra tap.
QuickAddResult? parseQuickAdd(String input) {
  // Remove a thousands comma only between digit groups: "1,500" → "1500".
  // "12,50" keeps its comma, so it is never misread as 1250.
  final text = normalizeDigits(input)
      .replaceAll(RegExp(r'(?<=\d),(?=\d{3}(?!\d))'), '');

  // "35", "35.5" or ".5".
  final match = RegExp(r'\d+(\.\d+)?|\.\d+').firstMatch(text);
  if (match == null) return null;

  // A minus sign at the start or after a space means a negative amount
  // ("-35 lunch", "lunch -35"). In "bus-35" the dash is only a separator.
  if (match.start > 0 && text[match.start - 1] == '-') {
    if (match.start == 1 || text[match.start - 2].trim().isEmpty) return null;
  }

  final number = match.group(0)!;
  final amount = double.parse(number);
  if (amount < 0.01 || amount > maxQuickAddAmount) return null;

  // The title is everything except the number. Extra spaces and leftover
  // separators at the ends are removed: "bus-35" → "bus".
  final title = text
      .replaceRange(match.start, match.end, ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll(RegExp(r'^[\s\-+:=.,]+|[\s\-+:=.,]+$'), '');

  // Doubtful cases → the form opens instead of saving:
  final decimals = number.contains('.') ? number.split('.').last.length : 0;
  final needsReview =
      decimals > 2 || // "12.345" is not a whole number of piastres
      !_lettersOnly.hasMatch(title) || // "lunch $", "lunch %", "coffee 15"
      _mentionsForeignCurrency(title); // "coffee usd", "بالدولار"

  return QuickAddResult(
    title: title,
    amount: amount,
    category: guessCategory(title),
    needsReview: needsReview,
  );
}

/// Letters (any language) and spaces only. `unicode: true` is required,
/// otherwise Dart reads `\p{L}` as the plain letters "p{L}".
final RegExp _lettersOnly = RegExp(r'^[\p{L}\s]+$', unicode: true);

/// Quick Add saves EGP only. Any sign of another currency → form, where P5
/// can choose the currency and get a real rate.
/// Matches anywhere in the word, so "dollars" and "بالدولار" are caught too.
bool _mentionsForeignCurrency(String title) {
  final lower = title.toLowerCase();
  return _currencyWords.any(lower.contains);
}

const List<String> _currencyWords = [
  'usd', 'eur', 'gbp', 'sar', 'aed', //
  'dollar', 'euro', 'riyal', 'dirham', 'sterling', //
  'دولار', 'يورو', 'ريال', 'درهم', 'استرليني',
];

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
  'أكل': ExpenseCategory.food, 'اكل': ExpenseCategory.food,
  'غدا': ExpenseCategory.food, 'فطار': ExpenseCategory.food,
  'عشا': ExpenseCategory.food, 'قهوة': ExpenseCategory.food,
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
