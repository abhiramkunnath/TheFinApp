import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:file_selector/file_selector.dart' as fs;
import 'package:uuid/uuid.dart';

void main() {
  runApp(const FinApp());
}

const defaultCategories = <String>[
  'General',
  'Income',
  'Housing',
  'Transportation',
  'Food',
  'Shopping',
  'Health',
  'Entertainment',
  'Investments',
  'Savings',
  'Misc',
];

class AppSettings extends ChangeNotifier {
  static const _prefCurrency = 'pref_currency_code';
  static const _prefTheme = 'pref_theme_mode';

  ThemeMode themeMode = ThemeMode.dark;
  String currencyCode = 'INR';

  AppSettings() {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    currencyCode = prefs.getString(_prefCurrency) ?? currencyCode;
    final themeString = prefs.getString(_prefTheme);
    if (themeString != null) {
      themeMode = themeString == 'dark'
          ? ThemeMode.dark
          : (themeString == 'light' ? ThemeMode.light : ThemeMode.system);
    }
    notifyListeners();
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefCurrency, currencyCode);
    await prefs.setString(
        _prefTheme,
        themeMode == ThemeMode.dark
            ? 'dark'
            : (themeMode == ThemeMode.light ? 'light' : 'system'));
  }

  void toggleTheme(bool isDark) {
    themeMode = isDark ? ThemeMode.dark : ThemeMode.light;
    notifyListeners();
    _persist();
  }

  void setCurrency(String code) {
    currencyCode = code;
    notifyListeners();
    _persist();
  }
}

enum TransactionType { income, expense, transfer }

class Account {
  Account({required this.id, required this.name});
  final String id;
  final String name;
}

class MoneyTxn {
  MoneyTxn({
    required this.id,
    required this.type,
    required this.amount,
    required this.date,
    required this.title,
    this.accountId,
    this.toAccountId,
    this.category = 'General',
    this.note,
  });

  final String id;
  final TransactionType type;
  final double amount;
  final DateTime date;
  final String title;
  final String? accountId;
  final String? toAccountId;
  final String category;
  final String? note;

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type.name,
        'amount': amount,
        'date': date.toIso8601String(),
        'title': title,
        'accountId': accountId,
        'toAccountId': toAccountId,
        'category': category,
        'note': note,
      };

  factory MoneyTxn.fromJson(Map<String, dynamic> json) => MoneyTxn(
        id: json['id'] ?? const Uuid().v4(),
        type: TransactionType.values.firstWhere(
          (t) => t.name == json['type'],
          orElse: () => TransactionType.expense,
        ),
        amount: (json['amount'] as num?)?.toDouble() ?? 0,
        date: DateTime.tryParse(json['date'] ?? '') ?? DateTime.now(),
        title: json['title'] ?? 'Transaction',
        accountId: json['accountId'],
        toAccountId: json['toAccountId'],
        category: json['category'] ?? 'General',
        note: json['note'],
      );
}

class RecurringItem {
  RecurringItem({
    required this.id,
    required this.type,
    required this.amount,
    required this.accountId,
    required this.nextDate,
    required this.cadence,
    this.toAccountId,
    this.label = 'Recurring',
  });

  final String id;
  final TransactionType type;
  final double amount;
  final String accountId;
  final String? toAccountId;
  final DateTime nextDate;
  final String cadence;
  final String label;

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type.name,
        'amount': amount,
        'accountId': accountId,
        'toAccountId': toAccountId,
        'nextDate': nextDate.toIso8601String(),
        'cadence': cadence,
        'label': label,
      };

  factory RecurringItem.fromJson(Map<String, dynamic> json) => RecurringItem(
        id: json['id'] ?? const Uuid().v4(),
        type: TransactionType.values.firstWhere(
          (t) => t.name == json['type'],
          orElse: () => TransactionType.expense,
        ),
        amount: (json['amount'] as num?)?.toDouble() ?? 0,
        accountId: json['accountId'] ?? '',
        toAccountId: json['toAccountId'],
        nextDate: DateTime.tryParse(json['nextDate'] ?? '') ?? DateTime.now(),
        cadence: json['cadence'] ?? 'Monthly',
        label: json['label'] ?? 'Recurring',
      );
}

class BorrowItem {
  BorrowItem({
    required this.id,
    required this.person,
    required this.amount,
    required this.accountId,
    required this.isLent,
    required this.startDate,
    required this.dueDate,
    this.note,
    this.settled = false,
  });

  final String id;
  final String person;
  final double amount;
  final String accountId;
  final bool isLent; // true = you lent, false = you borrowed
  final DateTime startDate;
  final DateTime dueDate;
  final String? note;
  final bool settled;

  Map<String, dynamic> toJson() => {
        'id': id,
        'person': person,
        'amount': amount,
        'accountId': accountId,
        'isLent': isLent,
        'startDate': startDate.toIso8601String(),
        'dueDate': dueDate.toIso8601String(),
        'note': note,
        'settled': settled,
      };

  factory BorrowItem.fromJson(Map<String, dynamic> json) => BorrowItem(
        id: json['id'] ?? const Uuid().v4(),
        person: json['person'] ?? 'Person',
        amount: (json['amount'] as num?)?.toDouble() ?? 0,
        accountId: json['accountId'] ?? '',
        isLent: json['isLent'] == true,
        startDate: DateTime.tryParse(json['startDate'] ?? '') ?? DateTime.now(),
        dueDate: DateTime.tryParse(json['dueDate'] ?? '') ?? DateTime.now(),
        note: json['note'],
        settled: json['settled'] == true,
      );
}

class FinanceStore extends ChangeNotifier {
  static const _storageKey = 'fin_data';
  final _id = const Uuid();

  final List<Account> accounts = [];
  final List<MoneyTxn> transactions = [];
  final List<RecurringItem> recurring = [];
  final List<BorrowItem> loans = [];
  final List<String> categories = [...defaultCategories];

  FinanceStore() {
    _hydrate();
  }

