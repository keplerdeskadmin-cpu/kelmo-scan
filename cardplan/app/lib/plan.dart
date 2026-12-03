import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

class CardInfo {
  CardInfo({required this.id, required this.name, this.last = '', this.limit = 0, required this.stmt, required this.due, this.color = 'blue', this.notes = ''});
  factory CardInfo.fromJson(Map<String, dynamic> j) => CardInfo(
      id: '${j['id']}', name: '${j['name'] ?? ''}', last: '${j['last'] ?? ''}', limit: (j['limit'] as num?)?.toDouble() ?? 0,
      stmt: (j['stmt'] as num?)?.toInt() ?? 1, due: (j['due'] as num?)?.toInt() ?? 1, color: '${j['color'] ?? 'blue'}', notes: '${j['notes'] ?? ''}');
  String id, name, last, color, notes;
  double limit;
  int stmt, due;
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'last': last, 'limit': limit, 'stmt': stmt, 'due': due, 'color': color, 'notes': notes};
  Color get col => cardColors[color] ?? cardColors['blue']!;
}

/// One manual entry. type: spend | pay | fee | markup.
/// For a payment, [from] is 'cash' (own money) or the id of the other card that paid it.
class Txn {
  Txn({required this.id, required this.card, required this.amount, required this.date, this.type = 'spend', this.from = 'cash', this.note = ''});
  factory Txn.fromJson(Map<String, dynamic> j) => Txn(
      id: '${j['id']}', card: '${j['card']}', amount: (j['amount'] as num?)?.toDouble() ?? 0, date: '${j['date']}',
      type: '${j['type'] ?? 'spend'}', from: '${j['from'] ?? 'cash'}', note: '${j['note'] ?? ''}');
  final String id, card, date, type, from, note; // date = yyyy-mm-dd
  final double amount;
  DateTime get day => fromIso(date);
  bool get isPay => type == 'pay';
  bool get byCard => isPay && from != 'cash' && from.isNotEmpty;
  Map<String, dynamic> toJson() => {'id': id, 'card': card, 'amount': amount, 'date': date, 'type': type, 'from': from, 'note': note};
}

const txnTypes = {'spend': 'Spending', 'pay': 'Payment', 'fee': 'Fee', 'markup': 'Markup'};

const cardColors = {
  'blue': Color(0xFF0A5CFF), 'red': Color(0xFFE6261F), 'amber': Color(0xFFE0A000), 'green': Color(0xFF00A05A),
  'purple': Color(0xFF7B3FE4), 'black': Color(0xFF222222),
};
const _mon = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const monthNames = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];

DateTime d0(DateTime d) => DateTime(d.year, d.month, d.day);
DateTime onDay(int y, int m, int day) => DateTime(y, m, day.clamp(1, DateTime(y, m + 1, 0).day));
int days(DateTime a, DateTime b) => (d0(b).difference(d0(a)).inHours / 24).round();
String iso(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
DateTime fromIso(String s) { final p = s.split('-').map(int.parse).toList(); return DateTime(p[0], p[1], p[2]); }
String fmt(DateTime d) => '${d.day} ${_mon[d.month - 1]}';
String fmtY(DateTime d) => '${d.day} ${_mon[d.month - 1]} ${d.year}';
String pkr(num n) {
  final s = n.round().abs().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) { if (i > 0 && (s.length - i) % 3 == 0) b.write(','); b.write(s[i]); }
  return 'Rs ${n < 0 ? '-' : ''}$b';
}

class Cycle {
  Cycle(this.from, this.stmt, this.due);
  final DateTime from, stmt, due;
}

/// One move of the card cycle: on [date] use [payer] to pay [paid]'s bill.
class RotStep {
  RotStep(this.date, this.payer, this.paid, this.amount, this.nextDue, this.first);
  final DateTime date, nextDue;
  final CardInfo payer;
  final CardInfo? paid;
  final double amount;
  final bool first;
  String get key => '${iso(date)}:${payer.id}';
}

