import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'plan.dart';
import 'timeline.dart';

const navy = Color(0xFF0F1E3D);
const gold = Color(0xFFE9B949);
const muted = Color(0xFF5B6170);
const red = Color(0xFFE6261F);
const green = Color(0xFF00A05A);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Plan.i.load();
  runApp(const App());
}

class App extends StatelessWidget {
  const App({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Card Planner',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(seedColor: navy, primary: navy),
          scaffoldBackgroundColor: const Color(0xFFF4F6F9),
          appBarTheme: const AppBarTheme(backgroundColor: navy, foregroundColor: Colors.white, elevation: 0),
          inputDecorationTheme: InputDecorationTheme(border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))),
          cardTheme: const CardThemeData(color: Colors.white, elevation: 0, margin: EdgeInsets.zero),
        ),
        home: const Home(),
      );
}

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (Plan.i.remindersOn) await Permission.notification.request();
      Plan.i.scheduleReminders();
      if (Plan.i.cards.isEmpty && mounted) _tab = 2;
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: Plan.i,
        builder: (context, _) => Scaffold(
          appBar: AppBar(
            title: Text(['Card Planner', 'Spends', 'My cards'][_tab], style: const TextStyle(fontWeight: FontWeight.w700)),
            actions: [
              IconButton(tooltip: 'Reminders & backup', icon: const Icon(Icons.settings_outlined),
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsPage()))),
            ],
          ),
          body: [const Dashboard(), const SpendsPage(), const CardsPage()][_tab],
          floatingActionButton: _tab == 2
              ? FloatingActionButton.extended(
                  backgroundColor: navy, foregroundColor: Colors.white,
                  onPressed: () => editCard(context, null), icon: const Icon(Icons.add_card), label: const Text('Add card'))
              : Plan.i.cards.isEmpty
                  ? null
                  : FloatingActionButton.extended(
                      backgroundColor: navy, foregroundColor: Colors.white,
                      onPressed: () => addSpend(context), icon: const Icon(Icons.add), label: const Text('Add spend')),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: (i) => setState(() => _tab = i),
            destinations: const [
              NavigationDestination(icon: Icon(Icons.dashboard_outlined), selectedIcon: Icon(Icons.dashboard), label: 'Plan'),
              NavigationDestination(icon: Icon(Icons.receipt_long_outlined), selectedIcon: Icon(Icons.receipt_long), label: 'Spends'),
              NavigationDestination(icon: Icon(Icons.credit_card_outlined), selectedIcon: Icon(Icons.credit_card), label: 'Cards'),
            ],
          ),
        ),
      );
}

Widget box({required Widget child, Color? top, EdgeInsets pad = const EdgeInsets.all(16)}) => Container(
      padding: pad,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE3E7EE)),
      ),
      foregroundDecoration: top == null
          ? null
          : BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border(top: BorderSide(color: top, width: 6))),
      child: child,
    );