  Future<void> _hydrate() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);
    if (raw == null) return;
    try {
      final data = jsonDecode(raw);
      if (data is Map<String, dynamic>) {
        await importFromJson(Map<String, dynamic>.from(data));
      }
    } catch (_) {
      // ignore corrupt cache
    }
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_storageKey, jsonEncode(toJson()));
  }

  double accountBalance(String accountId) {
    double balance = 0;
    for (final txn in transactions) {
      switch (txn.type) {
        case TransactionType.income:
          if (txn.accountId == accountId) balance += txn.amount;
          break;
        case TransactionType.expense:
          if (txn.accountId == accountId) balance -= txn.amount;
          break;
        case TransactionType.transfer:
          if (txn.accountId == accountId) balance -= txn.amount;
          if (txn.toAccountId == accountId) balance += txn.amount;
          break;
      }
    }
    return balance;
  }

  double totalBalance() =>
      accounts.fold(0, (sum, a) => sum + accountBalance(a.id));

  Map<String, double> monthlySummary(DateTime month) {
    double income = 0, expense = 0;
    for (final txn in transactions) {
      if (txn.date.year == month.year && txn.date.month == month.month) {
        if (txn.type == TransactionType.income) income += txn.amount;
        if (txn.type == TransactionType.expense) expense += txn.amount;
      }
    }
    return {'income': income, 'expense': expense, 'net': income - expense};
  }

  Map<String, double> expensesByCategoryForMonth(DateTime month) {
    final totals = <String, double>{};
    for (final txn in transactions) {
      if (txn.type != TransactionType.expense) continue;
      if (txn.date.year == month.year && txn.date.month == month.month) {
        totals[txn.category] = (totals[txn.category] ?? 0) + txn.amount;
      }
    }
    return totals;
  }

  List<MoneyTxn> monthTxns(DateTime month) => transactions
      .where(
          (txn) => txn.date.year == month.year && txn.date.month == month.month)
      .toList()
    ..sort((a, b) => b.date.compareTo(a.date));

  List<RecurringItem> upcomingRecurring() {
    final items = [...recurring];
    items.sort((a, b) => a.nextDate.compareTo(b.nextDate));
    return items.take(5).toList();
  }

  Future<void> _applyRecurringDue() async {
    final today = DateTime.now();
    final todayDate = DateTime(today.year, today.month, today.day);
    var changed = false;

    for (var i = 0; i < recurring.length; i++) {
      final item = recurring[i];
      var nextDate =
          DateTime(item.nextDate.year, item.nextDate.month, item.nextDate.day);
      var advanced = false;

      while (!nextDate.isAfter(todayDate)) {
        // Skip transfers without a target account to avoid invalid entries.
        if (item.type != TransactionType.transfer || item.toAccountId != null) {
          ensureCategory('Recurring');
          transactions.add(MoneyTxn(
            id: _id.v4(),
            type: item.type,
            amount: item.amount,
            date: nextDate,
            title: item.label,
            accountId: item.accountId,
            toAccountId:
                item.type == TransactionType.transfer ? item.toAccountId : null,
            category: 'Recurring',
            note: 'Recurring ${item.cadence.toLowerCase()}',
          ));
          changed = true;
        }

        nextDate = _advanceRecurringDate(nextDate, item.cadence);
        advanced = true;
      }

      if (advanced) {
        recurring[i] = RecurringItem(
          id: item.id,
          type: item.type,
          amount: item.amount,
          accountId: item.accountId,
          toAccountId: item.toAccountId,
          nextDate: nextDate,
          cadence: item.cadence,
          label: item.label,
        );
        changed = true;
      }
    }

    if (changed) {
      notifyListeners();
      await _persist();
    }
  }

  DateTime _advanceRecurringDate(DateTime start, String cadence) {
    switch (cadence.toLowerCase()) {
      case 'weekly':
        return start.add(const Duration(days: 7));
      case 'monthly':
        return DateTime(start.year, start.month + 1, start.day);
      case 'quarterly':
        return DateTime(start.year, start.month + 3, start.day);
      case 'yearly':
        return DateTime(start.year + 1, start.month, start.day);
      default:
        return DateTime(start.year, start.month + 1, start.day);
    }
  }

  void ensureCategory(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    final exists = categories
        .any((c) => c.toLowerCase().trim() == trimmed.toLowerCase().trim());
    if (!exists) {
      categories.add(trimmed);
      notifyListeners();
      _persist();
    }
  }

  void addCategory(String name) {
    ensureCategory(name);
  }

  void renameCategory(String oldName, String newName) {
    final trimmed = newName.trim();
    if (trimmed.isEmpty) return;
    final idx = categories.indexWhere(
        (c) => c.toLowerCase().trim() == oldName.toLowerCase().trim());
    if (idx == -1) return;
    categories[idx] = trimmed;
    for (var i = 0; i < transactions.length; i++) {
      if (transactions[i].category == oldName) {
        transactions[i] = MoneyTxn(
          id: transactions[i].id,
          type: transactions[i].type,
          amount: transactions[i].amount,
          date: transactions[i].date,
          title: transactions[i].title,
          accountId: transactions[i].accountId,
          toAccountId: transactions[i].toAccountId,
          category: trimmed,
          note: transactions[i].note,
        );
      }
    }
    notifyListeners();
    _persist();
  }

  void removeCategory(String name) {
    if (name.toLowerCase().trim() == 'general') return;
    categories.removeWhere(
        (c) => c.toLowerCase().trim() == name.toLowerCase().trim());
    for (var i = 0; i < transactions.length; i++) {
      if (transactions[i].category == name) {
        transactions[i] = MoneyTxn(
          id: transactions[i].id,
          type: transactions[i].type,
          amount: transactions[i].amount,
          date: transactions[i].date,
          title: transactions[i].title,
          accountId: transactions[i].accountId,
          toAccountId: transactions[i].toAccountId,
          category: 'General',
          note: transactions[i].note,
        );
      }
    }
    if (!categories.contains('General')) {
      categories.insert(0, 'General');
    }
    notifyListeners();
    _persist();
  }

  void addAccount(String name,
      {double openingBalance = 0, DateTime? openingDate}) {
    final account = Account(id: _id.v4(), name: name.trim());
    accounts.add(account);
    if (openingBalance != 0) {
      transactions.add(MoneyTxn(
        id: _id.v4(),
        type: openingBalance >= 0
            ? TransactionType.income
            : TransactionType.expense,
        amount: openingBalance.abs(),
        date: openingDate ?? DateTime.now(),
        title: 'Balance adjustment',
        accountId: account.id,
        category: 'Balance adjustment',
        note: 'Opening balance',
      ));
    }
    notifyListeners();
    _persist();
  }

  void addTxn({
    required TransactionType type,
    required double amount,
    required DateTime date,
    required String title,
    required String accountId,
    String? toAccountId,
    String category = 'General',
    String? note,
  }) {
    ensureCategory(category);
    transactions.add(MoneyTxn(
      id: _id.v4(),
      type: type,
      amount: amount,
      date: date,
      title: title.isEmpty ? 'Transaction' : title,
      accountId: accountId,
      toAccountId: toAccountId,
      category: category,
      note: note,
    ));
    notifyListeners();
    _persist();
  }

  void addRecurring({
    required TransactionType type,
    required double amount,
    required String accountId,
    required DateTime nextDate,
    required String cadence,
    String? toAccountId,
    String label = 'Recurring',
  }) {
    recurring.add(RecurringItem(
      id: _id.v4(),
      type: type,
      amount: amount,
      accountId: accountId,
      nextDate: nextDate,
      cadence: cadence,
      toAccountId: toAccountId,
      label: label,
    ));
    notifyListeners();
    _persist();
    _applyRecurringDue();
  }

  void addBorrow({
    required String person,
    required double amount,
    required bool isLent,
    required String accountId,
    required DateTime startDate,
    required DateTime dueDate,
    String? note,
    bool settled = false,
  }) {
    final id = _id.v4();
    final item = BorrowItem(
      id: id,
      person: person,
      amount: amount,
      accountId: accountId,
      isLent: isLent,
      startDate: startDate,
      dueDate: dueDate,
      note: note,
      settled: settled,
    );
    loans.add(item);

    // Record initial cash movement
    ensureCategory('Borrow/Lend');
    transactions.add(MoneyTxn(
      id: _id.v4(),
      type: isLent ? TransactionType.expense : TransactionType.income,
      amount: amount,
      date: startDate,
      title: isLent ? 'Lent' : 'Borrowed',
      accountId: accountId,
      category: 'Borrow/Lend',
      note: isLent ? 'Lent to $person' : 'Borrowed from $person',
    ));

    // If already settled, record the return transaction as well using today as the actual settlement date.
    if (settled) {
      transactions.add(MoneyTxn(
        id: _id.v4(),
        type: isLent ? TransactionType.income : TransactionType.expense,
        amount: amount,
        date: DateTime.now(),
        title: isLent ? 'Lent settled' : 'Borrow repayment',
        accountId: accountId,
        category: 'Borrow/Lend',
        note: isLent ? 'Returned by $person' : 'Paid back to $person',
      ));
    }
    notifyListeners();
    _persist();
  }

  void updateTxn(MoneyTxn updated) {
    final idx = transactions.indexWhere((t) => t.id == updated.id);
    if (idx != -1) {
      transactions[idx] = updated;
      notifyListeners();
      _persist();
    }
  }

  void updateRecurring(RecurringItem updated) {
    final idx = recurring.indexWhere((r) => r.id == updated.id);
    if (idx != -1) {
      recurring[idx] = updated;
      notifyListeners();
      _persist();
      _applyRecurringDue();
    }
  }

  void updateBorrow(BorrowItem updated) {
    final idx = loans.indexWhere((l) => l.id == updated.id);
    if (idx != -1) {
      final previous = loans[idx];
      loans[idx] = updated;

      // If newly settled, add a settlement transaction dated today.
      if (!previous.settled && updated.settled) {
        ensureCategory('Borrow/Lend');
        final accountId = updated.accountId.isNotEmpty
            ? updated.accountId
            : (previous.accountId.isNotEmpty
                ? previous.accountId
                : (accounts.isNotEmpty ? accounts.first.id : null));
        if (accountId != null) {
          transactions.add(MoneyTxn(
            id: _id.v4(),
            type: updated.isLent
                ? TransactionType.income
                : TransactionType.expense,
            amount: updated.amount,
            date: DateTime.now(),
            title: updated.isLent ? 'Lent settled' : 'Borrow repayment',
            accountId: accountId,
            category: 'Borrow/Lend',
            note: updated.isLent
                ? 'Returned by ${updated.person}'
                : 'Paid back to ${updated.person}',
          ));
        }
      }

      notifyListeners();
      _persist();
    }
  }

  void removeTxn(String id) {
    var removed = false;
    transactions.removeWhere((t) {
      final match = t.id == id;
      removed = removed || match;
      return match;
    });
    if (removed) {
      notifyListeners();
      _persist();
    }
  }

  void removeRecurring(String id) {
    var removed = false;
    recurring.removeWhere((r) {
      final match = r.id == id;
      removed = removed || match;
      return match;
    });
    if (removed) {
      notifyListeners();
      _persist();
    }
  }

  void removeBorrow(String id) {
    var removed = false;
    loans.removeWhere((l) {
      final match = l.id == id;
      removed = removed || match;
      return match;
    });
    if (removed) {
      notifyListeners();
      _persist();
    }
  }

  void removeAccount(String accountId) {
    final before = accounts.length;
    accounts.removeWhere((a) => a.id == accountId);
    if (accounts.length == before) return;

    transactions.removeWhere(
        (t) => t.accountId == accountId || t.toAccountId == accountId);
    recurring.removeWhere(
        (r) => r.accountId == accountId || r.toAccountId == accountId);
    notifyListeners();
    _persist();
  }

  void updateAccountName(String accountId, String newName) {
    final idx = accounts.indexWhere((a) => a.id == accountId);
    if (idx != -1) {
      accounts[idx] = Account(id: accounts[idx].id, name: newName.trim());
      notifyListeners();
      _persist();
    }
  }

  Map<String, dynamic> toJson() => {
        'accounts': accounts.map((a) => {'id': a.id, 'name': a.name}).toList(),
        'transactions': transactions.map((t) => t.toJson()).toList(),
        'recurring': recurring.map((r) => r.toJson()).toList(),
        'loans': loans.map((l) => l.toJson()).toList(),
        'categories': categories,
      };

  Future<void> importFromJson(Map<String, dynamic> data) async {
    accounts
      ..clear()
      ..addAll((data['accounts'] as List? ?? []).map((a) =>
          Account(id: a['id'] ?? _id.v4(), name: a['name'] ?? 'Account')));

    transactions
      ..clear()
      ..addAll((data['transactions'] as List? ?? [])
          .map((t) => MoneyTxn.fromJson(Map<String, dynamic>.from(t as Map))));

    recurring
      ..clear()
      ..addAll((data['recurring'] as List? ?? []).map(
          (r) => RecurringItem.fromJson(Map<String, dynamic>.from(r as Map))));

    loans
      ..clear()
      ..addAll((data['loans'] as List? ?? []).map(
          (l) => BorrowItem.fromJson(Map<String, dynamic>.from(l as Map))));

    categories
      ..clear()
      ..addAll((data['categories'] as List? ?? defaultCategories)
          .map((c) => c.toString()))
      ..removeWhere((c) => c.trim().isEmpty);
    if (!categories.contains('General')) {
      categories.insert(0, 'General');
    }
    if (categories.isEmpty) {
      categories.addAll(defaultCategories);
    }

    notifyListeners();
    await _applyRecurringDue();
  }
}

class FinApp extends StatefulWidget {
  const FinApp({super.key});

  @override
  State<FinApp> createState() => _FinAppState();
}

class _FinAppState extends State<FinApp> {
  int index = 0;

  void jumpToTab(int value) {
    if (index == value) return;
    setState(() => index = value);
  }

  @override
  Widget build(BuildContext context) {
    final seed = const Color(0xFF0BA5EC);

    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AppSettings()),
        ChangeNotifierProvider(create: (_) => FinanceStore()),
      ],
      child: Consumer<AppSettings>(
        builder: (context, settings, _) {
          final schemeDark = ColorScheme.fromSeed(
              seedColor: seed, brightness: Brightness.dark);
          final schemeLight = ColorScheme.fromSeed(
              seedColor: seed, brightness: Brightness.light);
          return MaterialApp(
            title: 'FinTrack',
            debugShowCheckedModeBanner: false,
            themeMode: settings.themeMode,
            theme: _buildTheme(schemeLight, light: true),
            darkTheme: _buildTheme(schemeDark, light: false),
            home: Scaffold(
              extendBody: true,
              body: Builder(
                builder: (scaffoldCtx) => SafeArea(
                  child: _buildPage(scaffoldCtx, index),
                ),
              ),
              bottomNavigationBar: NavigationBar(
                height: 72,
                selectedIndex: index,
                onDestinationSelected: jumpToTab,
                destinations: const [
                  NavigationDestination(
                      icon: Icon(Icons.home_rounded), label: 'Home'),
                  NavigationDestination(
                      icon: Icon(Icons.receipt_long_outlined),
                      label: 'Transactions'),
                  NavigationDestination(
                      icon: Icon(Icons.account_balance_wallet_outlined),
                      label: 'Accounts'),
                  NavigationDestination(
                      icon: Icon(Icons.more_horiz_outlined), label: 'More'),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildPage(BuildContext context, int index) {
    late final Widget page;
    switch (index) {
      case 0:
        page = const OverviewScreen();
        break;
      case 1:
        page = const TransactionsScreen();
        break;
      case 2:
        page = const AccountsScreen();
        break;
      case 3:
      default:
        page = const MoreScreen();
        break;
    }
    return _accountGate(context, page);
  }

  Widget _accountGate(BuildContext context, Widget child) {
    final hasAccounts = context.watch<FinanceStore>().accounts.isNotEmpty;
    if (hasAccounts) return child;
    final store = context.read<FinanceStore>();
    return _EmptyAccountsPrompt(
      onAdd: () => _showAddAccount(context),
      onImport: () => _importData(context, store),
    );
  }
}

class _EmptyAccountsPrompt extends StatelessWidget {
  const _EmptyAccountsPrompt({required this.onAdd, required this.onImport});
  final VoidCallback onAdd;
  final VoidCallback onImport;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.account_balance_wallet_outlined,
                  size: 64, color: scheme.primary),
              const SizedBox(height: 16),
              Text('Add an account to get started',
                  textAlign: TextAlign.center,
                  style: Theme.of(context)
                      .textTheme
                      .titleLarge
                      ?.copyWith(fontWeight: FontWeight.bold)),
              const SizedBox(height: 10),
              Text(
                'Create an account first to add transactions, recurring items, and borrow/lend records.',
                textAlign: TextAlign.center,
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium
                    ?.copyWith(color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  FilledButton.icon(
                    onPressed: onAdd,
                    icon: const Icon(Icons.add),
                    label: const Text('Add account'),
                    style: ButtonStyle(
                      minimumSize: const WidgetStatePropertyAll(Size(150, 48)),
                    ),
                  ),
                  const SizedBox(width: 12),
                  OutlinedButton.icon(
                    onPressed: onImport,
                    icon: const Icon(Icons.file_upload_outlined),
                    label: const Text('Import data'),
                    style: ButtonStyle(
                      minimumSize: const WidgetStatePropertyAll(Size(150, 48)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

ThemeData _buildTheme(ColorScheme scheme, {required bool light}) {
  final base =
      ThemeData(brightness: light ? Brightness.light : Brightness.dark);
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor:
        light ? const Color(0xFFF5F7FB) : const Color(0xFF0B1021),
    useMaterial3: true,
    textTheme:
        base.textTheme.apply(bodyColor: light ? Colors.black : Colors.white),
    appBarTheme:
        const AppBarTheme(elevation: 0, backgroundColor: Colors.transparent),
    cardTheme: CardTheme(
      color: scheme.surface,
      elevation: 6,
      shadowColor: scheme.shadow.withValues(alpha: 0.35),
      surfaceTintColor: scheme.primary.withValues(alpha: light ? 0.12 : 0.10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      clipBehavior: Clip.antiAlias,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: ButtonStyle(
        elevation: const WidgetStatePropertyAll(6),
        shadowColor:
            WidgetStatePropertyAll(scheme.primary.withValues(alpha: 0.45)),
        shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))),
        padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 18, vertical: 14)),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ButtonStyle(
        elevation: const WidgetStatePropertyAll(4),
        shadowColor:
            WidgetStatePropertyAll(scheme.primary.withValues(alpha: 0.35)),
        shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))),
        padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 18, vertical: 14)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: ButtonStyle(
        side: WidgetStatePropertyAll(BorderSide(
            color: scheme.primary.withValues(alpha: 0.5), width: 1.2)),
        shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))),
        padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 16, vertical: 12)),
        overlayColor: WidgetStatePropertyAll(
            scheme.primary.withValues(alpha: light ? 0.12 : 0.18)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: ButtonStyle(
        shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
        padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 14, vertical: 10)),
        overlayColor: WidgetStatePropertyAll(
            scheme.primary.withValues(alpha: light ? 0.12 : 0.20)),
      ),
    ),
    listTileTheme: ListTileThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      tileColor: scheme.surfaceContainerHigh,
      iconColor: scheme.primary,
      textColor: scheme.onSurface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
    ),
    dividerTheme: const DividerThemeData(
      space: 16,
      thickness: 1,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: light ? Colors.white : const Color(0xFF0F1530),
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    ),
  );
}

