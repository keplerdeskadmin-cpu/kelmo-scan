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
            title: Text(['Chakkar plan', 'Card Planner', 'Kharche', 'Mere cards'][_tab], style: const TextStyle(fontWeight: FontWeight.w700)),
            actions: [
              IconButton(tooltip: 'Yaad dahani & backup', icon: const Icon(Icons.settings_outlined),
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
                      onPressed: () => addSpend(context), icon: const Icon(Icons.add), label: const Text('Kharcha likhein')),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: (i) => setState(() => _tab = i),
            destinations: const [
              NavigationDestination(icon: Icon(Icons.sync_alt), selectedIcon: Icon(Icons.sync_alt), label: 'Chakkar'),
              NavigationDestination(icon: Icon(Icons.dashboard_outlined), selectedIcon: Icon(Icons.dashboard), label: 'Aaj'),
              NavigationDestination(icon: Icon(Icons.receipt_long_outlined), selectedIcon: Icon(Icons.receipt_long), label: 'Kharche'),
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
            const Text('Pehle apne cards daalein', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            const Text('Bas 2 tareekhen chahiye: bill kis din aata hai, aur kis din tak bharna hai.',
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
          const Text('Aaj yeh card chalayein', style: TextStyle(color: Color(0xFFC8D1E6))),
          Row(children: [
            Container(width: 14, height: 14, decoration: BoxDecoration(color: best.col, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2))),
            const SizedBox(width: 8),
            Expanded(child: Text(best.name, style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800))),
          ]),
          const SizedBox(height: 4),
          Text('Payment ke liye ${p.freeDays(best, today)} din milenge', style: const TextStyle(color: gold, fontSize: 20, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text('Aaj ka kharcha ${fmt(cy.stmt)} ke bill mein aayega, ${fmtY(cy.due)} tak dena hai.', style: const TextStyle(color: Color(0xFFE2E7F2))),
          if (next.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text('Agla bill: ${next.first.$1.name} — ${fmt(next.first.$2.due)} tak '
                '(${next.first.$2.left == 0 ? 'aaj aakhri din' : '${next.first.$2.left} din baqi'})',
                style: TextStyle(color: next.first.$2.left <= 3 ? const Color(0xFFFF8A80) : Colors.white, fontWeight: FontWeight.w600)),
          ],
        ]),
      ),
      const SizedBox(height: 14),
      box(pad: const EdgeInsets.fromLTRB(12, 14, 12, 10), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Agle 7 haftay', style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        Timeline(plan: p, today: today),
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 6, children: [
          for (final c in p.cards)
            Chip(
              avatar: CircleAvatar(backgroundColor: c.col, radius: 6),
              label: Text('${c.name}: ${p.freeDays(c, today)} din'),
              visualDensity: VisualDensity.compact,
            ),
        ]),
      ])),
      const SizedBox(height: 18),
      const Text('Bills', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
      const SizedBox(height: 8),
      for (final b in bills) Padding(padding: const EdgeInsets.only(bottom: 12), child: BillCard(card: b.$1, bill: b.$2)),
      const SizedBox(height: 6),
      const Text('Is bill ka kharcha', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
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
      Text('${fmt(cy.from)} se ${fmt(cy.stmt)} tak · ${fmt(cy.due)} tak dena', style: const TextStyle(color: muted)),
      const SizedBox(height: 4),
      Text(pkr(used), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
      if (c.limit > 0) ...[
        const SizedBox(height: 6),
        ClipRRect(borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(value: pct, minHeight: 10, backgroundColor: const Color(0xFFE6E8EC), color: pct > .7 ? red : c.col)),
        const SizedBox(height: 4),
        Text('Limit ${pkr(c.limit)} mein se ${(pct * 100).round()}% istemal', style: const TextStyle(color: muted, fontSize: 13)),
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
        TextField(controller: a, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Bill ki raqam (Rs)')),
        const SizedBox(height: 10),
        TextField(controller: m, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Kam az kam raqam (Rs, zaroori nahi)')),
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
        ? const Text('Bhar diya ✓', style: TextStyle(color: green, fontWeight: FontWeight.w700))
        : b.left < 0
            ? Text('Tareekh guzar gayi — ${-b.left} din upar', style: const TextStyle(color: red, fontWeight: FontWeight.w700))
            : Text(b.left == 0 ? 'Aaj aakhri din!' : '${b.left} din baqi',
                style: TextStyle(color: b.left <= 3 ? red : navy, fontWeight: FontWeight.w700));
    return box(top: card.col, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Text(card.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17))),
        if (card.last.isNotEmpty) Text('•••• ${card.last}', style: const TextStyle(color: muted)),
      ]),
      Text('${b.upcoming ? 'Agla bill' : 'Bill'} ${fmt(b.stmt)} · ${fmtY(b.due)} tak bharna', style: const TextStyle(color: muted)),
      const SizedBox(height: 6),
      Text(pkr(b.amount), style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
      Text(b.estimated ? 'Aap ke likhe kharchon ka andaza — asal raqam "Raqam" daba kar likhein' : 'Bill ki raqam${b.min != null ? ' · kam az kam ${pkr(b.min!)}' : ''}',
          style: const TextStyle(color: muted, fontSize: 13)),
      const SizedBox(height: 6),
      status,
      const SizedBox(height: 10),
      Row(children: [
        OutlinedButton.icon(onPressed: () => _amounts(context), icon: const Icon(Icons.edit, size: 18), label: const Text('Raqam')),
        const SizedBox(width: 8),
        b.paid
            ? OutlinedButton(onPressed: () => Plan.i.setBill(b.key, {'paid': false, 'paidOn': null}), child: const Text('Abhi nahi bhara'))
            : FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: green),
                onPressed: () => Plan.i.setBill(b.key, {'paid': true, 'paidOn': iso(DateTime.now())}),
                icon: const Icon(Icons.check), label: const Text('Bill bhar diya')),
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
          const Text('Kharcha likhein', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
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
          TextField(controller: amt, autofocus: true, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Raqam (Rs)')),
          const SizedBox(height: 10),
          TextField(controller: note, decoration: const InputDecoration(labelText: 'Kis cheez ka (jaise Airblue ticket)')),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            icon: const Icon(Icons.event), label: Text('Tareekh: ${fmtY(date)}'),
            onPressed: () async {
              final d = await showDatePicker(context: ctx, initialDate: date, firstDate: DateTime(2020), lastDate: DateTime(2100));
              if (d != null) set(() => date = d);
            },
          ),
          const SizedBox(height: 8),
          Text('Yeh ${fmt(p.cycleOf(c, date).stmt)} ke bill mein aayega — ${fmtY(p.cycleOf(c, date).due)} tak dena',
              style: const TextStyle(color: muted)),
          const SizedBox(height: 14),
          FilledButton(style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)), onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Save karein')),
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
          child: Text('Abhi koi kharcha nahi.\n"Kharcha likhein" dabayein — app batayegi kis bill mein aayega.', textAlign: TextAlign.center, style: TextStyle(color: muted))));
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
            subtitle: Text('${fmtY(fromIso(s.date))} · ${c?.name ?? ''}${cy != null ? ' · ${fmt(cy.due)} tak dena' : ''}'),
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
    if (_step == 0 && _name.text.trim().isEmpty) { setState(() => _err = 'Card ka naam likhein'); return; }
    if (_step == 1 && _bill == null) { setState(() => _err = 'Bill ka din chunein'); return; }
    if (_step == 2 && _due == null) { setState(() => _err = 'Payment ki aakhri tareekh chunein'); return; }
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
        const Text('Misaal', style: TextStyle(fontWeight: FontWeight.w800, color: navy)),
        const SizedBox(height: 6),
        Text('• ${fmt(bill)} ko card chalaya → ${fmt(cyA.due)} tak dena (${days(bill, cyA.due)} din)'),
        Text('• ${fmt(dayAfter)} ko card chalaya → ${fmt(cyB.due)} tak dena (${days(dayAfter, cyB.due)} din) ✓',
            style: const TextStyle(fontWeight: FontWeight.w700, color: green)),
        const SizedBox(height: 4),
        const Text('Bill aane ke agle din card chalana sab se faidemand hai.', style: TextStyle(color: muted, fontSize: 13)),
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
        _q('Card ka naam?', 'Jo naam aap ko yaad rahe, jaise "Alfalah Visa" ya "Meezan".'),
        TextField(controller: _name, autofocus: widget.card == null, textCapitalization: TextCapitalization.words,
            style: const TextStyle(fontSize: 18), decoration: const InputDecoration(hintText: 'Card ka naam')),
        const SizedBox(height: 18),
        const Text('Rang chunein', style: TextStyle(fontWeight: FontWeight.w700)),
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
        _q('Bill har mahine kis tareekh ko aata hai?',
            'Bank ki statement par "Statement Date" likha hota hai. Sirf din chunein, jaise 12.'),
        DayGrid(value: _bill, color: _col, onPick: (d) => setState(() => _bill = d)),
      ]),
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _q('Bill kis tareekh tak bharna hota hai?',
            'Statement par "Payment Due Date" likha hota hai. Sirf din chunein, jaise 30.'),
        DayGrid(value: _due, color: _col, onPick: (d) => setState(() => _due = d)),
        _example(),
      ]),
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _q('Aakhri baatein (zaroori nahi)', 'Chahein to khaali chhor dein.'),
        TextField(controller: _limit, keyboardType: TextInputType.number, style: const TextStyle(fontSize: 18),
            decoration: const InputDecoration(labelText: 'Card ki limit (Rs)', hintText: 'jaise 180000')),
        const SizedBox(height: 12),
        TextField(controller: _last, keyboardType: TextInputType.number, maxLength: 4, style: const TextStyle(fontSize: 18),
            decoration: const InputDecoration(labelText: 'Card ke aakhri 4 number', hintText: 'jaise 7721')),
        _example(),
      ]),
    ];
    return Scaffold(
      appBar: AppBar(title: Text(widget.card == null ? 'Naya card' : 'Card badlein')),
      body: SafeArea(
        child: Column(children: [
          LinearProgressIndicator(value: (_step + 1) / 4, color: _col, backgroundColor: const Color(0xFFE3E7EE), minHeight: 5),
          Expanded(child: ListView(padding: const EdgeInsets.all(20), children: [
            Text('Qadam ${_step + 1} / 4', style: const TextStyle(color: muted, fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            pages[_step],
            if (_err != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_err!, style: const TextStyle(color: red, fontSize: 15))),
          ])),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Row(children: [
              if (_step > 0)
                Expanded(child: OutlinedButton(style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                    onPressed: () => setState(() { _step--; _err = null; }), child: const Text('Peeche'))),
              if (_step > 0) const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52), backgroundColor: _col),
                  onPressed: _next,
                  child: Text(_step < 3 ? 'Aage' : 'Save karein', style: const TextStyle(fontSize: 17)),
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
                      title: Text('${c.name} hata dein?'), content: const Text('Is ke kharche bhi hat jayenge.'),
                      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
                        TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Remove'))],
                    ));
                    if (ok == true) { p.cards.removeWhere((x) => x.id == c.id); p.spends.removeWhere((x) => x.card == c.id); p.save(); }
                  },
                  itemBuilder: (_) => const [PopupMenuItem(value: 'edit', child: Text('Badlein')), PopupMenuItem(value: 'rm', child: Text('Hata dein'))],
                ),
              ]),
              const Spacer(),
              Text('••••  ••••  ••••  ${c.last.isEmpty ? '••••' : c.last}', style: const TextStyle(color: Colors.white, fontSize: 18, letterSpacing: 2)),
              const SizedBox(height: 10),
              Text('Bill har mahine ${c.stmt} ko · ${c.due} tak bharna${c.limit > 0 ? ' · limit ${pkr(c.limit)}' : ''}', style: const TextStyle(color: Colors.white70)),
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
          appBar: AppBar(title: const Text('Yaad dahani & backup')),
          body: ListView(padding: const EdgeInsets.all(14), children: [
            box(pad: EdgeInsets.zero, child: SwitchListTile(
              title: const Text('Bill ki yaad dahani', style: TextStyle(fontWeight: FontWeight.w600)),
              subtitle: const Text('Aakhri tareekh se 3 din pehle aur aakhri din, subah 10 baje'),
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
              const Text('Copy kar ke WhatsApp par khud ko bhej dein. Naye phone mein yahan paste kar ke wapas la sakte hain.', style: TextStyle(color: muted)),
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: jsonEncode(Plan.i.toJson())));
                  _toast('Backup copied');
                },
                icon: const Icon(Icons.copy), label: const Text('Backup copy karein'),
              ),
              const SizedBox(height: 16),
              TextField(controller: _paste, maxLines: 4, decoration: const InputDecoration(labelText: 'Backup yahan paste karein')),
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
                icon: const Icon(Icons.restore), label: const Text('Wapas layein'),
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
          const Text('Chakkar plan banayein', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 14),
          const Text('1. Pehla kharcha kis card se kiya?', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Wrap(spacing: 8, children: [
            for (final k in p.cards)
              ChoiceChip(label: Text(k.name), selected: k.id == start, avatar: CircleAvatar(backgroundColor: k.col, radius: 6),
                  onSelected: (_) => set(() => start = k.id)),
          ]),
          const SizedBox(height: 14),
          const Text('2. Kitni raqam?', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          TextField(controller: amt, keyboardType: TextInputType.number, style: const TextStyle(fontSize: 18),
              decoration: const InputDecoration(hintText: 'jaise 180000', prefixText: 'Rs ')),
          const SizedBox(height: 14),
          const Text('3. Kis tareekh ko?', style: TextStyle(fontWeight: FontWeight.w700)),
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
              child: const Text('Plan banayein', style: TextStyle(fontSize: 17))),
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
          'Chakkar ke liye dono cards chahiye.\n"Cards" mein ja kar Alfalah aur UBL dono add karein — har card ki bill tareekh aur aakhri tareekh ke saath.',
          textAlign: TextAlign.center, style: TextStyle(color: muted, fontSize: 16))));
    }
    if (p.rotation == null) {
      return ListView(padding: const EdgeInsets.all(20), children: [
        const Icon(Icons.sync_alt, size: 60, color: navy),
        const SizedBox(height: 10),
        const Text('Ek card ka bill doosre card se', textAlign: TextAlign.center, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        const Text('Pehle card se kharcha karein. Us ki aakhri tareekh par doosre card se bill bharein. '
            'Phir doosre card ki aakhri tareekh par pehle card se. App har baar ki tareekh aur raqam batayegi aur yaad dilayegi.',
            textAlign: TextAlign.center, style: TextStyle(color: muted, fontSize: 15)),
        const SizedBox(height: 20),
        FilledButton.icon(style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            onPressed: () => _setup(context), icon: const Icon(Icons.add), label: const Text('Plan banayein', style: TextStyle(fontSize: 17))),
      ]);
    }
    final steps = p.steps();
    final next = steps.where((s) => !s.first && !p.isDone(s)).cast<Step?>().firstWhere((_) => true, orElse: () => null);
    return ListView(padding: const EdgeInsets.fromLTRB(14, 14, 14, 30), children: [
      if (next != null)
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(color: navy, borderRadius: BorderRadius.circular(18)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(days(today, next.date) == 0 ? 'AAJ karna hai' : days(today, next.date) < 0 ? 'Tareekh guzar gayi!' : '${days(today, next.date)} din baad',
                style: TextStyle(color: days(today, next.date) <= 1 ? const Color(0xFFFF8A80) : gold, fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: 4),
            Text(fmtY(next.date), style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text('${next.payer.name} card se ${next.paid!.name} ka bill bharein', style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w600)),
            Text(pkr(next.amount), style: const TextStyle(color: gold, fontSize: 22, fontWeight: FontWeight.w800)),
          ]),
        ),
      const SizedBox(height: 16),
      const Text('Poora chakkar', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
      const SizedBox(height: 8),
      for (final st in steps) _step(context, p, st, today),
      const SizedBox(height: 8),
      Row(children: [
        Expanded(child: OutlinedButton.icon(onPressed: () => _setup(context), icon: const Icon(Icons.edit), label: const Text('Plan badlein'))),
        const SizedBox(width: 10),
        Expanded(child: OutlinedButton.icon(
          onPressed: () async {
            final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
              title: const Text('Chakkar plan hata dein?'),
              actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Nahi')),
                TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Hata dein'))],
            ));
            if (ok == true) { p.rotation = null; p.save(); }
          },
          icon: const Icon(Icons.delete_outline), label: const Text('Hata dein'))),
      ]),
      const SizedBox(height: 14),
      const Text('Note: card se card ka bill bharne par kuch banks fee ya markup lete hain, aur qarz khatam nahi hota balke aage chalta hai. '
          'Pehli dafa apne bank se charges pooch lein.', style: TextStyle(color: muted, fontSize: 13)),
    ]);
  }

  Widget _step(BuildContext context, Plan p, Step st, DateTime today) {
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
            Text(st.first ? '${st.payer.name} card se kharcha' : '${st.payer.name} se ${st.paid!.name} ka bill bharein',
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
            Text(pkr(st.amount), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
            Text('${st.payer.name} ka yeh kharcha ${fmt(p.cycleOf(st.payer, st.date).stmt)} ke bill mein · ${fmtY(st.nextDue)} tak dena '
                '(${days(st.date, st.nextDue)} din)', style: const TextStyle(color: muted, fontSize: 13)),
            if (short) Text('${st.payer.name} ki limit ${pkr(st.payer.limit)} hai — itni raqam nahi chalegi', style: const TextStyle(color: red, fontSize: 13)),
          ]),
        ),
        if (!st.first)
          Column(children: [
            Checkbox(value: done, activeColor: green, onChanged: (_) => p.toggleDone(st)),
            Text(done ? 'Ho gaya' : '', style: const TextStyle(color: green, fontSize: 11)),
          ]),
      ])),
    );
  }
}
