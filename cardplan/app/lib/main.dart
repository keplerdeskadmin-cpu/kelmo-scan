import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'plan.dart';

const navy = Color(0xFF0F1E3D);
const muted = Color(0xFF5B6170);
const red = Color(0xFFD62B1F);
const green = Color(0xFF0E9F5B);
const amber = Color(0xFFB7791F);
const bg = Color(0xFFF2F4F8);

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
          scaffoldBackgroundColor: bg,
          appBarTheme: const AppBarTheme(backgroundColor: navy, foregroundColor: Colors.white, elevation: 0),
          inputDecorationTheme: InputDecorationTheme(border: OutlineInputBorder(borderRadius: BorderRadius.circular(14))),
          filledButtonTheme: FilledButtonThemeData(
              style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(54),
                  textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)))),
        ),
        home: const Root(),
      );
}

class Root extends StatefulWidget {
  const Root({super.key});
  @override
  State<Root> createState() => _RootState();
}

class _RootState extends State<Root> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (Plan.i.remindersOn) await Permission.notification.request();
      Plan.i.scheduleReminders();
    });
  }

  @override
  Widget build(BuildContext context) =>
      AnimatedBuilder(animation: Plan.i, builder: (_, __) => Plan.i.cards.length < 2 ? SetupScreen() : Shell());
}

// ───────────────────────────── helpers

Widget box({required Widget child, Color color = Colors.white, EdgeInsets pad = const EdgeInsets.all(16), Color? border}) => Container(
    width: double.infinity,
    padding: pad,
    decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(18), border: border == null ? null : Border.all(color: border, width: 1.5)),
    child: child);

Widget label(String t) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
    child: Text(t, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: muted, letterSpacing: 1.1)));

String th(int d) {
  if (d >= 11 && d <= 13) return '${d}th';
  return '$d${switch (d % 10) { 1 => 'st', 2 => 'nd', 3 => 'rd', _ => 'th' }}';
}

String inDays(int n) => n == 0 ? 'TODAY' : n == 1 ? 'Tomorrow' : n < 0 ? '${-n} days late' : 'in $n days';

void go(BuildContext c, Widget w) => Navigator.push(c, MaterialPageRoute(builder: (_) => w));

// ───────────────────────────── first time setup

class SetupScreen extends StatelessWidget {
  const SetupScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final n = Plan.i.cards.length;
    return Scaffold(
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(22), children: [
          const SizedBox(height: 30),
          const Icon(Icons.credit_card, size: 70, color: navy),
          const SizedBox(height: 14),
          const Text('Card Planner', textAlign: TextAlign.center, style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: navy)),
          const SizedBox(height: 8),
          const Text('Track 2 credit cards: what you owe, what is free, and which bill to pay next.',
              textAlign: TextAlign.center, style: TextStyle(fontSize: 16, color: muted)),
          const SizedBox(height: 8),
          const Text('No card numbers or bank passwords. Everything stays on this phone.',
              textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: muted)),
          const SizedBox(height: 26),
          for (var i = 0; i < 2; i++) ...[
            box(
                child: Row(children: [
              CircleAvatar(
                  radius: 20,
                  backgroundColor: i < n ? green : navy,
                  child: i < n ? const Icon(Icons.check, color: Colors.white) : Text('${i + 1}', style: const TextStyle(color: Colors.white, fontSize: 18))),
              const SizedBox(width: 14),
              Expanded(
                  child: Text(i < n ? Plan.i.cards[i].name : 'Add card ${i + 1}',
                      style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: i < n ? green : navy))),
            ])),
            const SizedBox(height: 12),
          ],
          const SizedBox(height: 14),
          FilledButton.icon(
              onPressed: () => go(context, const AddCard()), icon: const Icon(Icons.add), label: Text(n == 0 ? 'Add my first card' : 'Add my second card')),
          const SizedBox(height: 12),
          TextButton.icon(onPressed: () => importDialog(context), icon: const Icon(Icons.restore), label: const Text('Restore from backup')),
        ]),
      ),
    );
  }
}

/// One question per page: bank, bill date, last pay date, limit + notes.
class AddCard extends StatefulWidget {
  const AddCard({super.key, this.edit});
  final CardInfo? edit;
  @override
  State<AddCard> createState() => _AddCardState();
}

class _AddCardState extends State<AddCard> {
  static const banks = ['Alfalah', 'UBL', 'HBL', 'Meezan', 'MCB', 'Bank Al Habib', 'Standard Chartered', 'Faysal'];
  int page = 0;
  String name = '';
  int? stmt, due;
  final limitC = TextEditingController();
  final otherC = TextEditingController();
  final notesC = TextEditingController();

  @override
  void initState() {
    super.initState();
    final e = widget.edit;
    if (e != null) {
      name = e.name;
      stmt = e.stmt;
      due = e.due;
      notesC.text = e.notes;
      if (e.limit > 0) limitC.text = e.limit.round().toString();
      if (!banks.contains(name)) otherC.text = name;
    }
  }

  bool get ok => switch (page) { 0 => name.trim().isNotEmpty, 1 => stmt != null, 2 => due != null, _ => (double.tryParse(limitC.text) ?? 0) > 0 };