class OverviewScreen extends StatelessWidget {
  const OverviewScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<FinanceStore>();
    final settings = context.watch<AppSettings>();
    final isDark = settings.themeMode == ThemeMode.dark;
    final month = DateTime.now();
    final summary = store.monthlySummary(month);
    final df = NumberFormat.simpleCurrency(name: settings.currencyCode);
    final hasTxns = store.transactions.isNotEmpty;
    final hasAccounts = store.accounts.isNotEmpty;

    return Stack(
      children: [
        ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 140),
          children: [
            _glowCard(
              context,
              glowColor: _infoAccent(context),
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text('Overview',
                            style: Theme.of(context)
                                .textTheme
                                .titleLarge
                                ?.copyWith(fontWeight: FontWeight.bold)),
                        const Spacer(),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 220),
                          transitionBuilder: (child, animation) =>
                              ScaleTransition(scale: animation, child: child),
                          child: IconButton(
                            key: ValueKey(isDark),
                            tooltip: isDark
                                ? 'Switch to light mode'
                                : 'Switch to dark mode',
                            icon: Icon(
                              isDark
                                  ? Icons.dark_mode_rounded
                                  : Icons.light_mode_rounded,
                            ),
                            onPressed: () => settings.toggleTheme(!isDark),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(df.format(store.totalBalance()),
                        style: Theme.of(context)
                            .textTheme
                            .headlineLarge
                            ?.copyWith(
                                fontWeight: FontWeight.bold,
                                color:
                                    Theme.of(context).colorScheme.onSurface)),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _chip(Icons.arrow_downward_rounded, 'Income',
                            df.format(summary['income'] ?? 0)),
                        _chip(Icons.arrow_upward_rounded, 'Expense',
                            df.format(summary['expense'] ?? 0)),
                        Text(
                            '${DateFormat.MMM().format(month)} net ${df.format(summary['net'] ?? 0)}',
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurface
                                        .withValues(alpha: 0.82))),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            _sectionTitle(context, 'Latest activity'),
            const SizedBox(height: 12),
            if (!hasTxns)
              const _MutedText('No transactions yet')
            else
              ...store
                  .monthTxns(month)
                  .take(5)
                  .map((txn) => _TxnTile(txn: txn)),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: Card(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const RecurringPage(),
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text('Upcoming',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(
                                            fontWeight: FontWeight.w700)),
                                const Spacer(),
                                _ViewAllButton(
                                  onTap: () => Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) => const RecurringPage(),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            if (store.upcomingRecurring().isEmpty)
                              const _MutedText('Nothing scheduled')
                            else
                              _PillStat(
                                label: store.upcomingRecurring().first.label,
                                value: NumberFormat.simpleCurrency(
                                        name: settings.currencyCode)
                                    .format(
                                        store.upcomingRecurring().first.amount),
                                color: _accentForType(context,
                                    store.upcomingRecurring().first.type),
                              ),
                            if (!hasAccounts) ...[
                              const SizedBox(height: 12),
                              const _MutedText('Add an account to get started'),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Card(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const BorrowPage(),
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text('Borrow',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(
                                            fontWeight: FontWeight.w700)),
                                const Spacer(),
                                _ViewAllButton(
                                  onTap: () => Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) => const BorrowPage(),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            if (store.loans.isEmpty)
                              const _MutedText('No borrowings yet')
                            else ...[
                              () {
                                final df = NumberFormat.simpleCurrency(
                                    name: settings.currencyCode);
                                final sorted = [...store.loans]..sort(
                                    (a, b) => a.dueDate.compareTo(b.dueDate));
                                final item = sorted.first;
                                final color = item.isLent
                                    ? _accentForType(
                                        context, TransactionType.income)
                                    : _accentForType(
                                        context, TransactionType.expense);
                                final displayName = item.person.length > 6
                                    ? '${item.person.substring(0, 6)}…'
                                    : item.person;
                                final signedAmount =
                                    '${item.isLent ? '+' : '-'}${df.format(item.amount)}';
                                return _PillStat(
                                  label: displayName,
                                  value: signedAmount,
                                  color: color,
                                );
                              }()
                            ],
                            if (!hasAccounts) ...[
                              const SizedBox(height: 12),
                              const _MutedText('Add an account to get started'),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
          ],
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: _quickActionBar(context),
            ),
          ),
        ),
      ],
    );
  }
}

class AccountsScreen extends StatelessWidget {
  const AccountsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<FinanceStore>();
    final settings = context.watch<AppSettings>();
    final df = NumberFormat.simpleCurrency(name: settings.currencyCode);
    final hasAccounts = store.accounts.isNotEmpty;