// ───────── Plan (dashboard)
class Dashboard extends StatelessWidget {
  const Dashboard({super.key});
  @override
  Widget build(BuildContext context) {
    final p = Plan.i, today = d0(DateTime.now());
    if (p.cards.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.credit_card, size: 64, color: navy),
            const SizedBox(height: 12),
            const Text('Add your cards first', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            const Text('You need each card\'s statement date and payment due date — both are on your bank statement.',
                textAlign: TextAlign.center, style: TextStyle(color: muted)),
            const SizedBox(height: 16),
            FilledButton.icon(onPressed: () => editCard(context, null), icon: const Icon(Icons.add_card), label: const Text('Add card')),
          ]),
        ),
      );
    }
    final best = p.bestToday()!, cy = p.cycleOf(best, today);
    final bills = [for (final c in p.cards) (c, p.currentBill(c, today))];
    final next = bills.where((b) => !b.$2.paid && b.$2.left >= 0).toList()..sort((a, b) => a.$2.left.compareTo(b.$2.left));
    return ListView(padding: const EdgeInsets.fromLTRB(14, 14, 14, 100), children: [
      Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: navy, borderRadius: BorderRadius.circular(18)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Use today', style: TextStyle(color: Color(0xFFC8D1E6))),
          Row(children: [
            Container(width: 14, height: 14, decoration: BoxDecoration(color: best.col, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2))),
            const SizedBox(width: 8),
            Expanded(child: Text(best.name, style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800))),
          ]),
          const SizedBox(height: 4),
          Text('${p.freeDays(best, today)} days to pay', style: const TextStyle(color: gold, fontSize: 20, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text('A purchase today goes on the ${fmt(cy.stmt)} bill, due ${fmtY(cy.due)}.', style: const TextStyle(color: Color(0xFFE2E7F2))),
          if (next.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text('Next bill: ${next.first.$1.name} by ${fmt(next.first.$2.due)} '
                '(${next.first.$2.left == 0 ? 'today' : 'in ${next.first.$2.left} days'})',
                style: TextStyle(color: next.first.$2.left <= 3 ? const Color(0xFFFF8A80) : Colors.white, fontWeight: FontWeight.w600)),
          ],
        ]),
      ),
      const SizedBox(height: 14),
      box(pad: const EdgeInsets.fromLTRB(12, 14, 12, 10), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Next 7 weeks', style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        Timeline(plan: p, today: today),
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 6, children: [
          for (final c in p.cards)
            Chip(
              avatar: CircleAvatar(backgroundColor: c.col, radius: 6),
              label: Text('${c.name}: ${p.freeDays(c, today)} days'),
              visualDensity: VisualDensity.compact,
            ),
        ]),
      ])),
      const SizedBox(height: 18),
      const Text('Pay next', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
      const SizedBox(height: 8),
      for (final b in bills) Padding(padding: const EdgeInsets.only(bottom: 12), child: BillCard(card: b.$1, bill: b.$2)),
      const SizedBox(height: 6),
      const Text('This cycle', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
      const SizedBox(height: 8),
      for (final c in p.cards) Padding(padding: const EdgeInsets.only(bottom: 12), child: _usage(p, c, today)),
    ]);
  }

  Widget _usage(Plan p, CardInfo c, DateTime today) {
    final cy = p.cycleOf(c, today), used = p.spentIn(c, cy.from, cy.stmt);
    final pct = c.limit > 0 ? (used / c.limit).clamp(0.0, 1.0) : 0.0;
    return box(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [CircleAvatar(backgroundColor: c.col, radius: 6), const SizedBox(width: 8),
        Text(c.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16))]),
      Text('${fmt(cy.from)} – ${fmt(cy.stmt)} · bill due ${fmt(cy.due)}', style: const TextStyle(color: muted)),
      const SizedBox(height: 4),
      Text(pkr(used), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
      if (c.limit > 0) ...[
        const SizedBox(height: 6),
        ClipRRect(borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(value: pct, minHeight: 10, backgroundColor: const Color(0xFFE6E8EC), color: pct > .7 ? red : c.col)),
        const SizedBox(height: 4),
        Text('${(pct * 100).round()}% of ${pkr(c.limit)} limit', style: const TextStyle(color: muted, fontSize: 13)),
      ],
    ]));
  }
}

class BillCard extends StatelessWidget {
  const BillCard({super.key, required this.card, required this.bill});
  final CardInfo card;
  final Bill bill;