  void next() {
    if (page < 3) return setState(() => page++);
    final c = widget.edit ?? CardInfo(id: Plan.i.newId(), name: '', stmt: 1, due: 1, color: Plan.i.cards.isEmpty ? 'red' : 'blue');
    c
      ..name = name.trim()
      ..stmt = stmt!
      ..due = due!
      ..notes = notesC.text.trim()
      ..limit = double.parse(limitC.text);
    if (widget.edit == null) Plan.i.cards.add(c);
    Plan.i.save();
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final taken = Plan.i.cards.where((c) => c.id != widget.edit?.id).map((c) => c.name).toSet();
    final q = ['Which bank card?', 'On which date does the bill come?', 'Last date to pay the bill?', 'Card limit'][page];
    final hint = [
      'Tap your bank.',
      'In your bank statement or SMS: "Statement date". Example: Alfalah = 9',
      'In the same statement: "Payment due date". Example: Alfalah = 30',
      'Total limit of this card in rupees.',
    ][page];
    Widget body = switch (page) {
      0 => Column(children: [
          Wrap(spacing: 10, runSpacing: 10, children: [
            for (final b in banks.where((b) => !taken.contains(b)))
              ChoiceChip(
                  label: Text(b, style: const TextStyle(fontSize: 17)),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                  selected: name == b,
                  onSelected: (_) => setState(() {
                        name = b;
                        otherC.clear();
                      })),
          ]),
          const SizedBox(height: 18),
          TextField(
              controller: otherC,
              style: const TextStyle(fontSize: 18),
              decoration: const InputDecoration(labelText: 'Other bank (type name)'),
              onChanged: (v) => setState(() => name = v)),
        ]),
      1 => DayPicker(value: stmt, onPick: (d) => setState(() => stmt = d)),
      2 => DayPicker(value: due, onPick: (d) => setState(() => due = d)),
      _ => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          TextField(
              controller: limitC,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700),
              decoration: const InputDecoration(prefixText: 'Rs  '),
              onChanged: (_) => setState(() {})),
          const SizedBox(height: 12),
          Wrap(spacing: 10, runSpacing: 10, children: [
            for (final v in [100000, 180000, 250000, 500000])
              ActionChip(label: Text(pkr(v), style: const TextStyle(fontSize: 16)), onPressed: () => setState(() => limitC.text = '$v')),
          ]),
          const SizedBox(height: 22),
          TextField(
              controller: notesC,
              maxLines: 2,
              style: const TextStyle(fontSize: 16),
              decoration: const InputDecoration(labelText: 'Notes (optional)', hintText: 'e.g. helpline number, annual fee month')),
        ]),
    };
    return Scaffold(
      appBar: AppBar(title: Text(widget.edit == null ? 'Add card' : 'Edit ${widget.edit!.name}')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        Row(children: [
          for (var i = 0; i < 4; i++)
            Expanded(
                child: Container(
                    height: 6,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    decoration: BoxDecoration(color: i <= page ? navy : Colors.black12, borderRadius: BorderRadius.circular(3)))),
        ]),
        const SizedBox(height: 22),
        Text(q, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: navy)),
        const SizedBox(height: 6),
        Text(hint, style: const TextStyle(fontSize: 15, color: muted)),
        const SizedBox(height: 20),
        body,
        if (page >= 2 && stmt != null && due != null) ...[
          const SizedBox(height: 20),
          box(
              color: const Color(0xFFE7F0FF),
              child: Text(
                  '${name.trim()}: bill comes on the ${th(stmt!)}, pay it by the ${th(due!)}.\n'
                  'Example: bill on ${fmt(onDay(2026, 12, stmt!))} → pay by ${fmt(Plan.i.dueAfter(CardInfo(id: '', name: '', stmt: stmt!, due: due!), onDay(2026, 12, stmt!)))}.',
                  style: const TextStyle(fontSize: 16, height: 1.4))),
        ],
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
          child: Row(children: [
            if (page > 0) ...[
              OutlinedButton(
                  style: OutlinedButton.styleFrom(minimumSize: const Size(100, 54)),
                  onPressed: () => setState(() => page--),
                  child: const Text('Back', style: TextStyle(fontSize: 17))),
              const SizedBox(width: 12),
            ],
            Expanded(child: FilledButton(onPressed: ok ? next : null, child: Text(page < 3 ? 'Next' : 'Save card'))),
          ]),
        ),
      ),
    );
  }
}

class DayPicker extends StatelessWidget {
  const DayPicker({super.key, required this.value, required this.onPick});
  final int? value;
  final ValueChanged<int> onPick;
  @override
  Widget build(BuildContext context) => GridView.count(
        crossAxisCount: 7,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        children: [
          for (var d = 1; d <= 31; d++)
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => onPick(d),
              child: Container(
                alignment: Alignment.center,
                decoration: BoxDecoration(
                    color: value == d ? navy : Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: value == d ? navy : Colors.black12)),
                child: Text('$d', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: value == d ? Colors.white : navy)),
              ),
            ),
        ],
      );
}

// ───────────────────────────── main shell with 4 tabs

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int tab = 0;
  @override
  Widget build(BuildContext context) {
    // ignore: prefer_const_constructors
    final pages = [HomeTab(onTab: (i) => setState(() => tab = i)), ActivityTab(), CalendarTab(), PlanTab()];
    return Scaffold(
      appBar: AppBar(
        title: Text(['Card Planner', 'Activity', 'Calendar', 'Plan'][tab], style: const TextStyle(fontWeight: FontWeight.w800)),
        actions: [IconButton(tooltip: 'Settings', icon: const Icon(Icons.settings, size: 27), onPressed: () => go(context, const SettingsScreen()))],
      ),
      body: pages[tab],
      floatingActionButton: tab < 2
          ? FloatingActionButton.extended(
              backgroundColor: navy,
              foregroundColor: Colors.white,
              onPressed: () => go(context, const TxnForm()),
              icon: const Icon(Icons.add),
              label: const Text('Add entry', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)))
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.receipt_long_outlined), selectedIcon: Icon(Icons.receipt_long), label: 'Activity'),
          NavigationDestination(icon: Icon(Icons.calendar_month_outlined), selectedIcon: Icon(Icons.calendar_month), label: 'Calendar'),
          NavigationDestination(icon: Icon(Icons.savings_outlined), selectedIcon: Icon(Icons.savings), label: 'Plan'),
        ],
      ),
    );
  }
}

