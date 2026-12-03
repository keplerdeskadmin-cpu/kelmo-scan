import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Same data layout as the web planner, so its backup can be pasted here.
class CardInfo {
  CardInfo({required this.id, required this.name, this.last = '', this.limit = 0, required this.stmt, required this.due, this.color = 'blue'});
  factory CardInfo.fromJson(Map<String, dynamic> j) => CardInfo(
      id: '${j['id']}', name: '${j['name'] ?? ''}', last: '${j['last'] ?? ''}', limit: (j['limit'] as num?)?.toDouble() ?? 0,
      stmt: (j['stmt'] as num?)?.toInt() ?? 1, due: (j['due'] as num?)?.toInt() ?? 1, color: '${j['color'] ?? 'blue'}');
  String id, name, last, color;
  double limit;
  int stmt, due;
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'last': last, 'limit': limit, 'stmt': stmt, 'due': due, 'color': color};
  Color get col => cardColors[color] ?? cardColors['blue']!;
}

class Spend {
  Spend({required this.id, required this.card, required this.amount, required this.date, this.note = ''});
  factory Spend.fromJson(Map<String, dynamic> j) =>
      Spend(id: '${j['id']}', card: '${j['card']}', amount: (j['amount'] as num?)?.toDouble() ?? 0, date: '${j['date']}', note: '${j['note'] ?? ''}');
  final String id, card, date, note; // date = yyyy-mm-dd
  final double amount;
  Map<String, dynamic> toJson() => {'id': id, 'card': card, 'amount': amount, 'date': date, 'note': note};
}

const cardColors = {
  'blue': Color(0xFF0A5CFF), 'red': Color(0xFFE6261F), 'amber': Color(0xFFE0A000), 'green': Color(0xFF00A05A),
  'purple': Color(0xFF7B3FE4), 'black': Color(0xFF222222),
};
const _mon = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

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

/// One move of the "chakkar": on [date] use [payer] to pay [paid]'s bill.
class RotStep {
  RotStep(this.date, this.payer, this.paid, this.amount, this.nextDue, this.first);
  final DateTime date, nextDue; // nextDue = when the payer's own bill must be paid
  final CardInfo payer;
  final CardInfo? paid; // null on the first step (the first purchase)
  final double amount;
  final bool first;
  String get key => '${iso(date)}:${payer.id}';
}

class Bill {
  Bill(this.key, this.stmt, this.due, this.amount, this.estimated, this.min, this.paid, this.left, {this.upcoming = false});
  final String key;
  final DateTime stmt, due;
  final double amount;
  final bool estimated, paid, upcoming;
  final double? min;
  final int left;
}

/// All the planner data + billing maths, saved on the phone.
class Plan extends ChangeNotifier {
  static final Plan i = Plan._();
  Plan._();
  static const _ch = MethodChannel('cardplan/reminders');

  List<CardInfo> cards = [];
  List<Spend> spends = [];
  Map<String, Map<String, dynamic>> bills = {};
  Map<String, dynamic>? rotation; // {start: cardId, amount, date: yyyy-mm-dd, done: [step keys]}
  late SharedPreferences _p;

  Future<void> load() async {
    _p = await SharedPreferences.getInstance();
    final s = _p.getString('plan');
    if (s != null) fromJson(jsonDecode(s) as Map<String, dynamic>);
  }

  void fromJson(Map<String, dynamic> j) {
    cards = [for (final c in (j['cards'] as List? ?? [])) CardInfo.fromJson(c as Map<String, dynamic>)];
    spends = [for (final s in (j['spends'] as List? ?? [])) Spend.fromJson(s as Map<String, dynamic>)];
    bills = {for (final e in ((j['bills'] as Map?) ?? {}).entries) '${e.key}': Map<String, dynamic>.from(e.value as Map)};
    rotation = j['rotation'] == null ? null : Map<String, dynamic>.from(j['rotation'] as Map);
  }

  Map<String, dynamic> toJson() =>
      {'cards': [for (final c in cards) c.toJson()], 'spends': [for (final s in spends) s.toJson()], 'bills': bills,
        if (rotation != null) 'rotation': rotation};