    return Stack(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Accounts',
                  style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).colorScheme.onSurface)),
              const SizedBox(height: 12),
              Expanded(
                child: hasAccounts
                    ? ListView.builder(
                        padding: const EdgeInsets.fromLTRB(0, 12, 0, 120),
                        itemCount: store.accounts.length,
                        itemBuilder: (_, idx) {
                          final acc = store.accounts[idx];
                          return _glowCard(
                            context,
                            margin: const EdgeInsets.symmetric(vertical: 10),
                            glowColor: _infoAccent(context),
                            child: ListTile(
                              contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 12),
                              title: Text(acc.name,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold)),
                              subtitle: const Text('Balance'),
                              trailing: Text(
                                  df.format(store.accountBalance(acc.id)),
                                  style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w700)),
                              onTap: () => _showAccountDetails(context, acc),
                            ),
                          );
                        },
                      )
                    : const Center(
                        child: _MutedText('No accounts yet — add one below'),
                      ),
              ),
            ],
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => _showAddAccount(context),
                  icon: const Icon(Icons.add),
                  label: const Text('Add account'),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class TransactionsScreen extends StatefulWidget {
  const TransactionsScreen({super.key});

  @override
  State<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends State<TransactionsScreen> {
  PageController? _pageController;
  final DateTime _anchorMonth =
      DateTime(DateTime.now().year, DateTime.now().month);
  final int _basePage = 200;
  DateTime selectedMonth = DateTime.now();

  PageController get _controller =>
      _pageController ??= PageController(initialPage: _basePage);

  @override
  void initState() {
    super.initState();
    _controller;
  }

  @override
  void dispose() {
    _pageController?.dispose();
    super.dispose();
  }

  DateTime _monthForPage(int page) {
    final delta = page - _basePage;
    return DateTime(_anchorMonth.year, _anchorMonth.month + delta);
  }

  int _pageForMonth(DateTime month) {
    final delta = (month.year - _anchorMonth.year) * 12 +
        (month.month - _anchorMonth.month);
    return _basePage + delta;
  }

  void _jumpMonth(int delta) {
    final target = DateTime(selectedMonth.year, selectedMonth.month + delta);
    final page = _pageForMonth(target);
    setState(() => selectedMonth = target);
    _controller.animateToPage(page,
        duration: const Duration(milliseconds: 220), curve: Curves.easeInOut);
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<FinanceStore>();

    return Stack(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Row(
                children: [
                  Text('Transactions',
                      style: Theme.of(context)
                          .textTheme
                          .headlineLarge
                          ?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: Theme.of(context).colorScheme.onSurface)),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.chevron_left_rounded),
                    tooltip: 'Previous month',
                    onPressed: () => _jumpMonth(-1),
                  ),
                  _MonthChip(
                    date: selectedMonth,
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: selectedMonth,
                        firstDate: DateTime(DateTime.now().year - 3),
                        lastDate: DateTime(DateTime.now().year + 1),
                        initialDatePickerMode: DatePickerMode.day,
                        builder: (context, child) =>
                            Theme(data: Theme.of(context), child: child!),
                      );
                      if (picked != null) {
                        final target = DateTime(picked.year, picked.month);
                        final page = _pageForMonth(target);
                        setState(() => selectedMonth = target);
                        _controller.animateToPage(page,
                            duration: const Duration(milliseconds: 250),
                            curve: Curves.easeInOut);
                      }
                    },
                  ),
                  IconButton(
                    icon: const Icon(Icons.chevron_right_rounded),
                    tooltip: 'Next month',
                    onPressed: () => _jumpMonth(1),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Expanded(
                child: PageView.builder(
                  controller: _controller,
                  onPageChanged: (page) {
                    setState(() => selectedMonth = _monthForPage(page));
                  },
                  itemBuilder: (context, page) {
                    final month = _monthForPage(page);
                    final txns = store.monthTxns(month);
                    if (txns.isEmpty) {
                      return const Center(
                          child:
                              _MutedText('No transactions yet for this month'));
                    }
                    return ListView.separated(
                      padding: const EdgeInsets.fromLTRB(0, 12, 0, 120),
                      itemCount: txns.length,
                      itemBuilder: (_, idx) => _TxnTile(txn: txns[idx]),
                      separatorBuilder: (_, idx) {
                        final current = txns[idx].date;
                        final next = txns[idx + 1].date;
                        final differentDay = current.year != next.year ||
                            current.month != next.month ||
                            current.day != next.day;
                        return differentDay
                            ? Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 10),
                                child: Row(
                                  children: [
                                    Text(DateFormat.yMMMd().format(next),
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelMedium
                                            ?.copyWith(
                                                fontWeight: FontWeight.w700)),
                                    const SizedBox(width: 12),
                                    const Expanded(child: Divider()),
                                  ],
                                ),
                              )
                            : const SizedBox(height: 6);
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => _showAddTxn(context),
                  icon: const Icon(Icons.add),
                  label: const Text('Add transaction'),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<AppSettings>();
    final store = context.watch<FinanceStore>();
    final hasAccounts = store.accounts.isNotEmpty;
    const currencies = ['USD', 'EUR', 'GBP', 'INR', 'JPY', 'AUD', 'CAD'];
    final upcoming = store.upcomingRecurring();
    final RecurringItem? recentRecurring = upcoming.isNotEmpty
        ? upcoming.first
        : (store.recurring.isNotEmpty ? store.recurring.first : null);
    final loansSorted = [...store.loans]
      ..sort((a, b) => b.dueDate.compareTo(a.dueDate));
    final BorrowItem? recentLoan =
        loansSorted.isNotEmpty ? loansSorted.first : null;
    final now = DateTime.now();
    final currentMonth = DateTime(now.year, now.month);
    final monthlySpend = store.expensesByCategoryForMonth(currentMonth);
    final topSpendCategory = monthlySpend.entries.isEmpty
        ? null
        : (monthlySpend.entries.toList()
              ..sort((a, b) => b.value.compareTo(a.value)))
            .first;
    final df = NumberFormat.simpleCurrency(name: settings.currencyCode);
    final categoryPreview = store.categories.take(8).toList();

    return Stack(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: ListView(
            children: [
              Text('More',
                  style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).colorScheme.onSurface)),
              const SizedBox(height: 16),
              if (!hasAccounts) ...[
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('You have no accounts yet',
                            style: TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 16)),
                        const SizedBox(height: 8),
                        const _MutedText('Add an account to start tracking'),
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          onPressed: () => _showAddAccount(context),
                          icon: const Icon(Icons.add),
                          label: const Text('Add account'),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
              ],
              Card(
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const RecurringPage(),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Text('Recurring',
                                style: TextStyle(
                                    fontWeight: FontWeight.w700, fontSize: 16)),
                            const Spacer(),
                            _ViewAllButton(
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => const RecurringPage(),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        if (recentRecurring == null)
                          const _MutedText('No recurring payments set')
                        else
                          _RecurringTile(
                              item: recentRecurring, enableEditTap: false),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Card(
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const BorrowPage(),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Text('Borrow / Lend',
                                style: TextStyle(
                                    fontWeight: FontWeight.w700, fontSize: 16)),
                            const Spacer(),
                            _ViewAllButton(
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => const BorrowPage(),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        if (recentLoan == null)
                          const _MutedText('No borrowings yet')
                        else
                          _BorrowTile(item: recentLoan),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Card(
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const ReportsPage(),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Text('Reports',
                                style: TextStyle(
                                    fontWeight: FontWeight.w700, fontSize: 16)),
                            const Spacer(),
                            _ViewAllButton(
                              label: 'Open',
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => const ReportsPage(),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        if (monthlySpend.isEmpty)
                          const _MutedText('No expenses recorded this month')
                        else
                          Text(
                            'This month: ${df.format(monthlySpend.values.fold<double>(0, (p, c) => p + c))}${topSpendCategory != null ? ' · Top: ${topSpendCategory.key}' : ''}',
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Card(
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const ManageCategoriesPage(),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Text('Categories',
                                style: TextStyle(
                                    fontWeight: FontWeight.w700, fontSize: 16)),
                            const Spacer(),
                            _ViewAllButton(
                              label: 'Manage',
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => const ManageCategoriesPage(),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        if (categoryPreview.isEmpty)
                          const _MutedText('No categories yet')
                        else
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: categoryPreview.take(6).map((c) {
                              final scheme = Theme.of(context).colorScheme;
                              final chipBg = Color.alphaBlend(
                                  scheme.primary.withValues(
                                      alpha:
                                          scheme.brightness == Brightness.light
                                              ? 0.10
                                              : 0.16),
                                  Theme.of(context).cardColor);
                              return Chip(
                                label: Text(c),
                                backgroundColor: chipBg,
                                side: BorderSide(
                                    color:
                                        scheme.primary.withValues(alpha: 0.30)),
                                labelStyle: TextStyle(
                                    color: scheme.onSurface,
                                    fontWeight: FontWeight.w700),
                              );
                            }).toList(),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Settings',
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 12),
                      SwitchListTile(
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 4, vertical: 0),
                        tileColor: Colors.transparent,
                        selectedTileColor: Colors.transparent,
                        hoverColor: Colors.transparent,
                        title: const Text('Dark theme'),
                        value: settings.themeMode == ThemeMode.dark,
                        onChanged: (v) => settings.toggleTheme(v),
                      ),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<String>(
                        value: settings.currencyCode,
                        items: currencies
                            .map((c) =>
                                DropdownMenuItem(value: c, child: Text(c)))
                            .toList(),
                        onChanged: (val) {
                          if (val != null) settings.setCurrency(val);
                        },
                        decoration:
                            const InputDecoration(labelText: 'Currency'),
                      ),
                      const SizedBox(height: 16),
                      Text('Data',
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 8),
                      Text(
                          'Import or export data as JSON for backup or migration.',
                          style: Theme.of(context)
                              .textTheme
                              .bodyMedium
                              ?.copyWith(color: Colors.grey)),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          OutlinedButton.icon(
                            onPressed: () => _exportData(context, store),
                            icon: const Icon(Icons.file_download_outlined),
                            label: const Text('Export JSON'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => _importData(context, store),
                            icon: const Icon(Icons.file_upload_outlined),
                            label: const Text('Import JSON'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),
              Center(
                child: Column(
                  children: [
                    Text(
                      'TheFinApp',
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.bold, fontSize: 18),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 4),
                    const _MutedText('made with love @ramettan.py'),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ],
    );
  }
}

class ManageCategoriesPage extends StatefulWidget {
  const ManageCategoriesPage({super.key});

  @override
  State<ManageCategoriesPage> createState() => _ManageCategoriesPageState();
}

class _ManageCategoriesPageState extends State<ManageCategoriesPage> {
  final _newCategoryController = TextEditingController();

  @override
  void dispose() {
    _newCategoryController.dispose();
    super.dispose();
  }

  Future<void> _renameCategory(BuildContext context, String current) async {
    final controller = TextEditingController(text: current);
    final newName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rename category'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(labelText: 'New name'),
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (!context.mounted) return;
    if (newName != null && newName.isNotEmpty && newName != current) {
      context.read<FinanceStore>().renameCategory(current, newName);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<FinanceStore>();
    final categories = store.categories;
    return Scaffold(
      appBar: AppBar(title: const Text('Manage categories')),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                Text('Your categories',
                    style: TextStyle(fontWeight: FontWeight.w700)),
                SizedBox(height: 6),
              ],
            ),
          ),
          Expanded(
            child: categories.isEmpty
                ? const Center(child: _MutedText('No categories yet'))
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    itemBuilder: (ctx, idx) {
                      final name = categories[idx];
                      final isGeneral = name.toLowerCase() == 'general';
                      return Card(
                        margin: EdgeInsets.zero,
                        color: Theme.of(context).colorScheme.surface,
                        child: ListTile(
                          tileColor: Colors.transparent,
                          selectedTileColor: Colors.transparent,
                          dense: true,
                          visualDensity: VisualDensity.compact,
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 8),
                          title: Text(name,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600)),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: const Icon(Icons.edit_outlined),
                                tooltip: 'Rename',
                                onPressed: () => _renameCategory(context, name),
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline),
                                tooltip: 'Delete',
                                onPressed: isGeneral
                                    ? null
                                    : () => store.removeCategory(name),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemCount: categories.length,
                  ),
          ),
          Card(
            margin: EdgeInsets.zero,
            color: Theme.of(context).colorScheme.surface,
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: SafeArea(
                top: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: _newCategoryController,
                      decoration: const InputDecoration(
                        labelText: 'Add category',
                        hintText: 'e.g. Groceries',
                      ),
                      textCapitalization: TextCapitalization.words,
                      onSubmitted: (_) => _addCategory(store),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: () => _addCategory(store),
                        icon: const Icon(Icons.add),
                        label: const Text('Add category'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _addCategory(FinanceStore store) {
    final name = _newCategoryController.text.trim();
    if (name.isEmpty) return;
    store.addCategory(name);
    _newCategoryController.clear();
  }
}

class ReportsPage extends StatefulWidget {
  const ReportsPage({super.key});

  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  static const _palette = [
    Color(0xFF0BA5EC),
    Color(0xFF6366F1),
    Color(0xFFF97316),
    Color(0xFF22C55E),
    Color(0xFFE11D48),
    Color(0xFF0EA5E9),
    Color(0xFF8B5CF6),
    Color(0xFF84CC16),
  ];

  late DateTime _selectedMonth;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _selectedMonth = DateTime(now.year, now.month);
  }

  List<DateTime> _months(FinanceStore store) {
    final set = <DateTime>{};
    for (final txn in store.transactions) {
      set.add(DateTime(txn.date.year, txn.date.month));
    }
    if (set.isEmpty) {
      final now = DateTime.now();
      set.add(DateTime(now.year, now.month));
    }
    final months = set.toList()..sort((a, b) => b.compareTo(a));
    return months.take(12).toList();
  }

  List<_CategorySlice> _buildSlices(FinanceStore store, DateTime month) {
    final totals = store.expensesByCategoryForMonth(month);
    if (totals.isEmpty) return [];
    final entries = totals.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final total = entries.fold<double>(0, (sum, e) => sum + e.value);
    if (total == 0) return [];
    return [
      for (var i = 0; i < entries.length; i++)
        _CategorySlice(
          category: entries[i].key,
          amount: entries[i].value,
          percent: entries[i].value / total,
          color: _palette[i % _palette.length],
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<FinanceStore>();
    final settings = context.watch<AppSettings>();
    final months = _months(store);
    final selectedMonth =
        months.contains(_selectedMonth) ? _selectedMonth : months.first;
    final slices = _buildSlices(store, selectedMonth);
    final total = slices.fold<double>(0, (sum, s) => sum + s.amount);
    final df = NumberFormat.simpleCurrency(name: settings.currencyCode);
    final monthLabel = DateFormat('MMM yyyy').format(selectedMonth);

    return Scaffold(
      appBar: AppBar(title: const Text('Reports')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Spending by category',
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold)),
              ),
              DropdownButton<DateTime>(
                value: selectedMonth,
                items: months
                    .map(
                      (m) => DropdownMenuItem(
                        value: m,
                        child: Text(DateFormat('MMM yyyy').format(m)),
                      ),
                    )
                    .toList(),
                onChanged: (val) {
                  if (val != null) setState(() => _selectedMonth = val);
                },
              ),
            ],
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: slices.isEmpty
                  ? const _MutedText('No expenses for this month yet')
                  : Column(
                      children: [
                        SizedBox(
                          height: 240,
                          child: _PieChart(slices: slices),
                        ),
                        const SizedBox(height: 12),
                        Text('$monthLabel total: ${df.format(total)}',
                            style: Theme.of(context)
                                .textTheme
                                .bodyLarge
                                ?.copyWith(fontWeight: FontWeight.w700)),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 16),
          if (slices.isNotEmpty)
            Card(
              child: Column(
                children: slices
                    .map(
                      (s) => ListTile(
                        leading: CircleAvatar(
                          backgroundColor: s.color,
                          radius: 12,
                        ),
                        title: Text(s.category,
                            style:
                                const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle:
                            Text('${(s.percent * 100).toStringAsFixed(1)}%'),
                        trailing: Text(df.format(s.amount),
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(fontWeight: FontWeight.bold)),
                      ),
                    )
                    .toList(),
              ),
            ),
        ],
      ),
    );
  }
}

class _CategorySlice {
  _CategorySlice({
    required this.category,
    required this.amount,
    required this.percent,
    required this.color,
  });

  final String category;
  final double amount;
  final double percent;
  final Color color;
}

class _PieChart extends StatelessWidget {
  const _PieChart({required this.slices});

  final List<_CategorySlice> slices;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _PiePainter(slices: slices),
      child: const Center(),
    );
  }
}

class _PiePainter extends CustomPainter {
  _PiePainter({required this.slices});

  final List<_CategorySlice> slices;

  @override
  void paint(Canvas canvas, Size size) {
    if (slices.isEmpty) return;

    final radius = math.min(size.width, size.height) / 2;
    final rect =
        Rect.fromCircle(center: size.center(Offset.zero), radius: radius);
    var startAngle = -math.pi / 2;

    for (final slice in slices) {
      final sweep = 2 * math.pi * slice.percent;
      final paint = Paint()
        ..color = slice.color
        ..style = PaintingStyle.fill;
      canvas.drawArc(rect, startAngle, sweep, true, paint);
      startAngle += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _PiePainter oldDelegate) {
    return oldDelegate.slices != slices;
  }
}

class RecurringPage extends StatelessWidget {
  const RecurringPage({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<FinanceStore>();
    return Scaffold(
      appBar: AppBar(title: const Text('Recurring payments')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: store.recurring.isEmpty
            ? const _MutedText('No recurring payments set')
            : ListView(
                children: store.recurring
                    .map((item) => _RecurringTile(item: item))
                    .toList(),
              ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showAddRecurring(context),
        icon: const Icon(Icons.add),
        label: const Text('Add recurring'),
      ),
    );
  }
}

class BorrowPage extends StatefulWidget {
  const BorrowPage({super.key});

  @override
  State<BorrowPage> createState() => _BorrowPageState();
}

class _BorrowPageState extends State<BorrowPage> {
  bool _prompted = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _maybePromptDue();
  }

  void _maybePromptDue() {
    if (_prompted) return;
    final store = context.read<FinanceStore>();
    final today = DateTime.now();
    BorrowItem? due;
    for (final b in store.loans) {
      if (!b.settled && !b.dueDate.isAfter(today)) {
        due = b;
        break;
      }
    }
    if (due != null) {
      _prompted = true;
      final dueItem = due;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        final action = await showDialog<String>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Repay reminder'),
            content: Text(
                '${dueItem.isLent ? 'Receive from' : 'Pay to'} ${dueItem.person} · ${NumberFormat.simpleCurrency(name: context.read<AppSettings>().currencyCode).format(dueItem.amount)}'),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Later')),
              FilledButton(
                  onPressed: () =>
                      Navigator.pop(ctx, dueItem.isLent ? 'received' : 'paid'),
                  child: Text(dueItem.isLent ? 'Received' : 'Paid')),
            ],
          ),
        );
        if (action != null) {
          if (!mounted) return;
          store.updateBorrow(BorrowItem(
            id: dueItem.id,
            person: dueItem.person,
            amount: dueItem.amount,
            accountId: dueItem.accountId,
            isLent: dueItem.isLent,
            startDate: dueItem.startDate,
            dueDate: dueItem.dueDate,
            note: dueItem.note,
            settled: true,
          ));
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<FinanceStore>();
    final loans = [...store.loans]
      ..sort((a, b) => b.dueDate.compareTo(a.dueDate));
    return Scaffold(
      appBar: AppBar(title: const Text('Borrow / Lend')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: loans.isEmpty
            ? const _MutedText('No borrowings yet')
            : ListView(
                children: loans.map((loan) => _BorrowTile(item: loan)).toList(),
              ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showAddBorrow(context),
        icon: const Icon(Icons.add),
        label: const Text('Add record'),
      ),
    );
  }
}

Future<void> _showAccountDetails(BuildContext context, Account account) async {
  final store = context.read<FinanceStore>();
  final settings = context.read<AppSettings>();
  final nameController = TextEditingController(text: account.name);
  final currentBalance = store.accountBalance(account.id);
  final balanceController =
      TextEditingController(text: currentBalance.toStringAsFixed(2));
  final df = NumberFormat.simpleCurrency(name: settings.currencyCode);

  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Theme.of(context).bottomSheetTheme.backgroundColor,
    shape: Theme.of(context).bottomSheetTheme.shape,
    builder: (ctx) {
      return StatefulBuilder(builder: (ctx, setState) {
        final txns = [...store.transactions]
          ..retainWhere(
              (t) => t.accountId == account.id || t.toAccountId == account.id)
          ..sort((a, b) => b.date.compareTo(a.date));
        return DraggableScrollableSheet(
          initialChildSize: 0.9,
          minChildSize: 0.6,
          maxChildSize: 0.95,
          expand: false,
          builder: (context, controller) => SafeArea(
            child: Padding(
              padding: EdgeInsets.only(
                  bottom: MediaQuery.of(ctx).viewInsets.bottom + 12,
                  left: 16,
                  right: 16,
                  top: 16),
              child: Column(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      controller: controller,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Account',
                              style: Theme.of(context).textTheme.titleLarge),
                          const SizedBox(height: 12),
                          TextField(
                            controller: nameController,
                            decoration:
                                const InputDecoration(labelText: 'Name'),
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            controller: balanceController,
                            decoration: const InputDecoration(
                                labelText: 'Set balance (optional)'),
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.allow(
                                  RegExp(r'[0-9.-]')),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                              'Current balance: ${df.format(store.accountBalance(account.id))}',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodyMedium
                                  ?.copyWith(fontWeight: FontWeight.w700)),
                          const SizedBox(height: 16),
                          Text('Transactions',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(fontWeight: FontWeight.bold)),
                          const SizedBox(height: 8),
                          if (txns.isEmpty)
                            const _MutedText(
                                'No transactions for this account yet')
                          else
                            ListView.builder(
                              controller: controller,
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              itemCount: txns.length,
                              itemBuilder: (_, idx) => _TxnTile(txn: txns[idx]),
                            ),
                          const SizedBox(height: 16),
                        ],
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      OutlinedButton.icon(
                        onPressed: () async {
                          final confirmed = await _confirmDelete(
                              context, 'account and its transactions');
                          if (!confirmed) return;
                          store.removeAccount(account.id);
                          if (ctx.mounted) Navigator.pop(ctx);
                        },
                        icon: const Icon(Icons.delete_outline),
                        label: const Text('Delete'),
                      ),
                      const Spacer(),
                      FilledButton(
                        onPressed: () {
                          final newName = nameController.text.trim();
                          if (newName.isNotEmpty && newName != account.name) {
                            store.updateAccountName(account.id, newName);
                          }
                          final desiredBalance =
                              double.tryParse(balanceController.text) ??
                                  currentBalance;
                          final delta = desiredBalance - currentBalance;
                          if (delta.abs() > 0) {
                            store.addTxn(
                              type: delta >= 0
                                  ? TransactionType.income
                                  : TransactionType.expense,
                              amount: delta.abs(),
                              date: DateTime.now(),
                              title: 'Balance adjustment',
                              accountId: account.id,
                              category: 'Balance adjustment',
                              note: 'Manual balance edit',
                            );
                          }
                          Navigator.pop(ctx);
                        },
                        child: const Text('Save'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      });
    },
  );
}

class _TxnTile extends StatelessWidget {
  const _TxnTile({required this.txn});
  final MoneyTxn txn;

  @override
  Widget build(BuildContext context) {
    final store = context.read<FinanceStore>();
    final settings = context.watch<AppSettings>();
    final accountName = store.accounts
        .firstWhere((a) => a.id == txn.accountId,
            orElse: () => Account(id: '', name: 'Unknown'))
        .name;
    final toName = txn.toAccountId == null
        ? null
        : store.accounts
            .firstWhere((a) => a.id == txn.toAccountId,
                orElse: () => Account(id: '', name: 'Unknown'))
            .name;
    final df = NumberFormat.simpleCurrency(name: settings.currencyCode);
    final amount = df.format(txn.amount);
    final scheme = Theme.of(context).colorScheme;
    final light = Theme.of(context).brightness == Brightness.light;
    final typeLabel = switch (txn.type) {
      TransactionType.income => 'Income',
      TransactionType.expense => 'Expense',
      TransactionType.transfer => 'Transfer',
    };
    IconData icon;
    Color color;
    switch (txn.type) {
      case TransactionType.income:
        icon = Icons.arrow_downward_rounded;
        color = _accentForType(context, TransactionType.income);
        break;
      case TransactionType.expense:
        icon = Icons.arrow_upward_rounded;
        color = _accentForType(context, TransactionType.expense);
        break;
      case TransactionType.transfer:
        icon = Icons.swap_horiz;
        color = _accentForType(context, TransactionType.transfer);
        break;
    }
    final categoryColor = _categoryColor(txn.category, light);

    return InkWell(
      onTap: () => _showAddTxn(context, existing: txn),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: LinearGradient(
            colors: [
              scheme.surfaceContainerHighest
                  .withValues(alpha: light ? 0.96 : 0.82),
              color.withValues(alpha: light ? 0.08 : 0.16),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          border: Border.all(color: color.withValues(alpha: 0.30)),
          boxShadow: [
            BoxShadow(
              color: color.withValues(alpha: light ? 0.10 : 0.16),
              blurRadius: 10,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
                backgroundColor: color.withValues(alpha: .15),
                child: Icon(icon, color: color)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(txn.title,
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(fontWeight: FontWeight.w800)),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: light ? 0.22 : 0.30),
                          borderRadius: BorderRadius.circular(12),
                          border:
                              Border.all(color: color.withValues(alpha: 0.45)),
                        ),
                        child: Text(
                          typeLabel,
                          style: Theme.of(context)
                              .textTheme
                              .labelSmall
                              ?.copyWith(
                                  color: color,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.2),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${DateFormat.MMMd().format(txn.date)} · $accountName${toName != null ? ' → $toName' : ''}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(Icons.label_outline, size: 14, color: categoryColor),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: txn.category,
                                style: TextStyle(color: categoryColor),
                              ),
                              if (txn.note != null && txn.note!.isNotEmpty)
                                TextSpan(
                                  text: ' • ${txn.note!}',
                                  style:
                                      TextStyle(color: scheme.onSurfaceVariant),
                                ),
                            ],
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  txn.type == TransactionType.expense ? '-$amount' : amount,
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.w800, color: color),
                ),
                const SizedBox(height: 4),
                Text(
                  DateFormat.Hm().format(txn.date),
                  style: Theme.of(context)
                      .textTheme
                      .labelSmall
                      ?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _RecurringTile extends StatelessWidget {
  const _RecurringTile({required this.item, this.enableEditTap = true});
  final RecurringItem item;
  final bool enableEditTap;

  @override
  Widget build(BuildContext context) {
    final store = context.read<FinanceStore>();
    final settings = context.watch<AppSettings>();
    final account = store.accounts.firstWhere((a) => a.id == item.accountId,
        orElse: () => Account(id: '', name: 'Unknown'));
    final df = NumberFormat.simpleCurrency(name: settings.currencyCode);
    final amount = df.format(item.amount);
    final isIncome = item.type == TransactionType.income;
    return _glowCard(
      context,
      glowColor: _accentForType(
          context, isIncome ? TransactionType.income : TransactionType.expense),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: enableEditTap
            ? () => _showAddRecurring(context, existing: item)
            : null,
        child: ListTile(
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          title: Text(item.label,
              style: const TextStyle(fontWeight: FontWeight.bold)),
          subtitle: Text(
              '${item.cadence} · ${DateFormat.MMMd().format(item.nextDate)} · ${account.name}'),
          trailing: Text(
            isIncome ? '+$amount' : '-$amount',
            style: TextStyle(
                color: _accentForType(
                    context,
                    isIncome
                        ? TransactionType.income
                        : TransactionType.expense),
                fontWeight: FontWeight.w700),
          ),
        ),
      ),
    );
  }
}

class _BorrowTile extends StatelessWidget {
  const _BorrowTile({required this.item});
  final BorrowItem item;

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<AppSettings>();
    final scheme = Theme.of(context).colorScheme;
    final df = NumberFormat.simpleCurrency(name: settings.currencyCode);
    final isDue = !item.settled && !item.dueDate.isAfter(DateTime.now());
    final color = item.isLent
        ? _accentForType(context, TransactionType.income)
        : _accentForType(context, TransactionType.expense);

    return _glowCard(
      context,
      glowColor: color.withValues(alpha: 0.5),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _showAddBorrow(context, existing: item),
        child: ListTile(
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          title: Row(
            children: [
              Expanded(
                child: Text(item.person,
                    style: const TextStyle(fontWeight: FontWeight.bold)),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: color.withValues(alpha: 0.45)),
                ),
                child: Text(item.isLent ? 'Lent' : 'Borrowed',
                    style: TextStyle(
                        color: color,
                        fontWeight: FontWeight.w700,
                        fontSize: 12)),
              ),
            ],
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                    'Given ${DateFormat.yMMMd().format(item.startDate)} · Due ${DateFormat.yMMMd().format(item.dueDate)}',
                    style: TextStyle(
                        color: scheme.onSurfaceVariant, fontSize: 12)),
                if (item.note != null && item.note!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(item.note!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: scheme.onSurfaceVariant, fontSize: 12)),
                  ),
              ],
            ),
          ),
          trailing: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(df.format(item.amount),
                  style: TextStyle(
                      color: color, fontWeight: FontWeight.w800, fontSize: 16)),
              const SizedBox(height: 4),
              Text(isDue ? 'Due' : (item.settled ? 'Settled' : 'Upcoming'),
                  style: TextStyle(
                      color: isDue
                          ? scheme.error
                          : (item.settled
                              ? scheme.primary
                              : scheme.onSurfaceVariant),
                      fontSize: 12,
                      fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      ),
    );
  }
}

class _MonthChip extends StatelessWidget {
  const _MonthChip({required this.date, required this.onTap});
  final DateTime date;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          gradient: LinearGradient(
            colors: [
              Theme.of(context).colorScheme.primary.withValues(alpha: 0.14),
              Theme.of(context).colorScheme.surface.withValues(alpha: 0.4),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          border: Border.all(
              color: Theme.of(context)
                  .colorScheme
                  .primary
                  .withValues(alpha: 0.28)),
          boxShadow: [
            BoxShadow(
              color: Theme.of(context).colorScheme.shadow.withValues(
                  alpha: Theme.of(context).brightness == Brightness.light
                      ? 0.08
                      : 0.14),
              blurRadius: 10,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          children: [
            const Icon(Icons.calendar_month, size: 18),
            const SizedBox(width: 6),
            Text(DateFormat.yMMM().format(date)),
          ],
        ),
      ),
    );
  }
}

class _MutedText extends StatelessWidget {
  const _MutedText(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final color =
        Theme.of(context).colorScheme.onSurfaceVariant.withValues(alpha: 0.8);
    return Center(
      child: Text(
        text,
        style: TextStyle(color: color, fontWeight: FontWeight.w500),
        textAlign: TextAlign.center,
      ),
    );
  }
}

class _AutocompleteOptions extends StatelessWidget {
  const _AutocompleteOptions({required this.options, required this.onSelected});
  final Iterable<String> options;
  final AutocompleteOnSelected<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topLeft,
      child: Material(
        elevation: 6,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 220, maxWidth: 480),
          child: ListView.builder(
            padding: EdgeInsets.zero,
            shrinkWrap: true,
            itemCount: options.length,
            itemBuilder: (context, index) {
              final option = options.elementAt(index);
              return ListTile(
                dense: true,
                title: Text(option),
                onTap: () => onSelected(option),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _PillStat extends StatelessWidget {
  const _PillStat(
      {required this.label, required this.value, required this.color});
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            color.withValues(alpha: 0.22),
            color.withValues(alpha: 0.10)
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Icon(Icons.bubble_chart, color: color, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context)
                    .textTheme
                    .labelLarge
                    ?.copyWith(fontWeight: FontWeight.w700)),
          ),
          const SizedBox(width: 8),
          Text(value,
              style: Theme.of(context)
                  .textTheme
                  .labelLarge
                  ?.copyWith(fontWeight: FontWeight.w800, color: color)),
        ],
      ),
    );
  }
}

class _ViewAllButton extends StatelessWidget {
  const _ViewAllButton({required this.onTap, this.label = 'More'});
  final VoidCallback onTap;
  final String label;

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      onPressed: onTap,
      icon: const Icon(Icons.arrow_forward_ios_rounded, size: 14),
      label: Text(label),
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        minimumSize: Size.zero,
      ),
    );
  }
}

Color _accentForType(BuildContext context, TransactionType type) {
  final light = Theme.of(context).brightness == Brightness.light;
  switch (type) {
    case TransactionType.income:
      return light ? const Color(0xFF2E7D32) : Colors.greenAccent;
    case TransactionType.expense:
      return light ? const Color(0xFFB3261E) : Colors.redAccent;
    case TransactionType.transfer:
      return light ? const Color(0xFF1565C0) : Colors.blueAccent;
  }
}

Color _categoryColor(String name, bool lightTheme) {
  const palette = [
    Color(0xFF3B82F6), // blue
    Color(0xFF22C55E), // green
    Color(0xFFF97316), // orange
    Color(0xFFE11D48), // rose
    Color(0xFF8B5CF6), // purple
    Color(0xFF14B8A6), // teal
    Color(0xFFF59E0B), // amber
    Color(0xFF0EA5E9), // sky
  ];
  final idx = name.toLowerCase().hashCode.abs();
  final base = palette[idx % palette.length];
  final hsl = HSLColor.fromColor(base);
  final adjusted = lightTheme
      ? hsl.withLightness((hsl.lightness * 0.8).clamp(0.35, 0.65))
      : hsl.withLightness((hsl.lightness + 0.25).clamp(0.55, 0.82));
  return adjusted.toColor();
}

Color _infoAccent(BuildContext context) {
  final light = Theme.of(context).brightness == Brightness.light;
  return light ? const Color(0xFF1565C0) : Colors.blueAccent;
}

Widget _glowCard(BuildContext context,
    {required Widget child,
    EdgeInsets padding = EdgeInsets.zero,
    EdgeInsets margin = const EdgeInsets.symmetric(vertical: 10),
    Color? glowColor}) {
  final scheme = Theme.of(context).colorScheme;
  final light = Theme.of(context).brightness == Brightness.light;
  final glow = glowColor ?? scheme.primary;
  final base =
      scheme.surfaceContainerHighest.withValues(alpha: light ? 0.96 : 0.82);
  final tint = glow.withValues(alpha: light ? 0.08 : 0.16);
  return Container(
    margin: margin,
    padding: padding,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(16),
      gradient: LinearGradient(
        colors: [base, tint],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      border: Border.all(color: glow.withValues(alpha: 0.30)),
      boxShadow: [
        BoxShadow(
          color: glow.withValues(alpha: light ? 0.10 : 0.16),
          blurRadius: 10,
          offset: const Offset(0, 6),
        ),
      ],
    ),
    child: child,
  );
}

Widget _quickAction(BuildContext context,
    {required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
    bool stretch = false}) {
  final light = Theme.of(context).brightness == Brightness.light;
  return InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(12),
    child: Container(
      width: stretch ? null : 110,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            color.withValues(alpha: 0.14),
            color.withValues(alpha: 0.06),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: .25)),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: light ? 0.12 : 0.18),
            blurRadius: 10,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 8),
          Flexible(
            child: Text(label,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context)
                    .textTheme
                    .labelLarge
                    ?.copyWith(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    ),
  );
}

Widget _quickActionBar(BuildContext context) {
  final scheme = Theme.of(context).colorScheme;
  final hasAccounts = context.watch<FinanceStore>().accounts.isNotEmpty;
  return Container(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        colors: [
          scheme.surfaceContainerHighest,
          scheme.surfaceContainerHighest.withValues(alpha: 0.9),
        ],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      borderRadius: BorderRadius.circular(16),
      boxShadow: [
        BoxShadow(
          color: scheme.shadow.withValues(
              alpha: Theme.of(context).brightness == Brightness.light
                  ? 0.08
                  : 0.12),
          blurRadius: 10,
          offset: const Offset(0, 6),
        ),
      ],
    ),
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    child: Row(
      children: [
        Expanded(
          child: _quickAction(
            context,
            icon: Icons.arrow_upward_rounded,
            label: 'Expense',
            color: _accentForType(context, TransactionType.expense),
            onTap: () => hasAccounts
                ? _showAddTxn(context, initialType: TransactionType.expense)
                : _showAddAccount(context),
            stretch: true,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _quickAction(
            context,
            icon: Icons.arrow_downward_rounded,
            label: 'Income',
            color: _accentForType(context, TransactionType.income),
            onTap: () => hasAccounts
                ? _showAddTxn(context, initialType: TransactionType.income)
                : _showAddAccount(context),
            stretch: true,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _quickAction(
            context,
            icon: Icons.swap_horiz,
            label: 'Transfer',
            color: _accentForType(context, TransactionType.transfer),
            onTap: () => hasAccounts
                ? _showAddTxn(context, initialType: TransactionType.transfer)
                : _showAddAccount(context),
            stretch: true,
          ),
        ),
      ],
    ),
  );
}

Widget _chip(IconData icon, String label, String value) {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    decoration: BoxDecoration(
      gradient: LinearGradient(
        colors: [
          Colors.white.withValues(alpha: .14),
          Colors.white.withValues(alpha: .06),
        ],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: Colors.white.withValues(alpha: .18)),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.12),
          blurRadius: 8,
          offset: const Offset(0, 4),
        ),
      ],
    ),
    child: Row(
      children: [
        Icon(icon, size: 16),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(width: 6),
        Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
      ],
    ),
  );
}

Widget _sectionTitle(BuildContext context, String title) {
  return Row(
    children: [
      Text(title,
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
                color: Theme.of(context)
                    .colorScheme
                    .onSurface
                    .withValues(alpha: 0.9),
              )),
      const Spacer(),
    ],
  );
}