// ───────────────────────────── HOME

class HomeTab extends StatelessWidget {
  const HomeTab({super.key, required this.onTab});
  final ValueChanged<int> onTab;
  @override
  Widget build(BuildContext context) {
    final p = Plan.i;
    final today = d0(DateTime.now());
    final next = p.steps(12).where((s) => !s.first && !p.isDone(s)).firstOrNull;
    final warns = p.warnings()..sort((a, b) => b.level.compareTo(a.level));
    final best = p.bestToday();
    return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 100), children: [
      for (final w in warns) ...[const SizedBox(height: 8), WarnBox(w: w, onTab: onTab)],
      if (next != null) ...[const SizedBox(height: 12), NextBox(step: next, today: today)],
      label('BOTH CARDS'),
      const CompareBox(),
      if (best != null) ...[
        const SizedBox(height: 10),
        box(
            color: const Color(0xFFE6F6EE),
            child: Row(children: [
              const Icon(Icons.thumb_up_alt, color: green),
              const SizedBox(width: 12),
              Expanded(
                  child: Text('Best card to use today: ${best.name}\nPay by ${fmtY(p.cycleOf(best, today).due)} (${p.freeDays(best, today)} days free)',
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, height: 1.35))),
            ])),
      ],
      label('BILLS TO PAY'),
      for (final c in p.cards) ...[BillTile(b: p.bill(c, today)), const SizedBox(height: 10)],
    ]);
  }
}

class WarnBox extends StatelessWidget {
  const WarnBox({super.key, required this.w, required this.onTab});
  final Warn w;
  final ValueChanged<int> onTab;
  @override
  Widget build(BuildContext context) {
    final c = w.level == 2 ? red : amber;
    return box(
      color: c.withValues(alpha: 0.08),
      border: c,
      pad: const EdgeInsets.all(14),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(Icons.warning_amber_rounded, color: c, size: 28),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(w.title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: c)),
            const SizedBox(height: 3),
            Text(w.text, style: const TextStyle(fontSize: 14, height: 1.35)),
            if (w.action == 'payoff')
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: OutlinedButton(onPressed: () => onTab(3), child: const Text('Make a pay-back plan')),
              ),
          ]),
        ),
      ]),
    );
  }
}

/// Side-by-side table of both cards.
class CompareBox extends StatelessWidget {
  const CompareBox({super.key});
  @override
  Widget build(BuildContext context) {
    final p = Plan.i;
    final today = d0(DateTime.now());
    final cs = p.cards.take(2).toList();
    final bills = [for (final c in cs) p.bill(c, today)];
    final nextDue = ([...bills]..sort((a, b) => a.due.compareTo(b.due))).first;
    Widget row(String l, List<Widget> v) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Row(children: [
            SizedBox(width: 92, child: Text(l, style: const TextStyle(fontSize: 13, color: muted, fontWeight: FontWeight.w600))),
            for (final x in v) Expanded(child: x),
          ]),
        );
    Text big(String s, [Color c = navy]) => Text(s, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: c));
    return box(
      child: Column(children: [
        row('', [
          for (final c in cs)
            Row(children: [
              Container(width: 10, height: 22, decoration: BoxDecoration(color: c.col, borderRadius: BorderRadius.circular(3))),
              const SizedBox(width: 8),
              Flexible(child: Text(c.name, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: navy))),
            ]),
        ]),
        const Divider(height: 8),
        row('Available', [for (final c in cs) big(pkr(math.max(0, p.available(c))), p.available(c) > 0 ? green : red)]),
        row('Used', [for (final c in cs) big(pkr(math.max(0, p.balance(c))))]),
        row('Limit', [for (final c in cs) Text(pkr(c.limit), style: const TextStyle(fontSize: 15))]),
        if (cs.every((c) => c.limit > 0))
          row('', [
            for (final c in cs)
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                        value: (p.balance(c) / c.limit).clamp(0.0, 1.0), minHeight: 8, color: c.col, backgroundColor: Colors.black12)),
              ),
          ]),
        row('Next pay by', [
          for (final b in bills)
            Text('${fmt(b.due)}\n${inDays(b.left)}',
                style: TextStyle(fontSize: 15, fontWeight: identical(b, nextDue) ? FontWeight.w900 : FontWeight.w600, color: identical(b, nextDue) ? red : navy)),
        ]),
        row('Use today', [for (final c in cs) Text('${p.freeDays(c, today)} days free', style: const TextStyle(fontSize: 15))]),
      ]),
    );
  }
}

class BillTile extends StatelessWidget {
  const BillTile({super.key, required this.b});
  final BillInfo b;
  @override
  Widget build(BuildContext context) {
    final (String st, Color sc) = switch (b.status) {
      'paid' => ('PAID', green),
      'min' => ('PART PAID', amber),
      'late' => ('LATE', red),
      'unpaid' => ('NOT PAID', navy),
      'upcoming' => ('NEXT BILL', muted),
      _ => ('NO BILL', green),
    };
    return box(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(width: 10, height: 26, decoration: BoxDecoration(color: b.card.col, borderRadius: BorderRadius.circular(3))),
          const SizedBox(width: 10),
          Expanded(child: Text(b.card.name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: navy))),
          Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: sc.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
              child: Text(st, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: sc))),
        ]),
        const SizedBox(height: 10),
        if (b.status == 'none')
          Text('Nothing to pay. Next bill on ${fmt(b.stmt)}.', style: const TextStyle(fontSize: 15, color: muted))
        else ...[
          Text(
              b.estimate
                  ? 'Bill comes ${fmt(b.stmt)} (estimate from your entries) · pay by ${fmt(b.due)}'
                  : 'Bill of ${fmt(b.stmt)} · pay by ${fmt(b.due)}',
              style: const TextStyle(fontSize: 14, color: muted)),
          const SizedBox(height: 10),
          Row(children: [
            _amt('Full amount', b.amount, navy),
            _amt('Minimum', b.min, amber),
            _amt(b.status == 'paid' ? 'Paid' : 'Left to pay', b.status == 'paid' ? b.paid : b.remaining, b.status == 'paid' ? green : red),
          ]),
          const SizedBox(height: 8),
          Text(b.status == 'paid' ? 'Done ✓' : '${b.left < 0 ? '' : 'Last date '}${inDays(b.left)}',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: b.left <= 3 && b.status != 'paid' ? red : navy)),
          if (b.status != 'paid' && !b.estimate) ...[
            const SizedBox(height: 10),
            FilledButton.icon(
                onPressed: () => go(context, TxnForm(card: b.card, type: 'pay', amount: b.remaining)),
                icon: const Icon(Icons.payments),
                label: const Text('Record a payment')),
          ],
        ],
        if (b.card.notes.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text('Note: ${b.card.notes}', style: const TextStyle(fontSize: 13, color: muted, fontStyle: FontStyle.italic)),
        ],
      ]),
    );
  }

  Widget _amt(String l, double v, Color c) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(l, style: const TextStyle(fontSize: 12, color: muted)),
        Text(pkr(v), style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: c)),
      ]));
}