  /// The chakkar: first purchase on card A, then on every due date the other card pays the bill.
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

  bool isDone(RotStep s) => ((rotation?['done'] as List?) ?? const []).contains(s.key);
  void toggleDone(RotStep s) {
    final d = [...((rotation?['done'] as List?) ?? const [])];
    d.contains(s.key) ? d.remove(s.key) : d.add(s.key);
    rotation!['done'] = d;
    save();
  }

  Future<void> save() async {
    await _p.setString('plan', jsonEncode(toJson()));
    notifyListeners();
    await scheduleReminders();
  }

  String newId() => DateTime.now().microsecondsSinceEpoch.toRadixString(36);
  CardInfo? card(String id) { for (final c in cards) { if (c.id == id) return c; } return null; }

  // ── billing maths (a purchase on the statement day goes on that statement)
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

  int freeDays(CardInfo c, DateTime t) => days(t, cycleOf(c, t).due);
  String billKey(CardInfo c, DateTime s) => '${c.id}:${iso(s)}';

  double spentIn(CardInfo c, DateTime from, DateTime to) => spends
      .where((x) => x.card == c.id && !fromIso(x.date).isBefore(from) && !fromIso(x.date).isAfter(to))
      .fold(0.0, (a, x) => a + x.amount);

  Bill currentBill(CardInfo c, DateTime today) {
    final last = stmtBefore(c, today.add(const Duration(days: 1)));
    final prev = stmtBefore(c, last);
    final due = dueAfter(c, last);
    final k = billKey(c, last);
    if (days(today, due) < 0 && !bills.containsKey(k)) {
      final nx = cycleOf(c, today), nk = billKey(c, nx.stmt), nb = bills[nk] ?? {};
      final amt = (nb['amount'] as num?)?.toDouble();
      return Bill(nk, nx.stmt, nx.due, amt ?? spentIn(c, nx.from, nx.stmt), amt == null, (nb['min'] as num?)?.toDouble(),
          nb['paid'] == true, days(today, nx.due), upcoming: true);
    }
    final b = bills[k] ?? {};
    final amt = (b['amount'] as num?)?.toDouble();
    return Bill(k, last, due, amt ?? spentIn(c, prev.add(const Duration(days: 1)), last), amt == null,
        (b['min'] as num?)?.toDouble(), b['paid'] == true, days(today, due));
  }

  CardInfo? bestToday() {
    if (cards.isEmpty) return null;
    final t = d0(DateTime.now());
    return ([...cards]..sort((a, b) => freeDays(b, t).compareTo(freeDays(a, t)))).first;
  }

  void setBill(String key, Map<String, dynamic> v) {
    final b = bills[key] ?? {};
    v.forEach((k, x) { if (x == null) { b.remove(k); } else { b[k] = x; } });
    bills[key] = b;
    save();
  }

  // ── reminders: 3 days before and on the due day, 10:00, next ~70 days, unpaid bills only
  Future<void> scheduleReminders() async {
    final on = _p.getBool('reminders') ?? true;
    final list = <Map<String, Object>>[];
    if (on && rotation == null) {
      final now = DateTime.now(), today = d0(now);
      for (final c in cards) {
        for (var m = -1; m < 3; m++) {
          final s = onDay(today.year, today.month + m, c.stmt);
          final due = dueAfter(c, s);
          if (bills[billKey(c, s)]?['paid'] == true) continue;
          for (final before in [3, 0]) {
            final at = DateTime(due.year, due.month, due.day - before, 10);
            if (at.isBefore(now) || at.difference(now).inDays > 70) continue;
            final amt = (bills[billKey(c, s)]?['amount'] as num?)?.toDouble();
            list.add({
              'id': '${c.id}${iso(due)}$before'.hashCode & 0x7fffffff,
              'at': at.millisecondsSinceEpoch,
              'title': before == 0 ? '${c.name}: last day to pay is TODAY' : '${c.name}: bill due in 3 days',
              'body': 'Pay by ${fmtY(due)}${amt != null ? ' · ${pkr(amt)}' : ''}',
            });
          }
        }
      }
    }
    if (on) {
      final now = DateTime.now();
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