/// The bill to look at now for one card.
/// status: none | paid | min | unpaid | late | upcoming
class BillInfo {
  BillInfo(this.card, this.stmt, this.due, this.amount, this.min, this.paid, this.left, this.status, {this.estimate = false, this.carried = false});
  final CardInfo card;
  final DateTime stmt, due;
  final double amount, min, paid;
  final int left;
  final String status;
  final bool estimate, carried; // carried = last bill was only partly paid
  double get remaining => math.max(0, amount - paid);
}

class Warn {
  Warn(this.level, this.title, this.text, {this.action});
  final int level; // 2 red, 1 amber
  final String title, text;
  final String? action; // 'payoff'
}

class Ev {
  Ev(this.date, this.kind, this.title, this.card, {this.amount});
  final DateTime date;
  final String kind; // stmt | due | plan | paid
  final String title;
  final CardInfo? card;
  final double? amount;
}

class Plan extends ChangeNotifier {
  static final Plan i = Plan._();
  Plan._();
  static const _ch = MethodChannel('cardplan/reminders');

  List<CardInfo> cards = [];
  List<Txn> txns = [];
  Map<String, dynamic>? rotation; // {start, amount, date, done: [keys]}
  Map<String, dynamic>? repay; // {monthly, rate, debt, date}
  double minPct = 5;
  double rate = 3.5; // monthly markup % used by the calculator
  late SharedPreferences _p;

  Future<void> load() async {
    _p = await SharedPreferences.getInstance();
    final s = _p.getString('plan');
    if (s != null) fromJson(jsonDecode(s) as Map<String, dynamic>);
  }

  void fromJson(Map<String, dynamic> j) {
    cards = [for (final c in (j['cards'] as List? ?? [])) CardInfo.fromJson(c as Map<String, dynamic>)];
    txns = [for (final s in (j['spends'] as List? ?? [])) Txn.fromJson(s as Map<String, dynamic>)];
    rotation = j['rotation'] == null ? null : Map<String, dynamic>.from(j['rotation'] as Map);
    repay = j['repay'] == null ? null : Map<String, dynamic>.from(j['repay'] as Map);
    minPct = (j['minPct'] as num?)?.toDouble() ?? 5;
    rate = (j['rate'] as num?)?.toDouble() ?? 3.5;
  }

  Map<String, dynamic> toJson() => {
        'app': 'card-planner', 'v': 2,
        'cards': [for (final c in cards) c.toJson()], 'spends': [for (final s in txns) s.toJson()],
        if (rotation != null) 'rotation': rotation, if (repay != null) 'repay': repay, 'minPct': minPct, 'rate': rate,
      };

  Future<void> save() async {
    await _p.setString('plan', jsonEncode(toJson()));
    notifyListeners();
    await scheduleReminders();
  }