/// The next card-cycle step.
class NextBox extends StatelessWidget {
  const NextBox({super.key, required this.step, required this.today});
  final RotStep step;
  final DateTime today;
  @override
  Widget build(BuildContext context) {
    final left = days(today, step.date);
    final overLimit = step.payer.limit > 0 && step.amount > Plan.i.available(step.payer);
    return box(
      color: left < 0 ? red : navy,
      pad: const EdgeInsets.all(18),
      child: DefaultTextStyle(
        style: const TextStyle(color: Colors.white),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('CARD CYCLE · NEXT STEP', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1.2, color: Colors.white70)),
          const SizedBox(height: 8),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(fmt(step.date), style: const TextStyle(fontSize: 36, fontWeight: FontWeight.w900, height: 1)),
            const SizedBox(width: 12),
            Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Text(inDays(left), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: Color(0xFFFFD66B)))),
          ]),
          const SizedBox(height: 12),
          Text.rich(TextSpan(style: const TextStyle(fontSize: 19, height: 1.35, color: Colors.white), children: [
            const TextSpan(text: 'Pay the '),
            TextSpan(text: step.paid!.name.toUpperCase(), style: const TextStyle(fontWeight: FontWeight.w900)),
            const TextSpan(text: ' bill using your '),
            TextSpan(text: step.payer.name.toUpperCase(), style: const TextStyle(fontWeight: FontWeight.w900)),
            const TextSpan(text: ' card'),
          ])),
          const SizedBox(height: 6),
          Text(pkr(step.amount), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
          if (overLimit)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('⚠ ${step.payer.name} has only ${pkr(math.max(0, Plan.i.available(step.payer)))} available',
                  style: const TextStyle(fontSize: 14, color: Color(0xFFFFD66B), fontWeight: FontWeight.w700)),
            ),
          const SizedBox(height: 6),
          const Text('Card-to-card payment can count as cash advance (fee + markup from day 1).', style: TextStyle(fontSize: 12, color: Colors.white70)),
          const SizedBox(height: 14),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: green, foregroundColor: Colors.white),
            onPressed: () {
              Plan.i.toggleDone(step);
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text('Saved. ${step.paid!.name} is paid.'),
                  action: SnackBarAction(label: 'UNDO', onPressed: () => Plan.i.toggleDone(step))));
            },
            icon: const Icon(Icons.check_circle, size: 24),
            label: const Text('I have paid it'),
          ),
        ]),
      ),
    );
  }
}

// ───────────────────────────── ACTIVITY

class ActivityTab extends StatefulWidget {
  const ActivityTab({super.key});
  @override
  State<ActivityTab> createState() => _ActivityTabState();
}

class _ActivityTabState extends State<ActivityTab> {
  String? filter;
  @override
  Widget build(BuildContext context) {
    final p = Plan.i;
    final list = p.txns.where((t) => filter == null || t.card == filter || t.from == filter).toList()
      ..sort((a, b) => b.date != a.date ? b.date.compareTo(a.date) : b.id.compareTo(a.id));
    return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 100), children: [
      Wrap(spacing: 8, children: [
        ChoiceChip(label: const Text('All'), selected: filter == null, onSelected: (_) => setState(() => filter = null)),
        for (final c in p.cards) ChoiceChip(label: Text(c.name), selected: filter == c.id, onSelected: (_) => setState(() => filter = c.id)),
      ]),
      const SizedBox(height: 12),
      if (list.isEmpty)
        box(
            child: const Text('No entries yet.\nTap "Add entry" to record spending, a payment, a fee or markup.',
                style: TextStyle(fontSize: 16, color: muted, height: 1.4))),
      for (final t in list) TxnRow(t: t),
    ]);
  }
}

class TxnRow extends StatelessWidget {
  const TxnRow({super.key, required this.t});
  final Txn t;
  @override
  Widget build(BuildContext context) {
    final p = Plan.i;
    final c = p.card(t.card);
    final (IconData ic, Color col) = switch (t.type) {
      'pay' => (Icons.south_west, green),
      'fee' => (Icons.receipt, red),
      'markup' => (Icons.percent, red),
      _ => (Icons.shopping_bag, navy),
    };
    final title = switch (t.type) {
      'pay' => 'Paid ${c?.name ?? ''} bill${t.byCard ? ' with ${p.card(t.from)?.name ?? 'card'}' : ' (cash/bank)'}',
      'fee' => '${c?.name ?? ''} fee',
      'markup' => '${c?.name ?? ''} markup',
      _ => 'Spent on ${c?.name ?? ''}',
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        child: ListTile(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          leading: CircleAvatar(backgroundColor: col.withValues(alpha: 0.12), child: Icon(ic, color: col)),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text([fmtY(t.day), if (t.note.isNotEmpty) t.note].join(' · ')),
          trailing: Text('${t.isPay ? '−' : '+'}${pkr(t.amount)}', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: col)),
          onTap: () => go(context, TxnForm(edit: t)),
        ),
      ),
    );
  }
}