Future<bool> _confirmDelete(BuildContext context, String target) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Delete item?'),
      content: Text('Delete this $target? This action cannot be undone.'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  return result ?? false;
}

Future<void> _showAddAccount(BuildContext context) async {
  final controller = TextEditingController();
  final balanceController = TextEditingController();
  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Theme.of(context).bottomSheetTheme.backgroundColor,
    shape: Theme.of(context).bottomSheetTheme.shape,
    builder: (ctx) {
      return Padding(
        padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
            left: 16,
            right: 16,
            top: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Add account', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              decoration: const InputDecoration(labelText: 'Name'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: balanceController,
              decoration: const InputDecoration(
                  labelText: 'Starting balance (optional)'),
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.-]')),
              ],
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () {
                if (controller.text.trim().isEmpty) return;
                final openingBalance =
                    double.tryParse(balanceController.text) ?? 0;
                context.read<FinanceStore>().addAccount(
                      controller.text,
                      openingBalance: openingBalance,
                    );
                Navigator.pop(ctx);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      );
    },
  );
}

Future<void> _showAddTxn(BuildContext context,
    {TransactionType? initialType, MoneyTxn? existing}) async {
  final store = context.read<FinanceStore>();
  TransactionType type =
      existing?.type ?? initialType ?? TransactionType.expense;
  String? fromAccount = existing?.accountId ??
      (store.accounts.isNotEmpty ? store.accounts.first.id : null);
  String? toAccount = existing?.toAccountId;
  final titleController = TextEditingController(text: existing?.title ?? '');
  final amountController = TextEditingController(
      text: existing != null ? existing.amount.toString() : '');
  final existingCategory = existing?.category;
  if (existingCategory != null) {
    store.ensureCategory(existingCategory);
  }
  String? selectedCategory = existing?.category ??
      (store.categories.isNotEmpty ? store.categories.first : 'General');
  bool showCategories = false;
  final noteController = TextEditingController(text: existing?.note ?? '');
  DateTime date = existing?.date ?? DateTime.now();
  final txnNameOptions = store.transactions
      .where((t) => t.type != TransactionType.transfer)
      .map((t) => t.title)
      .where((t) => t.trim().isNotEmpty)
      .toSet()
      .toList()
    ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  final titleFocusNode = FocusNode();

  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Theme.of(context).bottomSheetTheme.backgroundColor,
    shape: Theme.of(context).bottomSheetTheme.shape,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setState) {
          return Padding(
            padding: EdgeInsets.only(
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
                left: 16,
                right: 16,
                top: 16),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  SegmentedButton<TransactionType>(
                    segments: const [
                      ButtonSegment(
                          value: TransactionType.income,
                          icon: Icon(Icons.arrow_downward),
                          label: Text('Income')),
                      ButtonSegment(
                          value: TransactionType.expense,
                          icon: Icon(Icons.arrow_upward),
                          label: Text('Expense')),
                      ButtonSegment(
                          value: TransactionType.transfer,
                          icon: Icon(Icons.swap_horiz),
                          label: Text('Transfer')),
                    ],
                    selected: {type},
                    onSelectionChanged: (value) =>
                        setState(() => type = value.first),
                  ),
                  const SizedBox(height: 12),
                  Text(
                      existing != null ? 'Edit transaction' : 'New transaction',
                      style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 12),
                  RawAutocomplete<String>(
                    textEditingController: titleController,
                    focusNode: titleFocusNode,
                    optionsBuilder: (value) {
                      final query = value.text.trim().toLowerCase();
                      if (query.isEmpty) return const Iterable.empty();
                      return txnNameOptions
                          .where((name) => name.toLowerCase().contains(query))
                          .toList();
                    },
                    optionsViewBuilder: (context, onSelected, options) =>
                        _AutocompleteOptions(
                      options: options,
                      onSelected: onSelected,
                    ),
                    onSelected: (option) => titleController.text = option,
                    fieldViewBuilder:
                        (context, textEditingController, focusNode, onSubmit) {
                      return TextField(
                        controller: textEditingController,
                        focusNode: focusNode,
                        decoration: const InputDecoration(
                            labelText: 'Transaction name'),
                        textCapitalization: TextCapitalization.sentences,
                        onSubmitted: (_) => onSubmit(),
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: amountController,
                    decoration: const InputDecoration(labelText: 'Amount'),
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                    ],
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: fromAccount,
                    items: store.accounts
                        .map((a) =>
                            DropdownMenuItem(value: a.id, child: Text(a.name)))
                        .toList(),
                    onChanged: (val) => setState(() => fromAccount = val),
                    decoration: InputDecoration(
                        labelText: type == TransactionType.transfer
                            ? 'From account'
                            : 'Account'),
                  ),
                  if (type == TransactionType.transfer)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: DropdownButtonFormField<String>(
                        value: toAccount,
                        items: store.accounts
                            .map((a) => DropdownMenuItem(
                                value: a.id, child: Text(a.name)))
                            .toList(),
                        onChanged: (val) => setState(() => toAccount = val),
                        decoration:
                            const InputDecoration(labelText: 'To account'),
                      ),
                    ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Text('Date',
                          style: Theme.of(context)
                              .textTheme
                              .labelLarge
                              ?.copyWith(fontWeight: FontWeight.w600)),
                      const Spacer(),
                      TextButton.icon(
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: date,
                            firstDate: DateTime(DateTime.now().year - 5),
                            lastDate: DateTime.now(),
                          );
                          if (picked != null &&
                              !picked.isAfter(DateTime.now())) {
                            setState(() => date = picked);
                          }
                        },
                        icon: const Icon(Icons.calendar_today_outlined),
                        label: Text(DateFormat.yMMMd().format(date)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () =>
                        setState(() => showCategories = !showCategories),
                    child: Row(
                      children: [
                        Text('Category',
                            style: Theme.of(context)
                                .textTheme
                                .labelLarge
                                ?.copyWith(fontWeight: FontWeight.w600)),
                        const SizedBox(width: 8),
                        Chip(
                          label: Text(selectedCategory ?? 'General'),
                          labelStyle: TextStyle(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onPrimaryContainer,
                              fontWeight: FontWeight.w700),
                          backgroundColor:
                              Theme.of(context).colorScheme.primaryContainer,
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        const Spacer(),
                        Icon(
                          showCategories
                              ? Icons.expand_less_rounded
                              : Icons.expand_more_rounded,
                        ),
                      ],
                    ),
                  ),
                  if (showCategories) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: store.categories.map((c) {
                        final selected = selectedCategory == c;
                        return ChoiceChip(
                          label: Text(c),
                          selected: selected,
                          onSelected: (_) =>
                              setState(() => selectedCategory = c),
                          visualDensity: VisualDensity.compact,
                        );
                      }).toList(),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: () async {
                          await Navigator.of(context).push(
                            MaterialPageRoute(
                                builder: (_) => const ManageCategoriesPage()),
                          );
                          // Refresh selection in case categories changed while open.
                          final cats = store.categories;
                          if (selectedCategory == null ||
                              !cats.contains(selectedCategory)) {
                            selectedCategory =
                                cats.isNotEmpty ? cats.first : 'General';
                          }
                          if (context.mounted) setState(() {});
                        },
                        icon: const Icon(Icons.edit_outlined, size: 16),
                        label: const Text('Manage categories'),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  TextField(
                    controller: noteController,
                    decoration:
                        const InputDecoration(labelText: 'Note (optional)'),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      if (existing != null)
                        OutlinedButton.icon(
                          onPressed: () async {
                            final confirmed =
                                await _confirmDelete(context, 'transaction');
                            if (!confirmed) return;
                            store.removeTxn(existing.id);
                            if (ctx.mounted) Navigator.pop(ctx);
                          },
                          icon: const Icon(Icons.delete_outline),
                          label: const Text('Delete'),
                        ),
                      if (existing != null) const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton(
                          onPressed: () {
                            final amount =
                                double.tryParse(amountController.text) ?? 0;
                            final title = titleController.text.trim();
                            if (amount <= 0 ||
                                fromAccount == null ||
                                title.isEmpty) {
                              return;
                            }
                            final chosenCategory =
                                selectedCategory ?? 'General';
                            store.ensureCategory(chosenCategory);
                            if (existing == null) {
                              store.addTxn(
                                type: type,
                                amount: amount,
                                date: date,
                                title: title,
                                accountId: fromAccount!,
                                toAccountId: type == TransactionType.transfer
                                    ? toAccount
                                    : null,
                                category: chosenCategory,
                                note: noteController.text.trim().isEmpty
                                    ? null
                                    : noteController.text.trim(),
                              );
                            } else {
                              store.updateTxn(MoneyTxn(
                                id: existing.id,
                                type: type,
                                amount: amount,
                                date: date,
                                title: title,
                                accountId: fromAccount!,
                                toAccountId: type == TransactionType.transfer
                                    ? toAccount
                                    : null,
                                category: chosenCategory,
                                note: noteController.text.trim().isEmpty
                                    ? null
                                    : noteController.text.trim(),
                              ));
                            }
                            Navigator.pop(ctx);
                          },
                          child: Text(existing != null ? 'Update' : 'Save'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
  titleFocusNode.dispose();
}

Future<void> _showAddRecurring(BuildContext context,
    {RecurringItem? existing}) async {
  final store = context.read<FinanceStore>();
  TransactionType type = existing?.type ?? TransactionType.expense;
  String? accountId = existing?.accountId ??
      (store.accounts.isNotEmpty ? store.accounts.first.id : null);
  String? toAccountId = existing?.toAccountId;
  final labelController =
      TextEditingController(text: existing?.label ?? 'Recurring payment');
  final amountController = TextEditingController(
      text: existing != null ? existing.amount.toString() : '');
  final presetCadences = ['Weekly', 'Monthly', 'Quarterly', 'Yearly'];
  String cadence = existing?.cadence ?? 'Monthly';
  if (!presetCadences.contains(cadence)) {
    presetCadences.add(cadence);
  }
  DateTime nextDate =
      existing?.nextDate ?? DateTime.now().add(const Duration(days: 7));
  final recurringNameOptions = {
    ...store.recurring.map((r) => r.label),
    ...store.transactions
        .where((t) => t.type != TransactionType.transfer)
        .map((t) => t.title),
  }.where((n) => n.trim().isNotEmpty).toSet().toList()
    ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  final recurringNameFocus = FocusNode();

  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Theme.of(context).bottomSheetTheme.backgroundColor,
    shape: Theme.of(context).bottomSheetTheme.shape,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setState) => Padding(
          padding: EdgeInsets.only(
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
              left: 16,
              right: 16,
              top: 16),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(existing != null ? 'Edit recurring' : 'Recurring item',
                    style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 12),
                RawAutocomplete<String>(
                  textEditingController: labelController,
                  focusNode: recurringNameFocus,
                  optionsBuilder: (value) {
                    final query = value.text.trim().toLowerCase();
                    if (query.isEmpty) return const Iterable.empty();
                    return recurringNameOptions
                        .where((name) => name.toLowerCase().contains(query))
                        .toList();
                  },
                  optionsViewBuilder: (context, onSelected, options) =>
                      _AutocompleteOptions(
                    options: options,
                    onSelected: onSelected,
                  ),
                  onSelected: (option) => labelController.text = option,
                  fieldViewBuilder:
                      (context, controller, focusNode, onSubmit) => TextField(
                    controller: controller,
                    focusNode: focusNode,
                    decoration: const InputDecoration(labelText: 'Name'),
                    textCapitalization: TextCapitalization.sentences,
                    onSubmitted: (_) => onSubmit(),
                  ),
                ),
                const SizedBox(height: 12),
                SegmentedButton<TransactionType>(
                  segments: const [
                    ButtonSegment(
                        value: TransactionType.income,
                        icon: Icon(Icons.arrow_downward),
                        label: Text('Income')),
                    ButtonSegment(
                        value: TransactionType.expense,
                        icon: Icon(Icons.arrow_upward),
                        label: Text('Expense')),
                    ButtonSegment(
                        value: TransactionType.transfer,
                        icon: Icon(Icons.swap_horiz),
                        label: Text('Transfer')),
                  ],
                  selected: {type},
                  onSelectionChanged: (value) =>
                      setState(() => type = value.first),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: amountController,
                  decoration: const InputDecoration(labelText: 'Amount'),
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                  ],
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: accountId,
                  items: store.accounts
                      .map((a) =>
                          DropdownMenuItem(value: a.id, child: Text(a.name)))
                      .toList(),
                  onChanged: (val) => setState(() => accountId = val),
                  decoration: InputDecoration(
                      labelText: type == TransactionType.transfer
                          ? 'From account'
                          : 'Account'),
                ),
                if (type == TransactionType.transfer)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: DropdownButtonFormField<String>(
                      value: toAccountId,
                      items: store.accounts
                          .map((a) => DropdownMenuItem(
                              value: a.id, child: Text(a.name)))
                          .toList(),
                      onChanged: (val) => setState(() => toAccountId = val),
                      decoration:
                          const InputDecoration(labelText: 'To account'),
                    ),
                  ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: cadence,
                  items: presetCadences
                      .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                      .toList(),
                  onChanged: (val) {
                    if (val != null) setState(() => cadence = val);
                  },
                  decoration: const InputDecoration(labelText: 'Cadence'),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Text('Next date',
                        style: Theme.of(context)
                            .textTheme
                            .labelLarge
                            ?.copyWith(fontWeight: FontWeight.w600)),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: nextDate,
                          firstDate: DateTime(DateTime.now().year - 3),
                          lastDate: DateTime(DateTime.now().year + 3),
                        );
                        if (picked != null) {
                          setState(() => nextDate = picked);
                        }
                      },
                      icon: const Icon(Icons.calendar_today_outlined),
                      label: Text(DateFormat.yMMMd().format(nextDate)),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    if (existing != null)
                      OutlinedButton.icon(
                        onPressed: () async {
                          final confirmed =
                              await _confirmDelete(context, 'recurring item');
                          if (!confirmed) return;
                          store.removeRecurring(existing.id);
                          if (ctx.mounted) Navigator.pop(ctx);
                        },
                        icon: const Icon(Icons.delete_outline),
                        label: const Text('Delete'),
                      ),
                    if (existing != null) const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        onPressed: () {
                          final amount =
                              double.tryParse(amountController.text) ?? 0;
                          final label = labelController.text.trim().isEmpty
                              ? 'Recurring payment'
                              : labelController.text.trim();
                          if (amount <= 0 || accountId == null) return;
                          if (existing == null) {
                            store.addRecurring(
                              type: type,
                              amount: amount,
                              accountId: accountId!,
                              toAccountId: type == TransactionType.transfer
                                  ? toAccountId
                                  : null,
                              nextDate: nextDate,
                              cadence: cadence,
                              label: label,
                            );
                          } else {
                            store.updateRecurring(RecurringItem(
                              id: existing.id,
                              type: type,
                              amount: amount,
                              accountId: accountId!,
                              toAccountId: type == TransactionType.transfer
                                  ? toAccountId
                                  : null,
                              nextDate: nextDate,
                              cadence: cadence,
                              label: label,
                            ));
                          }
                          Navigator.pop(ctx);
                        },
                        child: Text(existing != null ? 'Update' : 'Save'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
  recurringNameFocus.dispose();
}

Future<void> _showAddBorrow(BuildContext context,
    {BorrowItem? existing}) async {
  final store = context.read<FinanceStore>();
  final personController = TextEditingController(text: existing?.person ?? '');
  final amountController = TextEditingController(
      text: existing != null ? existing.amount.toString() : '');
  final accountId = ValueNotifier<String?>(
      existing?.accountId.isNotEmpty == true
          ? existing!.accountId
          : (store.accounts.isNotEmpty ? store.accounts.first.id : null));
  bool isLent = existing?.isLent ?? true;
  DateTime startDate = existing?.startDate ?? DateTime.now();
  DateTime dueDate =
      existing?.dueDate ?? DateTime.now().add(const Duration(days: 30));
  final noteController = TextEditingController(text: existing?.note ?? '');
  bool settled = existing?.settled ?? false;
  final borrowNameOptions = store.loans
      .map((l) => l.person)
      .where((n) => n.trim().isNotEmpty)
      .toSet()
      .toList()
    ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  final borrowNameFocus = FocusNode();

  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Theme.of(context).bottomSheetTheme.backgroundColor,
    shape: Theme.of(context).bottomSheetTheme.shape,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => Padding(
        padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
            left: 16,
            right: 16,
            top: 16),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(existing != null ? 'Edit borrow/lend' : 'Borrow / lend',
                  style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 12),
              RawAutocomplete<String>(
                textEditingController: personController,
                focusNode: borrowNameFocus,
                optionsBuilder: (value) {
                  final query = value.text.trim().toLowerCase();
                  if (query.isEmpty) return const Iterable.empty();
                  return borrowNameOptions
                      .where((name) => name.toLowerCase().contains(query))
                      .toList();
                },
                optionsViewBuilder: (context, onSelected, options) =>
                    _AutocompleteOptions(
                        options: options, onSelected: onSelected),
                onSelected: (option) => personController.text = option,
                fieldViewBuilder: (context, controller, focusNode, onSubmit) =>
                    TextField(
                  controller: controller,
                  focusNode: focusNode,
                  decoration:
                      const InputDecoration(labelText: 'Person or contact'),
                  textCapitalization: TextCapitalization.words,
                  onSubmitted: (_) => onSubmit(),
                ),
              ),
              const SizedBox(height: 12),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(
                      value: true,
                      icon: Icon(Icons.arrow_upward),
                      label: Text('I lent')),
                  ButtonSegment(
                      value: false,
                      icon: Icon(Icons.arrow_downward),
                      label: Text('I borrowed')),
                ],
                selected: {isLent},
                onSelectionChanged: (v) => setState(() => isLent = v.first),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: amountController,
                decoration: const InputDecoration(labelText: 'Amount'),
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                ],
              ),
              const SizedBox(height: 12),
              if (store.accounts.isNotEmpty)
                ValueListenableBuilder<String?>(
                  valueListenable: accountId,
                  builder: (context, selected, _) => DropdownButtonFormField(
                    value: selected,
                    decoration: const InputDecoration(labelText: 'Account'),
                    items: store.accounts
                        .map((a) => DropdownMenuItem(
                              value: a.id,
                              child: Text(a.name),
                            ))
                        .toList(),
                    onChanged: (v) => accountId.value = v,
                  ),
                )
              else
                const Text('Add an account first to record this entry'),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Text('Date given',
                            style: Theme.of(context)
                                .textTheme
                                .labelLarge
                                ?.copyWith(fontWeight: FontWeight.w600)),
                        const Spacer(),
                        TextButton.icon(
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: context,
                              initialDate: startDate,
                              firstDate: DateTime(DateTime.now().year - 5),
                              lastDate: DateTime.now(),
                            );
                            if (!ctx.mounted) return;
                            if (picked != null) {
                              setState(() => startDate = picked);
                            }
                          },
                          icon: const Icon(Icons.calendar_today_outlined),
                          label: Text(DateFormat.yMMMd().format(startDate)),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Row(
                      children: [
                        Text('Repay date',
                            style: Theme.of(context)
                                .textTheme
                                .labelLarge
                                ?.copyWith(fontWeight: FontWeight.w600)),
                        const Spacer(),
                        TextButton.icon(
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: context,
                              initialDate: dueDate,
                              firstDate: DateTime(DateTime.now().year - 1),
                              lastDate: DateTime(DateTime.now().year + 5),
                            );
                            if (!ctx.mounted) return;
                            if (picked != null) {
                              setState(() => dueDate = picked);
                            }
                          },
                          icon: const Icon(Icons.calendar_today_outlined),
                          label: Text(DateFormat.yMMMd().format(dueDate)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: noteController,
                decoration: const InputDecoration(labelText: 'Note (optional)'),
                maxLines: 2,
              ),
              const SizedBox(height: 12),
              Container(
                // Match switch tile with app card styling
                decoration: BoxDecoration(
                  color: Color.alphaBlend(
                      Theme.of(context).colorScheme.primary.withValues(
                          alpha:
                              Theme.of(context).brightness == Brightness.light
                                  ? 0.10
                                  : 0.16),
                      Theme.of(context).cardColor),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                      color: Theme.of(context)
                          .colorScheme
                          .primary
                          .withValues(alpha: 0.35)),
                ),
                child: SwitchListTile(
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  title: const Text('Mark as settled'),
                  value: settled,
                  onChanged: (v) => setState(() => settled = v),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  if (existing != null)
                    OutlinedButton.icon(
                      onPressed: () async {
                        final confirmed =
                            await _confirmDelete(context, 'borrow/lend item');
                        if (!confirmed) return;
                        store.removeBorrow(existing.id);
                        if (ctx.mounted) Navigator.pop(ctx);
                      },
                      icon: const Icon(Icons.delete_outline),
                      label: const Text('Delete'),
                    ),
                  if (existing != null) const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: () {
                        final amount =
                            double.tryParse(amountController.text) ?? 0;
                        final person = personController.text.trim();
                        final chosenAccount = accountId.value;
                        if (amount <= 0 ||
                            person.isEmpty ||
                            chosenAccount == null ||
                            chosenAccount.isEmpty) {
                          return;
                        }
                        if (existing == null) {
                          store.addBorrow(
                            person: person,
                            amount: amount,
                            isLent: isLent,
                            accountId: chosenAccount,
                            startDate: startDate,
                            dueDate: dueDate,
                            note: noteController.text.trim().isEmpty
                                ? null
                                : noteController.text.trim(),
                            settled: settled,
                          );
                        } else {
                          store.updateBorrow(BorrowItem(
                            id: existing.id,
                            person: person,
                            amount: amount,
                            accountId: chosenAccount,
                            isLent: isLent,
                            startDate: startDate,
                            dueDate: dueDate,
                            note: noteController.text.trim().isEmpty
                                ? null
                                : noteController.text.trim(),
                            settled: settled,
                          ));
                        }
                        Navigator.pop(ctx);
                      },
                      child: Text(existing != null ? 'Update' : 'Save'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
  borrowNameFocus.dispose();
}

Future<void> _exportData(BuildContext context, FinanceStore store) async {
  final data = store.toJson();
  final jsonStr = const JsonEncoder.withIndent('  ').convert(data);
  final defaultName =
      'finapp-export-${DateFormat('yyyyMMdd-HHmmss').format(DateTime.now())}.json';
  try {
    String? savePath;
    try {
      final location = await fs.getSaveLocation(suggestedName: defaultName);
      savePath = location?.path;
    } on UnimplementedError {
      savePath = null;
    }

    // Fallback: let user pick a folder, then drop the file there.
    if (savePath == null) {
      try {
        final dirPath = await fs.getDirectoryPath();
        if (dirPath != null) {
          savePath = '$dirPath/$defaultName';
        }
      } on UnimplementedError {
        savePath = null;
      }
    }

    if (savePath == null) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Saving is not supported on this platform yet.'),
          ),
        );
      }
      return;
    }
    await File(savePath).writeAsString(jsonStr);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Exported to $savePath')),
      );
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Export failed: $e')),
      );
    }
  }
}

Future<void> _importData(BuildContext context, FinanceStore store) async {
  try {
    const jsonGroup = fs.XTypeGroup(label: 'JSON', extensions: ['json']);
    final file = await fs.openFile(acceptedTypeGroups: [jsonGroup]);
    if (file == null) return;
    final contents = await file.readAsString();

    final data = jsonDecode(contents);
    if (data is Map<String, dynamic>) {
      await store.importFromJson(data);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Import successful from ${file.name}')),
        );
      }
    } else {
      throw const FormatException('Invalid JSON structure');
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Import failed: $e')),
      );
    }
  }
}