  Future<void> _amounts(BuildContext context) async {
    final a = TextEditingController(text: bill.estimated ? '' : bill.amount.round().toString());
    final m = TextEditingController(text: bill.min?.round().toString() ?? '');
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: Text('${card.name} — ${fmt(bill.stmt)} bill'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: a, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Statement amount (Rs)')),
        const SizedBox(height: 10),
        TextField(controller: m, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Minimum due (Rs, optional)')),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
      ],
    ));
    if (ok != true) return;
    double? n(String s) => s.trim().isEmpty ? null : double.tryParse(s.replaceAll(RegExp(r'[^\d.]'), ''));
    Plan.i.setBill(bill.key, {'amount': n(a.text), 'min': n(m.text)});
  }

  @override
  Widget build(BuildContext context) {
    final b = bill;
    final status = b.paid
        ? const Text('Paid ✓', style: TextStyle(color: green, fontWeight: FontWeight.w700))
        : b.left < 0
            ? Text('Overdue by ${-b.left} days', style: const TextStyle(color: red, fontWeight: FontWeight.w700))
            : Text(b.left == 0 ? 'Due TODAY' : 'Due in ${b.left} day${b.left == 1 ? '' : 's'}',
                style: TextStyle(color: b.left <= 3 ? red : navy, fontWeight: FontWeight.w700));
    return box(top: card.col, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Text(card.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17))),
        if (card.last.isNotEmpty) Text('•••• ${card.last}', style: const TextStyle(color: muted)),
      ]),
      Text('${b.upcoming ? 'Next bill' : 'Bill'} ${fmt(b.stmt)} · pay by ${fmtY(b.due)}', style: const TextStyle(color: muted)),
      const SizedBox(height: 6),
      Text(pkr(b.amount), style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
      Text(b.estimated ? 'Estimated from your spends — tap "Amount" to type the bill' : 'Bill amount${b.min != null ? ' · minimum ${pkr(b.min!)}' : ''}',
          style: const TextStyle(color: muted, fontSize: 13)),
      const SizedBox(height: 6),
      status,
      const SizedBox(height: 10),
      Row(children: [
        OutlinedButton.icon(onPressed: () => _amounts(context), icon: const Icon(Icons.edit, size: 18), label: const Text('Amount')),
        const SizedBox(width: 8),
        b.paid
            ? OutlinedButton(onPressed: () => Plan.i.setBill(b.key, {'paid': false, 'paidOn': null}), child: const Text('Mark unpaid'))
            : FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: green),
                onPressed: () => Plan.i.setBill(b.key, {'paid': true, 'paidOn': iso(DateTime.now())}),
                icon: const Icon(Icons.check), label: const Text('Mark paid')),
      ]),
    ]));
  }
}

// ───────── Spends
Future<void> addSpend(BuildContext context) async {
  final p = Plan.i;
  var card = p.bestToday()!.id;
  var date = d0(DateTime.now());
  final amt = TextEditingController(), note = TextEditingController();
  final ok = await showModalBottomSheet<bool>(
    context: context, isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
      final c = p.card(card)!;
      return Padding(
        padding: EdgeInsets.fromLTRB(18, 18, 18, MediaQuery.of(ctx).viewInsets.bottom + 18),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('Add spend', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          Wrap(spacing: 8, children: [
            for (final k in p.cards)
              ChoiceChip(
                label: Text(k.name), selected: k.id == card,
                avatar: CircleAvatar(backgroundColor: k.col, radius: 6),
                onSelected: (_) => set(() => card = k.id),
              ),
          ]),
          const SizedBox(height: 12),
          TextField(controller: amt, autofocus: true, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Amount (Rs)')),
          const SizedBox(height: 10),
          TextField(controller: note, decoration: const InputDecoration(labelText: 'For (e.g. Airblue tickets)')),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            icon: const Icon(Icons.event), label: Text('Date: ${fmtY(date)}'),
            onPressed: () async {
              final d = await showDatePicker(context: ctx, initialDate: date, firstDate: DateTime(2020), lastDate: DateTime(2100));
              if (d != null) set(() => date = d);
            },
          ),
          const SizedBox(height: 8),
          Text('This goes on the ${fmt(p.cycleOf(c, date).stmt)} bill — pay by ${fmtY(p.cycleOf(c, date).due)}',
              style: const TextStyle(color: muted)),
          const SizedBox(height: 14),
          FilledButton(style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)), onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Save')),
        ]),
      );
    }),
  );
  final v = double.tryParse(amt.text.replaceAll(RegExp(r'[^\d.]'), ''));
  if (ok != true || v == null || v <= 0) return;
  p.spends.add(Spend(id: p.newId(), card: card, amount: v, date: iso(date), note: note.text.trim()));
  p.save();
}

