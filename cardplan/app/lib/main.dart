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
      if (Plan.i.cards.length < 2 && mounted) _tab = 3;
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: Plan.i,
        builder: (context, _) => Scaffold(
          appBar: AppBar(
            title: Text(['Card rotation', 'Card Planner', 'Spends', 'My cards'][_tab], style: const TextStyle(fontWeight: FontWeight.w700)),
            actions: [
              IconButton(tooltip: 'Reminders & backup', icon: const Icon(Icons.settings_outlined),
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsPage()))),
            ],
          ),
          body: [const ChakkarPage(), const Dashboard(), const SpendsPage(), const CardsPage()][_tab],
          floatingActionButton: _tab == 0
              ? null
              : _tab == 3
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
              NavigationDestination(icon: Icon(Icons.sync_alt), selectedIcon: Icon(Icons.sync_alt), label: 'Rotation'),
              NavigationDestination(icon: Icon(Icons.dashboard_outlined), selectedIcon: Icon(Icons.dashboard), label: 'Today'),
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
            const Text('You only need 2 dates for each card: the day the bill comes, and the last day to pay.',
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
          const Text('Use this card today', style: TextStyle(color: Color(0xFFC8D1E6))),
          Row(children: [
            Container(width: 14, height: 14, decoration: BoxDecoration(color: best.col, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2))),
            const SizedBox(width: 8),
            Expanded(child: Text(best.name, style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800))),
          ]),
          const SizedBox(height: 4),
          Text('${p.freeDays(best, today)} days until you must pay', style: const TextStyle(color: gold, fontSize: 20, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text('A spend today goes on the ${fmt(cy.stmt)} bill. Pay by ${fmtY(cy.due)}.', style: const TextStyle(color: Color(0xFFE2E7F2))),
          if (next.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text('Next bill: ${next.first.$1.name} — pay by ${fmt(next.first.$2.due)} '
                '(${next.first.$2.left == 0 ? 'last day today' : '${next.first.$2.left} days left'})',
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
      const Text('Bills to pay', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
      const SizedBox(height: 8),
      for (final b in bills) Padding(padding: const EdgeInsets.only(bottom: 12), child: BillCard(card: b.$1, bill: b.$2)),
      const SizedBox(height: 6),
      const Text('Spent this bill', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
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
      Text('${fmt(cy.from)} – ${fmt(cy.stmt)} · pay by ${fmt(cy.due)}', style: const TextStyle(color: muted)),
      const SizedBox(height: 4),
      Text(pkr(used), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
      if (c.limit > 0) ...[
        const SizedBox(height: 6),
        ClipRRect(borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(value: pct, minHeight: 10, backgroundColor: const Color(0xFFE6E8EC), color: pct > .7 ? red : c.col)),
        const SizedBox(height: 4),
        Text('${(pct * 100).round()}% of ${pkr(c.limit)} limit used', style: const TextStyle(color: muted, fontSize: 13)),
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
        TextField(controller: a, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Bill amount (Rs)')),
        const SizedBox(height: 10),
        TextField(controller: m, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Minimum to pay (Rs, optional)')),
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
            ? Text('Late by ${-b.left} days', style: const TextStyle(color: red, fontWeight: FontWeight.w700))
            : Text(b.left == 0 ? 'Last day today!' : '${b.left} days left',
                style: TextStyle(color: b.left <= 3 ? red : navy, fontWeight: FontWeight.w700));
    return box(top: card.col, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Text(card.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17))),
        if (card.last.isNotEmpty) Text('•••• ${card.last}', style: const TextStyle(color: muted)),
      ]),
      Text('${b.upcoming ? 'Next bill' : 'Bill'} of ${fmt(b.stmt)} · pay by ${fmtY(b.due)}', style: const TextStyle(color: muted)),
      const SizedBox(height: 6),
      Text(pkr(b.amount), style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
      Text(b.estimated ? 'Guess from your spends — tap "Amount" to type the real bill' : 'Bill amount${b.min != null ? ' · minimum ${pkr(b.min!)}' : ''}',
          style: const TextStyle(color: muted, fontSize: 13)),
      const SizedBox(height: 6),
      status,
      const SizedBox(height: 10),
      Row(children: [
        OutlinedButton.icon(onPressed: () => _amounts(context), icon: const Icon(Icons.edit, size: 18), label: const Text('Amount')),
        const SizedBox(width: 8),
        b.paid
            ? OutlinedButton(onPressed: () => Plan.i.setBill(b.key, {'paid': false, 'paidOn': null}), child: const Text('Not paid'))
            : FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: green),
                onPressed: () => Plan.i.setBill(b.key, {'paid': true, 'paidOn': iso(DateTime.now())}),
                icon: const Icon(Icons.check), label: const Text('Paid')),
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
          TextField(controller: note, decoration: const InputDecoration(labelText: 'For what (e.g. Airblue ticket)')),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            icon: const Icon(Icons.event), label: Text('Date: ${fmtY(date)}'),
            onPressed: () async {
              final d = await showDatePicker(context: ctx, initialDate: date, firstDate: DateTime(2020), lastDate: DateTime(2100));
              if (d != null) set(() => date = d);
            },
          ),
          const SizedBox(height: 8),
          Text('Goes on the ${fmt(p.cycleOf(c, date).stmt)} bill — pay by ${fmtY(p.cycleOf(c, date).due)}',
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
          child: Text('No spends yet.\nTap "Add spend" — the app shows which bill it goes on.', textAlign: TextAlign.center, style: TextStyle(color: muted))));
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

// ───────── Cards: add / edit as easy steps
Future<void> editCard(BuildContext context, CardInfo? c) =>
    Navigator.push(context, MaterialPageRoute(builder: (_) => CardWizard(card: c)));

/// 1..31 buttons, like a calendar month.
class DayGrid extends StatelessWidget {
  const DayGrid({super.key, required this.value, required this.onPick, required this.color});
  final int? value;
  final ValueChanged<int> onPick;
  final Color color;
  @override
  Widget build(BuildContext context) => GridView.count(
        crossAxisCount: 7, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 6, crossAxisSpacing: 6,
        children: [
          for (var d = 1; d <= 31; d++)
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => onPick(d),
              child: Container(
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: value == d ? color : Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: value == d ? color : const Color(0xFFD5DAE3)),
                ),
                child: Text('$d', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: value == d ? Colors.white : navy)),
              ),
            ),
        ],
      );
}

class CardWizard extends StatefulWidget {
  const CardWizard({super.key, this.card});
  final CardInfo? card;
  @override
  State<CardWizard> createState() => _CardWizardState();
}

class _CardWizardState extends State<CardWizard> {
  int _step = 0;
  late final _name = TextEditingController(text: widget.card?.name ?? '');
  late final _last = TextEditingController(text: widget.card?.last ?? '');
  late final _limit = TextEditingController(text: (widget.card?.limit ?? 0) > 0 ? widget.card!.limit.round().toString() : '');
  late int? _bill = widget.card?.stmt, _due = widget.card?.due;
  late String _color = widget.card?.color ?? (Plan.i.cards.isEmpty ? 'blue' : 'red');
  String? _err;

  Color get _col => cardColors[_color]!;

  CardInfo get _draft => CardInfo(
      id: widget.card?.id ?? Plan.i.newId(), name: _name.text.trim(), last: _last.text.replaceAll(RegExp(r'\D'), ''),
      limit: double.tryParse(_limit.text.replaceAll(RegExp(r'[^\d.]'), '')) ?? 0, stmt: _bill ?? 1, due: _due ?? 1, color: _color);

  void _next() {
    setState(() => _err = null);
    if (_step == 0 && _name.text.trim().isEmpty) { setState(() => _err = 'Type the card name'); return; }
    if (_step == 1 && _bill == null) { setState(() => _err = 'Tap the day your bill comes'); return; }
    if (_step == 2 && _due == null) { setState(() => _err = 'Tap the last day to pay'); return; }
    if (_step < 3) { setState(() => _step++); return; }
    final p = Plan.i, v = _draft;
    final i = p.cards.indexWhere((x) => x.id == v.id);
    if (i >= 0) { p.cards[i] = v; } else { p.cards.add(v); }
    p.save();
    Navigator.pop(context);
  }

  /// "If you use the card on 13 Dec, you pay by 30 Jan" — live example.
  Widget _example() {
    if (_bill == null || _due == null) return const SizedBox();
    final p = Plan.i, c = _draft, today = d0(DateTime.now());
    final bill = p.stmtOnOrAfter(c, today);
    final dayAfter = bill.add(const Duration(days: 1));
    final cyA = p.cycleOf(c, bill), cyB = p.cycleOf(c, dayAfter);
    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: const Color(0xFFEFF5FF), borderRadius: BorderRadius.circular(14)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Example', style: TextStyle(fontWeight: FontWeight.w800, color: navy)),
        const SizedBox(height: 6),
        Text('• Use the card on ${fmt(bill)} → pay by ${fmt(cyA.due)} (${days(bill, cyA.due)} days)'),
        Text('• Use the card on ${fmt(dayAfter)} → pay by ${fmt(cyB.due)} (${days(dayAfter, cyB.due)} days) ✓',
            style: const TextStyle(fontWeight: FontWeight.w700, color: green)),
        const SizedBox(height: 4),
        const Text('Using the card the day after the bill comes gives you the most time.', style: TextStyle(color: muted, fontSize: 13)),
      ]),
    );
  }

  Widget _q(String title, String help) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: navy)),
        const SizedBox(height: 6),
        Text(help, style: const TextStyle(color: muted, fontSize: 15)),
        const SizedBox(height: 16),
      ]);

  @override
  Widget build(BuildContext context) {
    final pages = [
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _q('Card name?', 'Any name you will remember, like "Alfalah" or "UBL".'),
        TextField(controller: _name, autofocus: widget.card == null, textCapitalization: TextCapitalization.words,
            style: const TextStyle(fontSize: 18), decoration: const InputDecoration(hintText: 'Card name')),
        const SizedBox(height: 18),
        const Text('Pick a colour', style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Wrap(spacing: 12, children: [
          for (final e in cardColors.entries)
            GestureDetector(
              onTap: () => setState(() => _color = e.key),
              child: Container(width: 44, height: 44, decoration: BoxDecoration(color: e.value, shape: BoxShape.circle,
                  border: Border.all(color: _color == e.key ? Colors.black : Colors.transparent, width: 3)),
                  child: _color == e.key ? const Icon(Icons.check, color: Colors.white) : null),
            ),
        ]),
      ]),
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _q('Which day does the bill come every month?',
            'On your bank statement it is called "Statement Date". Tap only the day, e.g. 9.'),
        DayGrid(value: _bill, color: _col, onPick: (d) => setState(() => _bill = d)),
      ]),
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _q('Last day to pay the bill?',
            'On your statement it is called "Payment Due Date". Tap only the day, e.g. 30.'),
        DayGrid(value: _due, color: _col, onPick: (d) => setState(() => _due = d)),
        _example(),
      ]),
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _q('Last details (optional)', 'You can leave these empty.'),
        TextField(controller: _limit, keyboardType: TextInputType.number, style: const TextStyle(fontSize: 18),
            decoration: const InputDecoration(labelText: 'Card limit (Rs)', hintText: 'e.g. 180000')),
        const SizedBox(height: 12),
        TextField(controller: _last, keyboardType: TextInputType.number, maxLength: 4, style: const TextStyle(fontSize: 18),
            decoration: const InputDecoration(labelText: 'Last 4 digits of the card', hintText: 'e.g. 7721')),
        _example(),
      ]),
    ];
    return Scaffold(
      appBar: AppBar(title: Text(widget.card == null ? 'New card' : 'Edit card')),
      body: SafeArea(
        child: Column(children: [
          LinearProgressIndicator(value: (_step + 1) / 4, color: _col, backgroundColor: const Color(0xFFE3E7EE), minHeight: 5),
          Expanded(child: ListView(padding: const EdgeInsets.all(20), children: [
            Text('RotStep ${_step + 1} of 4', style: const TextStyle(color: muted, fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            pages[_step],
            if (_err != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_err!, style: const TextStyle(color: red, fontSize: 15))),
          ])),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Row(children: [
              if (_step > 0)
                Expanded(child: OutlinedButton(style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                    onPressed: () => setState(() { _step--; _err = null; }), child: const Text('Back'))),
              if (_step > 0) const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52), backgroundColor: _col),
                  onPressed: _next,
                  child: Text(_step < 3 ? 'Next' : 'Save', style: const TextStyle(fontSize: 17)),
                ),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

class CardsPage extends StatelessWidget {
  const CardsPage({super.key});
  @override
  Widget build(BuildContext context) {
    final p = Plan.i;
    return ListView(padding: const EdgeInsets.fromLTRB(14, 14, 14, 100), children: [
      if (p.cards.isEmpty)
        const Padding(padding: EdgeInsets.all(20),
            child: Text('No cards yet. Tap "Add card" — just 4 easy questions.', textAlign: TextAlign.center, style: TextStyle(color: muted))),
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
              Text('Bill comes on ${c.stmt} · pay by ${c.due}${c.limit > 0 ? ' · limit ${pkr(c.limit)}' : ''}', style: const TextStyle(color: Colors.white70)),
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
              subtitle: const Text('3 days before the last date, and on the last date, at 10 AM'),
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
              const Text('Copy it and send it to yourself on WhatsApp. Paste it here on a new phone to bring everything back.', style: TextStyle(color: muted)),
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: jsonEncode(Plan.i.toJson())));
                  _toast('Backup copied');
                },
                icon: const Icon(Icons.copy), label: const Text('Copy backup'),
              ),
              const SizedBox(height: 16),
              TextField(controller: _paste, maxLines: 4, decoration: const InputDecoration(labelText: 'Paste a backup here')),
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

// ───────── Chakkar: pay one card's bill with the other card, again and again
class ChakkarPage extends StatelessWidget {
  const ChakkarPage({super.key});

  Future<void> _setup(BuildContext context) async {
    final p = Plan.i;
    final r = p.rotation;
    var start = (r?['start'] as String?) ?? p.cards.first.id;
    if (p.card(start) == null) start = p.cards.first.id;
    var date = r == null ? d0(DateTime.now()) : fromIso('${r['date']}');
    final amt = TextEditingController(text: r == null ? (p.card(start)!.limit > 0 ? p.card(start)!.limit.round().toString() : '') : '${(r['amount'] as num).round()}');
    final ok = await showModalBottomSheet<bool>(
      context: context, isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) => Padding(
        padding: EdgeInsets.fromLTRB(18, 18, 18, MediaQuery.of(ctx).viewInsets.bottom + 18),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('Make a rotation plan', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 14),
          const Text('1. Which card did you use first?', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Wrap(spacing: 8, children: [
            for (final k in p.cards)
              ChoiceChip(label: Text(k.name), selected: k.id == start, avatar: CircleAvatar(backgroundColor: k.col, radius: 6),
                  onSelected: (_) => set(() => start = k.id)),
          ]),
          const SizedBox(height: 14),
          const Text('2. How much?', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          TextField(controller: amt, keyboardType: TextInputType.number, style: const TextStyle(fontSize: 18),
              decoration: const InputDecoration(hintText: 'e.g. 180000', prefixText: 'Rs ')),
          const SizedBox(height: 14),
          const Text('3. On which date?', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          OutlinedButton.icon(
            icon: const Icon(Icons.event), label: Text(fmtY(date), style: const TextStyle(fontSize: 16)),
            onPressed: () async {
              final d = await showDatePicker(context: ctx, initialDate: date, firstDate: DateTime(2020), lastDate: DateTime(2100));
              if (d != null) set(() => date = d);
            },
          ),
          const SizedBox(height: 18),
          FilledButton(style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)), onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Make plan', style: TextStyle(fontSize: 17))),
        ]),
      )),
    );
    final v = double.tryParse(amt.text.replaceAll(RegExp(r'[^\d.]'), ''));
    if (ok != true || v == null || v <= 0) return;
    p.rotation = {'start': start, 'amount': v, 'date': iso(date), 'done': <String>[]};
    p.save();
  }

  @override
  Widget build(BuildContext context) {
    final p = Plan.i, today = d0(DateTime.now());
    if (p.cards.length < 2) {
      return const Center(child: Padding(padding: EdgeInsets.all(28), child: Text(
          'Rotation needs both cards.\nGo to "Cards" and add Alfalah and UBL, each with its bill day and last day to pay.',
          textAlign: TextAlign.center, style: TextStyle(color: muted, fontSize: 16))));
    }
    if (p.rotation == null) {
      return ListView(padding: const EdgeInsets.all(20), children: [
        const Icon(Icons.sync_alt, size: 60, color: navy),
        const SizedBox(height: 10),
        const Text('Pay one card with the other', textAlign: TextAlign.center, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        const Text('Spend on the first card. On its last date to pay, pay it with the second card. '
            'On the second card\'s last date, pay it with the first card again. The app shows every date and amount and reminds you.',
            textAlign: TextAlign.center, style: TextStyle(color: muted, fontSize: 15)),
        const SizedBox(height: 20),
        FilledButton.icon(style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            onPressed: () => _setup(context), icon: const Icon(Icons.add), label: const Text('Make plan', style: TextStyle(fontSize: 17))),
      ]);
    }
    final steps = p.steps();
    final next = steps.where((s) => !s.first && !p.isDone(s)).cast<RotStep?>().firstWhere((_) => true, orElse: () => null);
    return ListView(padding: const EdgeInsets.fromLTRB(14, 14, 14, 30), children: [
      if (next != null)
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(color: navy, borderRadius: BorderRadius.circular(18)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(days(today, next.date) == 0 ? 'DO IT TODAY' : days(today, next.date) < 0 ? 'Date has passed!' : 'In ${days(today, next.date)} days',
                style: TextStyle(color: days(today, next.date) <= 1 ? const Color(0xFFFF8A80) : gold, fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: 4),
            Text(fmtY(next.date), style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text('Pay ${next.paid!.name} with the ${next.payer.name} card', style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w600)),
            Text(pkr(next.amount), style: const TextStyle(color: gold, fontSize: 22, fontWeight: FontWeight.w800)),
          ]),
        ),
      const SizedBox(height: 16),
      const Text('Full plan', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
      const SizedBox(height: 8),
      for (final st in steps) _step(context, p, st, today),
      const SizedBox(height: 8),
      Row(children: [
        Expanded(child: OutlinedButton.icon(onPressed: () => _setup(context), icon: const Icon(Icons.edit), label: const Text('Change plan'))),
        const SizedBox(width: 10),
        Expanded(child: OutlinedButton.icon(
          onPressed: () async {
            final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
              title: const Text('Delete the rotation plan?'),
              actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('No')),
                TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete'))],
            ));
            if (ok == true) { p.rotation = null; p.save(); }
          },
          icon: const Icon(Icons.delete_outline), label: const Text('Delete'))),
      ]),
      const SizedBox(height: 14),
      const Text('Note: some banks charge a fee or markup when a card bill is paid with another card, and the debt does not end — it moves forward. '
          'Ask your bank about charges first.', style: TextStyle(color: muted, fontSize: 13)),
    ]);
  }

  Widget _step(BuildContext context, Plan p, RotStep st, DateTime today) {
    final done = st.first || p.isDone(st);
    final short = st.amount > st.payer.limit && st.payer.limit > 0;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: box(top: st.payer.col, child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          width: 62,
          child: Column(children: [
            Text('${st.date.day}', style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, height: 1)),
            Text(fmtY(st.date).split(' ').sublist(1).join(' '), style: const TextStyle(color: muted, fontSize: 12)),
          ]),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(st.first ? 'Spend on ${st.payer.name}' : 'Pay ${st.paid!.name} with ${st.payer.name}',
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
            Text(pkr(st.amount), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
            Text('On the ${st.payer.name} bill of ${fmt(p.cycleOf(st.payer, st.date).stmt)} · pay by ${fmtY(st.nextDue)} '
                '(${days(st.date, st.nextDue)} days)', style: const TextStyle(color: muted, fontSize: 13)),
            if (short) Text('${st.payer.name} limit is ${pkr(st.payer.limit)} — not enough for this amount', style: const TextStyle(color: red, fontSize: 13)),
          ]),
        ),
        if (!st.first)
          Column(children: [
            Checkbox(value: done, activeColor: green, onChanged: (_) => p.toggleDone(st)),
            Text(done ? 'Done' : '', style: const TextStyle(color: green, fontSize: 11)),
          ]),
      ])),
    );
  }
}