/// Add or edit one entry.
class TxnForm extends StatefulWidget {
  const TxnForm({super.key, this.edit, this.card, this.type, this.amount});
  final Txn? edit;
  final CardInfo? card;
  final String? type;
  final double? amount;
  @override
  State<TxnForm> createState() => _TxnFormState();
}

class _TxnFormState extends State<TxnForm> {
  late String type, from;
  String? cardId;
  DateTime date = d0(DateTime.now());
  final amountC = TextEditingController();
  final noteC = TextEditingController();

  @override
  void initState() {
    super.initState();
    final e = widget.edit;
    type = e?.type ?? widget.type ?? 'spend';
    from = e?.from ?? 'cash';
    cardId = e?.card ?? widget.card?.id;
    if (e != null) {
      date = e.day;
      amountC.text = e.amount.round().toString();
      noteC.text = e.note;
    } else if ((widget.amount ?? 0) > 0) {
      amountC.text = widget.amount!.round().toString();
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = Plan.i;
    final c = cardId == null ? null : p.card(cardId!);
    final otherCard = c == null ? null : p.other(c);
    final amount = double.tryParse(amountC.text) ?? 0;
    final ok = c != null && amount > 0;
    if (type == 'pay' && from != 'cash' && from == cardId) from = 'cash';
    Widget q(String t) => Padding(padding: const EdgeInsets.fromLTRB(0, 20, 0, 8), child: Text(t, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: navy)));
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.edit == null ? 'Add entry' : 'Edit entry'),
        actions: [
          if (widget.edit != null)
            IconButton(
                icon: const Icon(Icons.delete),
                onPressed: () {
                  p.deleteTxn(widget.edit!.id);
                  Navigator.pop(context);
                }),
        ],
      ),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        q('What happened?'),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          childAspectRatio: 2.8,
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          children: [
            for (final e in {'spend': 'I spent', 'pay': 'I paid a bill', 'fee': 'Bank fee', 'markup': 'Markup / interest'}.entries)
              _pick(e.value, type == e.key, () => setState(() => type = e.key)),
          ],
        ),
        q(type == 'pay' ? 'Which card bill did you pay?' : 'Which card?'),
        Row(children: [
          for (final x in p.cards) ...[
            Expanded(child: SizedBox(height: 58, child: _pick(x.name, cardId == x.id, () => setState(() => cardId = x.id)))),
            if (x != p.cards.last) const SizedBox(width: 10),
          ],
        ]),
        if (type == 'pay' && otherCard != null) ...[
          q('Paid with what?'),
          Row(children: [
            Expanded(child: SizedBox(height: 58, child: _pick('My cash / bank', from == 'cash', () => setState(() => from = 'cash')))),
            const SizedBox(width: 10),
            Expanded(child: SizedBox(height: 58, child: _pick('${otherCard.name} card', from == otherCard.id, () => setState(() => from = otherCard.id)))),
          ]),
          if (from != 'cash') ...[
            const SizedBox(height: 10),
            box(
                color: red.withValues(alpha: 0.08),
                border: red,
                pad: const EdgeInsets.all(12),
                child: Text(
                    'Warning: paying ${c!.name} with ${otherCard.name} is usually a CASH ADVANCE. The bank can charge a fee and markup from the same day, and there are no free days. This amount will be added to ${otherCard.name}.',
                    style: const TextStyle(fontSize: 14, height: 1.35))),
          ],
        ],
        q('Amount'),
        TextField(
            controller: amountC,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700),
            decoration: const InputDecoration(prefixText: 'Rs  '),
            onChanged: (_) => setState(() {})),
        if (c != null && type == 'spend' && c.limit > 0 && amount > p.available(c) + (widget.edit?.type == 'spend' ? widget.edit!.amount : 0))
          Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('⚠ More than available limit (${pkr(math.max(0, p.available(c)))})', style: const TextStyle(color: red, fontWeight: FontWeight.w700))),
        q('Date'),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(56)),
          icon: const Icon(Icons.calendar_month),
          label: Text(fmtY(date), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          onPressed: () async {
            final d = await showDatePicker(context: context, initialDate: date, firstDate: DateTime(2024), lastDate: DateTime(2035));
            if (d != null) setState(() => date = d0(d));
          },
        ),
        q('Note (optional)'),
        TextField(controller: noteC, style: const TextStyle(fontSize: 16), decoration: const InputDecoration(hintText: 'e.g. air tickets, grocery')),
        const SizedBox(height: 20),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
          child: FilledButton(
            onPressed: ok
                ? () {
                    p.addTxn(Txn(
                        id: widget.edit?.id ?? p.newId(),
                        card: cardId!,
                        amount: amount,
                        date: iso(date),
                        type: type,
                        from: type == 'pay' ? from : 'cash',
                        note: noteC.text.trim()));
                    Navigator.pop(context);
                  }
                : null,
            child: const Text('Save'),
          ),
        ),
      ),
    );
  }

  Widget _pick(String t, bool on, VoidCallback tap) => InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: tap,
        child: Container(
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
              color: on ? navy : Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: on ? navy : Colors.black12, width: 2)),
          child: Text(t, textAlign: TextAlign.center, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: on ? Colors.white : navy)),
        ),
      );
}

// ───────────────────────────── CALENDAR

