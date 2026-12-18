import 'package:material_ui/material_ui.dart';

import '../../enums/category.dart';
import '../../enums/wallet.dart';
import '../../models/expense.dart';

/// Shared icon mapping for spending categories across pages.
IconData categoryIcon(ExpenseCategory category) => switch (category) {
  ExpenseCategory.food => Icons.restaurant_outlined,
  ExpenseCategory.transport => Icons.directions_bus_outlined,
  ExpenseCategory.phoneInternet => Icons.wifi_outlined,
  ExpenseCategory.studyMaterials => Icons.menu_book_outlined,
  ExpenseCategory.outings => Icons.local_activity_outlined,
  ExpenseCategory.bills => Icons.receipt_outlined,
  ExpenseCategory.health => Icons.medical_services_outlined,
  ExpenseCategory.other => Icons.category_outlined,
};

/// Shared icon mapping for payment wallets across pages.
IconData walletIcon(Wallet wallet) => switch (wallet) {
  Wallet.cash => Icons.payments_outlined,
  Wallet.card => Icons.credit_card_outlined,
  Wallet.mobileWallet => Icons.smartphone_rounded,
};

/// Finds an expense in [expenses] by exact [rawId] or URL-decoded [rawId].
Expense? findExpenseById(List<Expense> expenses, String rawId) {
  for (final expense in expenses) {
    if (expense.id == rawId) return expense;
  }
  try {
    final decoded = Uri.decodeComponent(rawId);
    if (decoded != rawId) {
      for (final expense in expenses) {
        if (expense.id == decoded) return expense;
      }
    }
  } on ArgumentError {
    // Ignore malformed percent-encoding and treat as not found.
  }
  return null;
}