  String exportText() => const JsonEncoder.withIndent(' ').convert(toJson());
  bool importText(String s) {
    try {
      final j = jsonDecode(s.trim()) as Map<String, dynamic>;
      if (j['cards'] is! List) return false;
      fromJson(j);
      save();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> resetAll() async {
    cards.clear();
    txns.clear();
    rotation = null;
    repay = null;
    await save();
  }

  String newId() => DateTime.now().microsecondsSinceEpoch.toRadixString(36);
  CardInfo? card(String id) { for (final c in cards) { if (c.id == id) return c; } return null; }
  CardInfo? other(CardInfo c) { for (final x in cards) { if (x.id != c.id) return x; } return null; }

  void addTxn(Txn t) { txns.removeWhere((x) => x.id == t.id); txns.add(t); save(); }
  void deleteTxn(String id) { txns.removeWhere((x) => x.id == id); save(); }

  // ── balances
  bool _charges(Txn t, CardInfo c) => (t.card == c.id && !t.isPay) || (t.isPay && t.from == c.id);
  double balanceUpTo(CardInfo c, DateTime? upTo) {
    var b = 0.0;
    for (final t in txns) {
      if (upTo != null && t.day.isAfter(upTo)) continue;
      if (_charges(t, c)) b += t.amount;
      if (t.isPay && t.card == c.id) b -= t.amount;
    }
    return b;
  }

  double balance(CardInfo c) => balanceUpTo(c, null);
  double available(CardInfo c) => c.limit - balance(c);
  double paidTo(CardInfo c, DateTime after, DateTime upTo) =>
      txns.where((t) => t.isPay && t.card == c.id && t.day.isAfter(after) && !t.day.isAfter(upTo)).fold(0.0, (a, t) => a + t.amount);
  double minFor(double amount) => amount <= 0 ? 0 : math.min(amount, math.max(amount * minPct / 100, 500));

  // ── billing dates (a purchase on the statement day goes on that statement)
  DateTime stmtOnOrAfter(CardInfo c, DateTime t) {
    var s = onDay(t.year, t.month, c.stmt);
    if (s.isBefore(d0(t))) s = onDay(t.year, t.month + 1, c.stmt);
    return s;
  }

  DateTime stmtBefore(CardInfo c, DateTime t) {
    var s = onDay(t.year, t.month, c.stmt);
    if (!s.isBefore(d0(t))) s = onDay(t.year, t.month - 1, c.stmt);
    return s;
  }

  DateTime dueAfter(CardInfo c, DateTime s) {
    var d = onDay(s.year, s.month, c.due);
    if (!d.isAfter(s)) d = onDay(s.year, s.month + 1, c.due);
    return d;
  }

  Cycle cycleOf(CardInfo c, DateTime t) {
    final s = stmtOnOrAfter(c, t);
    return Cycle(stmtBefore(c, s).add(const Duration(days: 1)), s, dueAfter(c, s));
  }

  BillInfo bill(CardInfo c, DateTime today) {
    final far = DateTime(2100);
    final last = stmtBefore(c, today.add(const Duration(days: 1)));
    final due = dueAfter(c, last);
    final amount = math.max(0.0, balanceUpTo(c, last));
    final paid = paidTo(c, last, far);
    final mn = minFor(amount);
    if (!today.isAfter(due)) {
      final st = amount <= 0 ? 'none' : paid >= amount - 0.5 ? 'paid' : paid >= mn ? 'min' : 'unpaid';
      return BillInfo(c, last, due, amount, mn, paid, days(today, due), st);
    }
    if (amount > 0 && paid < mn) return BillInfo(c, last, due, amount, mn, paid, days(today, due), 'late');
    final carried = amount > 0 && paid < amount - 0.5;
    final nx = cycleOf(c, today);
    final est = math.max(0.0, balance(c));
    return BillInfo(c, nx.stmt, nx.due, est, minFor(est), 0, days(today, nx.due), est <= 0 ? 'none' : 'upcoming',
        estimate: true, carried: carried);
  }

  int freeDays(CardInfo c, DateTime t) => days(t, cycleOf(c, t).due);
  CardInfo? bestToday() {
    if (cards.isEmpty) return null;
    final t = d0(DateTime.now());
    final ok = cards.where((c) => available(c) > 0).toList();
    final l = ok.isEmpty ? [...cards] : ok;
    l.sort((a, b) => freeDays(b, t).compareTo(freeDays(a, t)));
    return l.first;
  }

  bool get cycling => rotation != null || txns.any((t) => t.byCard);

  // ── warnings shown on Home
  List<Warn> warnings() {
    final today = d0(DateTime.now());
    final out = <Warn>[];
    for (final c in cards) {
      final b = bill(c, today);
      if (b.status == 'late') {
        out.add(Warn(2, '${c.name} bill is LATE', 'Last date was ${fmt(b.due)}. Late charges and markup will be added. Pay at least ${pkr(b.min - b.paid)} now.'));
      } else if (b.status == 'unpaid' && b.left <= 3) {
        out.add(Warn(2, '${c.name}: ${b.left == 0 ? 'last day TODAY' : 'only ${b.left} days left'}', 'Pay ${pkr(b.remaining)} by ${fmt(b.due)} to avoid late fee and markup.'));
      } else if (b.status == 'min') {
        out.add(Warn(1, '${c.name}: only part paid', 'You paid ${pkr(b.paid)} of ${pkr(b.amount)}. Markup will be charged on the rest and you lose the interest-free period on new spending.'));
      }
      if (b.carried) {
        out.add(Warn(1, '${c.name}: last bill not fully paid', 'Markup is being charged on the unpaid amount, and new spending has no free days.'));
      }
      if (c.limit > 0 && available(c) < 0) {
        out.add(Warn(2, '${c.name} is over limit', 'Used ${pkr(balance(c))} of ${pkr(c.limit)}. Over-limit fee may apply.'));
      }
    }
    if (cycling && repay == null) {
      out.add(Warn(2, 'Risky: card pays card',
          'One card is paying the other, but you have no plan to pay it back with your own money. The debt does not go down, and fees/markup keep adding up.',
          action: 'payoff'));
    }
    return out;
  }

  // ── calendar
  List<Ev> events(DateTime from, DateTime to) {
    final out = <Ev>[];
    for (final c in cards) {
      for (var m = -1; m <= 4; m++) {
        final s = onDay(from.year, from.month + m, c.stmt);
        final d = dueAfter(c, s);
        if (!s.isBefore(from) && !s.isAfter(to)) out.add(Ev(s, 'stmt', '${c.name} bill comes', c));
        if (!d.isBefore(from) && !d.isAfter(to)) out.add(Ev(d, 'due', '${c.name} last date to pay', c));
      }
    }
    for (final st in steps(24)) {
      if (st.first || isDone(st)) continue;
      if (!st.date.isBefore(from) && !st.date.isAfter(to)) {
        out.add(Ev(st.date, 'plan', 'Plan: pay ${st.paid!.name} with ${st.payer.name}', st.paid, amount: st.amount));
      }
    }
    for (final t in txns.where((t) => t.isPay)) {
      if (t.day.isBefore(from) || t.day.isAfter(to)) continue;
      final c = card(t.card);
      final src = t.byCard ? ' (from ${card(t.from)?.name ?? 'card'})' : '';
      out.add(Ev(t.day, 'paid', 'Paid ${c?.name ?? ''}$src', c, amount: t.amount));
    }
    const order = {'paid': 0, 'stmt': 1, 'plan': 2, 'due': 3};
    out.sort((a, b) => a.date != b.date ? a.date.compareTo(b.date) : order[a.kind]!.compareTo(order[b.kind]!));
    return out;
  }

  // ── card cycle (rotation)
  List<RotStep> steps([int n = 12]) {
    final r = rotation;
    if (r == null || cards.length < 2) return [];
    var payer = card('${r['start']}');
    if (payer == null) return [];
    final amount = (r['amount'] as num?)?.toDouble() ?? 0;
    var date = fromIso('${r['date']}');
    CardInfo? paid;
    final out = <RotStep>[];
    for (var i = 0; i < n; i++) {
      final due = cycleOf(payer!, date).due;
      out.add(RotStep(date, payer, paid, amount, due, i == 0));
      paid = payer;
      payer = cards.firstWhere((c) => c.id != paid!.id);
      date = due;
    }
    return out;
  }

  void startRotation(CardInfo c, double amount, DateTime date, {bool addSpend = true}) {
    txns.removeWhere((t) => t.id.startsWith('rot:'));
    rotation = {'start': c.id, 'amount': amount, 'date': iso(date), 'done': <String>[]};
    if (addSpend) txns.add(Txn(id: 'rot:start', card: c.id, amount: amount, date: iso(date), note: 'Card cycle start'));
    save();
  }

  void stopRotation() {
    txns.removeWhere((t) => t.id.startsWith('rot:'));
    rotation = null;
    save();
  }

  bool isDone(RotStep s) => ((rotation?['done'] as List?) ?? const []).contains(s.key);

  /// Marking a step done also records the payment (paid card ← payer card).
  void toggleDone(RotStep s) {
    final d = [...((rotation?['done'] as List?) ?? const [])];
    final id = 'rot:${s.key}';
    if (d.contains(s.key)) {
      d.remove(s.key);
      txns.removeWhere((t) => t.id == id);
    } else {
      d.add(s.key);
      txns.add(Txn(id: id, card: s.paid!.id, amount: s.amount, date: iso(s.date), type: 'pay', from: s.payer.id, note: 'Card cycle'));
    }
    rotation!['done'] = d;
    save();
  }

  // ── pay-off maths (monthly markup r in %)
  static int? monthsToClear(double debt, double monthly, double ratePct) {
    final r = ratePct / 100;
    if (debt <= 0) return 0;
    if (monthly <= debt * r) return null;
    if (r == 0) return (debt / monthly).ceil();
    return (-math.log(1 - r * debt / monthly) / math.log(1 + r)).ceil();
  }

  static double monthlyFor(double debt, int months, double ratePct) {
    final r = ratePct / 100;
    if (months <= 0) return debt;
    if (r == 0) return debt / months;
    return debt * r / (1 - math.pow(1 + r, -months));
  }

  double get totalDebt => cards.fold(0.0, (a, c) => a + math.max(0.0, balance(c)));

  // ── reminders
  Future<void> scheduleReminders() async {
    final on = _p.getBool('reminders') ?? true;
    final list = <Map<String, Object>>[];
    if (on) {
      final now = DateTime.now(), today = d0(now);
      final planned = {for (final st in steps()) if (!st.first) '${st.paid!.id}${iso(st.date)}'};
      for (final c in cards) {
        final b = bill(c, today);
        if (!['unpaid', 'min', 'upcoming', 'late'].contains(b.status)) continue;
        if (planned.contains('${c.id}${iso(b.due)}')) continue;
        for (final before in [3, 0]) {
          final at = DateTime(b.due.year, b.due.month, b.due.day - before, 10);
          if (at.isBefore(now) || at.difference(now).inDays > 70) continue;
          list.add({
            'id': '${c.id}${iso(b.due)}$before'.hashCode & 0x7fffffff,
            'at': at.millisecondsSinceEpoch,
            'title': before == 0 ? '${c.name}: last day to pay is TODAY' : '${c.name}: bill due in 3 days',
            'body': 'Pay ${pkr(b.remaining)} by ${fmtY(b.due)} (minimum ${pkr(b.min)})',
          });
        }
      }
      for (final st in steps()) {
        if (st.first || isDone(st)) continue;
        for (final before in [1, 0]) {
          final at = DateTime(st.date.year, st.date.month, st.date.day - before, 10);
          if (at.isBefore(now) || at.difference(now).inDays > 70) continue;
          list.add({
            'id': 'rot${st.key}$before'.hashCode & 0x7fffffff,
            'at': at.millisecondsSinceEpoch,
            'title': before == 0 ? 'Today: pay ${st.paid!.name} with ${st.payer.name}' : 'Tomorrow: pay ${st.paid!.name} with ${st.payer.name}',
            'body': '${pkr(st.amount)} · ${st.paid!.name} last date ${fmtY(st.date)}',
          });
        }
      }
    }
    try { await _ch.invokeMethod('schedule', {'items': list}); } catch (_) {}
  }

  bool get remindersOn => _p.getBool('reminders') ?? true;
  Future<void> setReminders(bool v) async { await _p.setBool('reminders', v); await scheduleReminders(); notifyListeners(); }
}