class CalendarTab extends StatelessWidget {
  const CalendarTab({super.key});
  @override
  Widget build(BuildContext context) {
    final p = Plan.i;
    final today = d0(DateTime.now());
    final evs = p.events(today.subtract(const Duration(days: 30)), today.add(const Duration(days: 100)));
    final items = <Widget>[
      Wrap(spacing: 14, runSpacing: 6, children: [
        for (final k in ['stmt', 'due', 'plan', 'paid'])
          Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(_icon(k).$1, size: 18, color: _icon(k).$2),
            const SizedBox(width: 4),
            Text({'stmt': 'Bill comes', 'due': 'Last date', 'plan': 'Planned', 'paid': 'Paid'}[k]!, style: const TextStyle(fontSize: 13)),
          ]),
      ]),
    ];
    int? month;
    var todayShown = false;
    for (final e in evs) {
      if (!todayShown && !e.date.isBefore(today)) {
        todayShown = true;
        items.add(_todayLine(today));
      }
      if (e.date.month != month) {
        month = e.date.month;
        items.add(label('${monthNames[e.date.month - 1].toUpperCase()} ${e.date.year}'));
      }
      final past = e.date.isBefore(today);
      final (IconData ic, Color col) = _icon(e.kind);
      items.add(Opacity(
        opacity: past && e.kind != 'paid' ? 0.45 : 1,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: box(
            pad: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(children: [
              SizedBox(
                  width: 46,
                  child: Column(children: [
                    Text('${e.date.day}', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: navy, height: 1)),
                    Text(['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][e.date.weekday - 1], style: const TextStyle(fontSize: 11, color: muted)),
                  ])),
              Container(width: 4, height: 34, color: e.card?.col ?? navy),
              const SizedBox(width: 10),
              Icon(ic, color: col, size: 22),
              const SizedBox(width: 8),
              Expanded(child: Text(e.title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600))),
              if (e.amount != null) Text(pkr(e.amount!), style: TextStyle(fontWeight: FontWeight.w800, color: col)),
            ]),
          ),
        ),
      ));
    }
    if (!todayShown) items.add(_todayLine(today));
    return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 30), children: items);
  }

  Widget _todayLine(DateTime t) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(children: [
          const Expanded(child: Divider(color: red, thickness: 2)),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Text('TODAY ${fmt(t)}', style: const TextStyle(color: red, fontWeight: FontWeight.w900))),
          const Expanded(child: Divider(color: red, thickness: 2)),
        ]),
      );

  static (IconData, Color) _icon(String k) => switch (k) {
        'stmt' => (Icons.description, navy),
        'due' => (Icons.flag, red),
        'plan' => (Icons.sync_alt, amber),
        _ => (Icons.check_circle, green),
      };
}

// ───────────────────────────── PLAN (card cycle + pay-back calculator)

class PlanTab extends StatelessWidget {
  const PlanTab({super.key});
  @override
  Widget build(BuildContext context) {
    final p = Plan.i;
    final today = d0(DateTime.now());
    final steps = p.steps(12);
    final next = steps.where((s) => !s.first && !p.isDone(s)).firstOrNull;
    return ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 40), children: [
      label('PAY-BACK PLAN (OWN MONEY)'),
      const PayoffBox(),
      label('CARD CYCLE (ONE CARD PAYS THE OTHER)'),
      if (p.rotation == null)
        box(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Plan which card pays which bill, and when.', style: TextStyle(fontSize: 16, height: 1.35)),
            const SizedBox(height: 6),
            const Text('Careful: this only moves the debt. Fees and markup can grow it. Use the pay-back plan above too.',
                style: TextStyle(fontSize: 13, color: muted)),
            const SizedBox(height: 12),
            FilledButton(onPressed: () => go(context, const StartPlan()), child: const Text('Start card cycle')),
          ]),
        )
      else ...[
        if (next != null) ...[NextBox(step: next, today: today), const SizedBox(height: 10)],
        box(
            pad: const EdgeInsets.symmetric(vertical: 6),
            child: Column(children: [for (final s in steps) PlanRow(step: s, isNext: identical(s, next))])),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: OutlinedButton(onPressed: () => go(context, const StartPlan()), child: const Text('Change'))),
          const SizedBox(width: 10),
          Expanded(
              child: OutlinedButton(
                  style: OutlinedButton.styleFrom(foregroundColor: red),
                  onPressed: () async {
                    final yes = await confirm(context, 'Stop card cycle?', 'The plan and its entries will be removed.');
                    if (yes) p.stopRotation();
                  },
                  child: const Text('Stop'))),
        ]),
      ],
    ]);
  }
}

class PlanRow extends StatelessWidget {
  const PlanRow({super.key, required this.step, required this.isNext});
  final RotStep step;
  final bool isNext;
  @override
  Widget build(BuildContext context) {
    final done = step.first || Plan.i.isDone(step);
    final text = step.first ? 'Used ${step.payer.name} card' : 'Pay ${step.paid!.name} with ${step.payer.name}';
    return ListTile(
      onTap: step.first ? null : () => Plan.i.toggleDone(step),
      tileColor: isNext ? const Color(0xFFFFF6DA) : null,
      leading: Icon(done ? Icons.check_circle : Icons.radio_button_unchecked, color: done ? green : (isNext ? navy : Colors.black26), size: 28),
      title: Text(text,
          style: TextStyle(fontSize: 16, fontWeight: isNext ? FontWeight.w800 : FontWeight.w600, color: done ? muted : navy,
              decoration: done && !step.first ? TextDecoration.lineThrough : null)),
      subtitle: Text('${fmtY(step.date)} · ${pkr(step.amount)}'),
      trailing: isNext ? const Text('NEXT', style: TextStyle(fontWeight: FontWeight.w900, color: navy)) : null,
    );
  }
}

class PayoffBox extends StatefulWidget {
  const PayoffBox({super.key});
  @override
  State<PayoffBox> createState() => _PayoffBoxState();
}

