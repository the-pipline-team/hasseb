// lib/enums/category.dart
//
// Owner: P1 — Core and Data (task P1-T1)
//
// The fixed list of spending categories that an Expense can belong to.
//
// WHY THE ENUM IS CALLED `ExpenseCategory` AND NOT `Category`:
// Flutter's `package:flutter/foundation.dart` (re-exported by
// `package:flutter/material.dart`) already defines a class named `Category`.
// If we named our enum `Category`, every page that imports both
// material.dart and this file would get an "ambiguous import" compile error.
// Using `ExpenseCategory` avoids that conflict for P3, P4, P5 and P6.
//
// This file is PURE DART: it must not import Flutter. P2's pure logic
// (parser, statistics) imports this enum, and P2's logic must stay
// independent of Flutter.

/// A spending category for an expense.
///
/// Each value has:
/// - [jsonValue]: the stable string written to SharedPreferences. It is
///   separate from the Dart name, so renaming a value in code never breaks
///   data that users have already saved.
/// - [label]: an English display name.
/// - [arabicLabel]: an Arabic display name.
enum ExpenseCategory {
  food('food', 'Food', 'أكل'),
  transport('transport', 'Transport', 'مواصلات'),
  phoneInternet('phone_internet', 'Phone & Internet', 'موبايل وإنترنت'),
  studyMaterials('study_materials', 'Study Materials', 'أدوات دراسية'),
  outings('outings', 'Outings', 'خروجات'),
  bills('bills', 'Bills', 'فواتير'),
  health('health', 'Health', 'صحة'),

  /// Catch-all category. It is also the safe fallback when stored data
  /// contains a category this version of the app does not recognise.
  other('other', 'Other', 'أخرى');

  // Enhanced-enum constructor: every value above passes these three strings.
  const ExpenseCategory(this.jsonValue, this.label, this.arabicLabel);

  /// The exact string stored in JSON. Never change an existing value.
  final String jsonValue;

  /// English name for display.
  final String label;

  /// Arabic name for display.
  final String arabicLabel;

  /// Converts the enum to its stored JSON form.
  String toJson() => jsonValue;

  /// Returns the matching category, or `null` if [value] is not a known
  /// category (for example a typo, an empty string, or a value written by a
  /// newer app version).
  ///
  /// Use this when the caller needs to know that the value was unknown.
  static ExpenseCategory? tryParse(Object? value) {
    if (value is! String) return null;
    for (final category in ExpenseCategory.values) {
      if (category.jsonValue == value) return category;
    }
    return null;
  }

  /// Reads a category from JSON.
  ///
  /// - Missing, `null`, empty or non-string value → throws [FormatException].
  ///   `category` is a REQUIRED field, so its absence means the record is
  ///   broken, exactly like a missing `id` or `amount`.
  /// - A non-empty string that this app version doesn't know (for example a
  ///   category added by a newer version) → falls back to
  ///   [ExpenseCategory.other]. The expense stays visible in History instead
  ///   of being lost (TASKS.md: "Malformed data must be recoverable").
  static ExpenseCategory fromJson(Object? value) {
    if (value is! String || value.trim().isEmpty) {
      throw FormatException(
        'Field "category" is required and must be a string',
        value,
      );
    }
    return tryParse(value) ?? ExpenseCategory.other;
  }
}