class SpendsPage extends StatelessWidget {
  const SpendsPage({super.key});
  @override
  Widget build(BuildContext context) {
    final p = Plan.i;
    final list = [...p.spends]..sort((a, b) => b.date.compareTo(a.date));
    if (list.isEmpty) {
      return const Center(child: Padding(padding: EdgeInsets.all(28),
          child: Text('No spends yet.\nTap "Add spend" — the app tells you which bill it goes on.', textAlign: TextAlign.center, style: TextStyle(color: muted))));
    }
    return ListView.separated(
      padding: const EdgeInsets.only(bottom: 100),
      itemCount: list.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (_, i) {
        final s = list[i], c = p.card(s.card);
        final cy = c == null ? null : p.cycleOf(c, fromIso(s.date));
        return Dismissible(
          key: ValueKey(s.id),
          direction: DismissDirection.endToStart,
          background: Container(color: red, alignment: Alignment.centerRight, padding: const EdgeInsets.only(right: 20),
              child: const Icon(Icons.delete, color: Colors.white)),
          onDismissed: (_) { p.spends.removeWhere((x) => x.id == s.id); p.save(); },
          child: ListTile(
            tileColor: Colors.white,
            leading: CircleAvatar(backgroundColor: (c?.col ?? muted).withAlpha(36), child: Icon(Icons.credit_card, color: c?.col ?? muted)),
            title: Text(s.note.isEmpty ? (c?.name ?? 'Card') : s.note, style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text('${fmtY(fromIso(s.date))} · ${c?.name ?? ''}${cy != null ? ' · pay by ${fmt(cy.due)}' : ''}'),
            trailing: Text(pkr(s.amount), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
          ),
        );
      },
    );
  }
}

// ───────── Cards
Future<void> editCard(BuildContext context, CardInfo? c) async {
  final name = TextEditingController(text: c?.name ?? ''), last = TextEditingController(text: c?.last ?? '');
  final limit = TextEditingController(text: c == null || c.limit == 0 ? '' : c.limit.round().toString());
  final stmt = TextEditingController(text: c?.stmt.toString() ?? ''), due = TextEditingController(text: c?.due.toString() ?? '');
  var color = c?.color ?? (Plan.i.cards.isEmpty ? 'blue' : 'red');
  String? err;
  final ok = await showModalBottomSheet<bool>(
    context: context, isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) => Padding(
      padding: EdgeInsets.fromLTRB(18, 18, 18, MediaQuery.of(ctx).viewInsets.bottom + 18),
      child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(c == null ? 'Add card' : 'Edit card', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
        const SizedBox(height: 12),
        TextField(controller: name, decoration: const InputDecoration(labelText: 'Card name', hintText: 'e.g. Meezan Visa')),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: TextField(controller: last, keyboardType: TextInputType.number, maxLength: 4,
              decoration: const InputDecoration(labelText: 'Last 4 digits', counterText: ''))),
          const SizedBox(width: 10),
          Expanded(child: TextField(controller: limit, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Limit (Rs)'))),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: TextField(controller: stmt, keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Bill date (day)', hintText: 'e.g. 12'))),
          const SizedBox(width: 10),
          Expanded(child: TextField(controller: due, keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Due date (day)', hintText: 'e.g. 30'))),
        ]),
        const SizedBox(height: 6),
        const Text('Bill date = the day your statement is made. Due date = last day to pay.', style: TextStyle(color: muted, fontSize: 13)),
        const SizedBox(height: 12),
        Wrap(spacing: 10, children: [
          for (final e in cardColors.entries)
            GestureDetector(
              onTap: () => set(() => color = e.key),
              child: Container(width: 36, height: 36, decoration: BoxDecoration(color: e.value, shape: BoxShape.circle,
                  border: Border.all(color: color == e.key ? Colors.black : Colors.transparent, width: 3))),
            ),
        ]),
        if (err != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(err!, style: const TextStyle(color: red))),
        const SizedBox(height: 14),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
          onPressed: () {
            final s = int.tryParse(stmt.text), d = int.tryParse(due.text);
            if (name.text.trim().isEmpty) { set(() => err = 'Type the card name'); return; }
            if (s == null || s < 1 || s > 31 || d == null || d < 1 || d > 31) { set(() => err = 'Bill date and due date must be days 1–31'); return; }
            Navigator.pop(ctx, true);
          },
          child: const Text('Save card'),
        ),
      ])),
    )),
  );
  if (ok != true) return;
  final p = Plan.i;
  final v = CardInfo(id: c?.id ?? p.newId(), name: name.text.trim(), last: last.text.replaceAll(RegExp(r'\D'), ''),
      limit: double.tryParse(limit.text.replaceAll(RegExp(r'[^\d.]'), '')) ?? 0, stmt: int.parse(stmt.text), due: int.parse(due.text), color: color);
  final i = p.cards.indexWhere((x) => x.id == v.id);
  if (i >= 0) { p.cards[i] = v; } else { p.cards.add(v); }
  p.save();
}