class _PayoffBoxState extends State<PayoffBox> {
  final debtC = TextEditingController();
  final payC = TextEditingController();
  final rateC = TextEditingController();
  bool byMonths = false;
  int months = 6;

  @override
  void initState() {
    super.initState();
    final p = Plan.i;
    final r = p.repay;
    debtC.text = ((r?['debt'] as num?) ?? p.totalDebt).round().toString();
    payC.text = ((r?['monthly'] as num?) ?? 0) > 0 ? (r!['monthly'] as num).round().toString() : '';
    rateC.text = ((r?['rate'] as num?) ?? p.rate).toString();
  }

  @override
  Widget build(BuildContext context) {
    final p = Plan.i;
    final debt = double.tryParse(debtC.text) ?? 0;
    final rate = double.tryParse(rateC.text) ?? 0;
    final pay = byMonths ? Plan.monthlyFor(debt, months, rate) : (double.tryParse(payC.text) ?? 0);
    final n = byMonths ? months : Plan.monthsToClear(debt, pay, rate);
    final interestOnly = debt * rate / 100;
    final saved = p.repay;
    Widget field(TextEditingController c, String l, {String pre = 'Rs  ', bool dec = false}) => TextField(
        controller: c,
        keyboardType: TextInputType.numberWithOptions(decimal: dec),
        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
        decoration: InputDecoration(labelText: l, prefixText: pre),
        onChanged: (_) => setState(() {}));
    return box(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (saved != null) ...[
          box(
              color: const Color(0xFFE6F6EE),
              pad: const EdgeInsets.all(12),
              child: Text('Your plan: pay ${pkr((saved['monthly'] as num?) ?? 0)} every month from your own money.',
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: green))),
          const SizedBox(height: 12),
        ],
        const Text('How much do you need to pay each month to finish the debt, instead of rolling it over?', style: TextStyle(fontSize: 15, height: 1.35)),
        const SizedBox(height: 14),
        field(debtC, 'Total debt (both cards)'),
        const SizedBox(height: 4),
        TextButton(onPressed: () => setState(() => debtC.text = p.totalDebt.round().toString()), child: Text('Use my current debt: ${pkr(p.totalDebt)}')),
        field(rateC, 'Markup per month', pre: '% ', dec: true),
        const SizedBox(height: 4),
        const Text('Ask your bank. Many cards charge around 3–4% per month.', style: TextStyle(fontSize: 12, color: muted)),
        const SizedBox(height: 14),
        SegmentedButton<bool>(
          segments: const [ButtonSegment(value: false, label: Text('I can pay…')), ButtonSegment(value: true, label: Text('Finish in…'))],
          selected: {byMonths},
          onSelectionChanged: (s) => setState(() => byMonths = s.first),
        ),
        const SizedBox(height: 12),
        if (!byMonths)
          field(payC, 'Amount per month')
        else
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final m in [3, 6, 9, 12, 18, 24]) ChoiceChip(label: Text('$m months'), selected: months == m, onSelected: (_) => setState(() => months = m)),
          ]),
        const SizedBox(height: 14),
        if (debt > 0 && pay > 0)
          box(
            color: n == null ? red.withValues(alpha: 0.08) : const Color(0xFFE7F0FF),
            pad: const EdgeInsets.all(14),
            child: n == null
                ? Text('${pkr(pay)} per month is not enough. Markup alone is about ${pkr(interestOnly)} per month, so the debt will never finish.',
                    style: const TextStyle(fontSize: 15, color: red, fontWeight: FontWeight.w700, height: 1.35))
                : Text(
                    'Pay ${pkr(pay)} every month → debt finishes in $n months.\n'
                    'Total you pay: about ${pkr(pay * n)} (markup about ${pkr(math.max(0, pay * n - debt))}).',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, height: 1.4)),
          ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: debt > 0 && pay > 0 && n != null
              ? () {
                  p.repay = {'monthly': pay.roundToDouble(), 'rate': rate, 'debt': debt, 'date': iso(DateTime.now())};
                  p.save();
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Pay-back plan saved')));
                }
              : null,
          child: const Text('Save as my plan'),
        ),
        if (saved != null)
          TextButton(
              onPressed: () {
                p.repay = null;
                p.save();
              },
              child: const Text('Remove my plan')),
      ]),
    );
  }
}

// ───────────────────────────── start / restart card cycle

class StartPlan extends StatefulWidget {
  const StartPlan({super.key});
  @override
  State<StartPlan> createState() => _StartPlanState();
}

class _StartPlanState extends State<StartPlan> {
  CardInfo? card;
  DateTime date = d0(DateTime.now());
  final amountC = TextEditingController();
  bool addSpend = true;