class CardsPage extends StatelessWidget {
  const CardsPage({super.key});
  @override
  Widget build(BuildContext context) {
    final p = Plan.i;
    return ListView(padding: const EdgeInsets.fromLTRB(14, 14, 14, 100), children: [
      if (p.cards.isEmpty)
        const Padding(padding: EdgeInsets.all(20),
            child: Text('No cards yet. Tap "Add card" and type the bill date and due date from your statement.', textAlign: TextAlign.center, style: TextStyle(color: muted))),
      for (final c in p.cards)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Container(
            height: 170,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              gradient: LinearGradient(colors: [c.col, Color.lerp(c.col, Colors.black, .45)!], begin: Alignment.topLeft, end: Alignment.bottomRight),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(c.name, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800))),
                PopupMenuButton<String>(
                  iconColor: Colors.white,
                  onSelected: (v) async {
                    if (v == 'edit') return editCard(context, c);
                    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
                      title: Text('Remove ${c.name}?'), content: const Text('Its spends are removed too.'),
                      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
                        TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Remove'))],
                    ));
                    if (ok == true) { p.cards.removeWhere((x) => x.id == c.id); p.spends.removeWhere((x) => x.card == c.id); p.save(); }
                  },
                  itemBuilder: (_) => const [PopupMenuItem(value: 'edit', child: Text('Edit')), PopupMenuItem(value: 'rm', child: Text('Remove'))],
                ),
              ]),
              const Spacer(),
              Text('••••  ••••  ••••  ${c.last.isEmpty ? '••••' : c.last}', style: const TextStyle(color: Colors.white, fontSize: 18, letterSpacing: 2)),
              const SizedBox(height: 10),
              Text('Bill on ${c.stmt} · due on ${c.due}${c.limit > 0 ? ' · limit ${pkr(c.limit)}' : ''}', style: const TextStyle(color: Colors.white70)),
            ]),
          ),
        ),
    ]);
  }
}

// ───────── Settings: reminders + backup
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final _paste = TextEditingController();
  void _toast(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: Plan.i,
        builder: (context, _) => Scaffold(
          appBar: AppBar(title: const Text('Reminders & backup')),
          body: ListView(padding: const EdgeInsets.all(14), children: [
            box(pad: EdgeInsets.zero, child: SwitchListTile(
              title: const Text('Bill reminders', style: TextStyle(fontWeight: FontWeight.w600)),
              subtitle: const Text('Notification 3 days before and on the due date, at 10 AM'),
              value: Plan.i.remindersOn,
              onChanged: (v) async {
                if (v) await Permission.notification.request();
                await Plan.i.setReminders(v);
              },
            )),
            const SizedBox(height: 16),
            box(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Text('Backup', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
              const SizedBox(height: 4),
              const Text('Copy, then send it to yourself on WhatsApp. Works with the web planner too.', style: TextStyle(color: muted)),
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: jsonEncode(Plan.i.toJson())));
                  _toast('Backup copied');
                },
                icon: const Icon(Icons.copy), label: const Text('Copy backup'),
              ),
              const SizedBox(height: 16),
              TextField(controller: _paste, maxLines: 4, decoration: const InputDecoration(labelText: 'Paste a backup here to restore')),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () {
                  try {
                    final j = jsonDecode(_paste.text.trim()) as Map<String, dynamic>;
                    if (j['cards'] is! List) throw const FormatException();
                    Plan.i.fromJson(j);
                    Plan.i.save();
                    _paste.clear();
                    _toast('Restored ${Plan.i.cards.length} card(s)');
                  } catch (_) {
                    _toast('That is not a valid backup');
                  }
                },
                icon: const Icon(Icons.restore), label: const Text('Restore'),
              ),
            ])),
          ]),
        ),
      );
}