  @override
  void initState() {
    super.initState();
    final r = Plan.i.rotation;
    if (r != null) {
      card = Plan.i.card('${r['start']}');
      date = fromIso('${r['date']}');
      amountC.text = ((r['amount'] as num?) ?? 0).round().toString();
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = Plan.i;
    final amount = double.tryParse(amountC.text) ?? 0;
    final ok = card != null && amount > 0;
    final other = card == null ? null : p.other(card!);
    return Scaffold(
      appBar: AppBar(title: const Text('Card cycle')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        const Text('1. Which card did you use?', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: navy)),
        const SizedBox(height: 10),
        Row(children: [
          for (final c in p.cards) ...[
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => setState(() {
                  card = c;
                  if (amountC.text.isEmpty && c.limit > 0) amountC.text = c.limit.round().toString();
                }),
                child: Container(
                  height: 74,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                      color: card?.id == c.id ? navy : Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: card?.id == c.id ? navy : Colors.black12, width: 2)),
                  child: Text(c.name, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: card?.id == c.id ? Colors.white : navy)),
                ),
              ),
            ),
            if (c != p.cards.last) const SizedBox(width: 12),
          ],
        ]),
        const SizedBox(height: 24),
        const Text('2. How much?', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: navy)),
        const SizedBox(height: 10),
        TextField(
            controller: amountC,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700),
            decoration: const InputDecoration(prefixText: 'Rs  '),
            onChanged: (_) => setState(() {})),
        const SizedBox(height: 24),
        const Text('3. On which date?', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: navy)),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(58)),
          icon: const Icon(Icons.calendar_month),
          label: Text(fmtY(date), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
          onPressed: () async {
            final d = await showDatePicker(context: context, initialDate: date, firstDate: DateTime(2024), lastDate: DateTime(2035));
            if (d != null) setState(() => date = d0(d));
          },
        ),
        const SizedBox(height: 8),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          value: addSpend,
          onChanged: (v) => setState(() => addSpend = v ?? true),
          title: const Text('Also add this as spending in Activity'),
          subtitle: const Text('Untick if you already added it'),
        ),
        if (ok) ...[
          const SizedBox(height: 10),
          box(
            color: const Color(0xFFE7F0FF),
            child: Text(
              'You used ${card!.name} on ${fmt(date)}.\n'
              '→ On ${fmtY(p.cycleOf(card!, date).due)} pay ${card!.name} using ${other!.name}.\n'
              '→ Then ${other.name} bill is paid using ${card!.name}… and so on.',
              style: const TextStyle(fontSize: 16, height: 1.5),
            ),
          ),
        ],
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
          child: FilledButton(
            onPressed: ok
                ? () {
                    p.startRotation(card!, amount, date, addSpend: addSpend);
                    Navigator.pop(context);
                  }
                : null,
            child: const Text('Make my plan'),
          ),
        ),
      ),
    );
  }
}

// ───────────────────────────── SETTINGS

Future<bool> confirm(BuildContext context, String t, String s) async =>
    await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
              title: Text(t),
              content: Text(s),
              actions: [
                TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('No')),
                TextButton(onPressed: () => Navigator.pop(d, true), child: const Text('Yes', style: TextStyle(color: red, fontWeight: FontWeight.w800))),
              ],
            )) ==
    true;

Future<void> importDialog(BuildContext context) async {
  final c = TextEditingController();
  final data = await Clipboard.getData('text/plain');
  if ((data?.text ?? '').contains('"cards"')) c.text = data!.text!;
  if (!context.mounted) return;
  final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
            title: const Text('Restore backup'),
            content: Column(mainAxisSize: MainAxisSize.min, children: [
              const Text('Paste your backup text here. This replaces the data on this phone.'),
              const SizedBox(height: 10),
              TextField(controller: c, maxLines: 6, decoration: const InputDecoration(hintText: 'Paste here')),
            ]),
            actions: [
              TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
              FilledButton(style: FilledButton.styleFrom(minimumSize: const Size(90, 44)), onPressed: () => Navigator.pop(d, true), child: const Text('Restore')),
            ],
          ));
  if (ok != true || !context.mounted) return;
  final done = Plan.i.importText(c.text);
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(done ? 'Backup restored' : 'This is not a valid backup')));
}

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: Plan.i,
        builder: (context, _) {
          final p = Plan.i;
          Widget item(IconData i, String t, String s, VoidCallback onTap, {Color c = navy}) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Material(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    leading: Icon(i, color: c, size: 28),
                    title: Text(t, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: c)),
                    subtitle: Text(s),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: onTap,
                  ),
                ),
              );
          return Scaffold(
            appBar: AppBar(title: const Text('Settings')),
            body: ListView(padding: const EdgeInsets.all(16), children: [
              label('MY CARDS'),
              for (final c in p.cards)
                item(Icons.credit_card, 'Change ${c.name} card', 'Bill on ${th(c.stmt)} · Pay by ${th(c.due)} · ${pkr(c.limit)}',
                    () => go(context, AddCard(edit: c))),
              label('BILLS'),
              Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 12, 18, 6),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Minimum payment: ${p.minPct.round()}% of bill (at least Rs 500)', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: navy)),
                    Slider(
                        value: p.minPct.clamp(1, 20),
                        min: 1,
                        max: 20,
                        divisions: 19,
                        label: '${p.minPct.round()}%',
                        onChanged: (v) {
                          p.minPct = v;
                          p.save();
                        }),
                    const Text('Check your statement for the exact minimum %.', style: TextStyle(fontSize: 12, color: muted)),
                    const SizedBox(height: 6),
                  ]),
                ),
              ),
              const SizedBox(height: 10),
              Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                child: SwitchListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  secondary: const Icon(Icons.notifications_active, color: navy, size: 28),
                  title: const Text('Reminders', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: navy)),
                  subtitle: const Text('Before each last date, 10 AM'),
                  value: p.remindersOn,
                  onChanged: (v) async {
                    if (v) await Permission.notification.request();
                    await p.setReminders(v);
                  },
                ),
              ),
              label('BACKUP'),
              item(Icons.copy, 'Copy backup', 'Copies all data as text. Paste it in WhatsApp/notes to keep it safe.', () async {
                await Clipboard.setData(ClipboardData(text: p.exportText()));
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Backup copied. Paste it somewhere safe.')));
                }
              }),
              item(Icons.restore, 'Restore backup', 'Paste a backup you copied before', () => importDialog(context)),
              label('RESET'),
              item(Icons.delete_forever, 'Delete everything', 'Remove both cards, entries and plans', () async {
                if (await confirm(context, 'Delete everything?', 'All cards, entries and plans on this phone will be removed.')) {
                  await p.resetAll();
                  if (context.mounted) Navigator.pop(context);
                }
              }, c: red),
              const SizedBox(height: 10),
              const Text('Card Planner keeps data only on this phone. No card numbers or bank passwords are stored.',
                  textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: muted)),
            ]),
          );
        },
      );
}
