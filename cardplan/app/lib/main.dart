import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'plan.dart';

const navy = Color(0xFF0F1E3D);
const muted = Color(0xFF5B6170);
const red = Color(0xFFD62B1F);
const green = Color(0xFF0E9F5B);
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
                  minimumSize: const Size.fromHeight(56),
                  textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)))),
        ),
        home: const Root(),
      );
}

/// Shows the setup until both cards are added, then the single home screen.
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
  Widget build(BuildContext context) => AnimatedBuilder(
      animation: Plan.i, builder: (_, __) => Plan.i.cards.length < 2 ? const SetupScreen() : const HomeScreen());
}

// ───────────────────────────── helpers

Widget box({required Widget child, Color color = Colors.white, EdgeInsets pad = const EdgeInsets.all(18)}) => Container(
    width: double.infinity,
    padding: pad,
    decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(18)),
    child: child);

String th(int d) {
  if (d >= 11 && d <= 13) return '${d}th';
  return '$d${switch (d % 10) { 1 => 'st', 2 => 'nd', 3 => 'rd', _ => 'th' }}';
}

String inDays(int n) => n == 0 ? 'TODAY' : n == 1 ? 'Tomorrow' : n < 0 ? '${-n} days late!' : 'in $n days';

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
          const Text('Tells you which card bill to pay, when, and with which card.',
              textAlign: TextAlign.center, style: TextStyle(fontSize: 16, color: muted)),
          const SizedBox(height: 30),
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
          const SizedBox(height: 16),
          FilledButton.icon(
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AddCard())),
              icon: const Icon(Icons.add),
              label: Text(n == 0 ? 'Add my first card' : 'Add my second card')),
        ]),
      ),
    );
  }
}

/// One question per page: bank, bill date, last pay date, limit.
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

  @override
  void initState() {
    super.initState();
    final e = widget.edit;
    if (e != null) {
      name = e.name;
      stmt = e.stmt;
      due = e.due;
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
      ..limit = double.parse(limitC.text);
    if (widget.edit == null) Plan.i.cards.add(c);
    Plan.i.save();
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final taken = Plan.i.cards.where((c) => c.id != widget.edit?.id).map((c) => c.name).toSet();
    final q = ['Which bank card?', 'On which date does the bill come?', 'Last date to pay the bill?', 'What is the card limit?'][page];
    final hint = [
      'Tap your bank.',
      'Look at your bank statement or SMS: "Statement date". Example: Alfalah = 9',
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
      _ => Column(children: [
          TextField(
              controller: limitC,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700),
              decoration: const InputDecoration(prefixText: 'Rs  '),
              onChanged: (_) => setState(() {})),
          const SizedBox(height: 14),
          Wrap(spacing: 10, runSpacing: 10, children: [
            for (final v in [100000, 180000, 250000, 500000])
              ActionChip(label: Text(pkr(v), style: const TextStyle(fontSize: 16)), onPressed: () => setState(() => limitC.text = '$v')),
          ]),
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
                  style: OutlinedButton.styleFrom(minimumSize: const Size(100, 56)),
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

// ───────────────────────────── home (the only main screen)

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final p = Plan.i;
    final today = d0(DateTime.now());
    final steps = p.steps(12);
    final next = steps.where((s) => !s.first && !p.isDone(s)).firstOrNull;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Card Planner', style: TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          IconButton(
              tooltip: 'Settings',
              icon: const Icon(Icons.settings, size: 28),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen()))),
        ],
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (p.rotation == null) const StartPlanBox() else if (next != null) NextBox(step: next, today: today),
        const SizedBox(height: 18),
        const Text('MY CARDS', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: muted, letterSpacing: 1)),
        const SizedBox(height: 8),
        for (final c in p.cards) ...[CardTile(card: c, next: next, today: today), const SizedBox(height: 10)],
        if (p.rotation != null) ...[
          const SizedBox(height: 10),
          const Text('FULL PLAN', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: muted, letterSpacing: 1)),
          const SizedBox(height: 8),
          box(
              pad: const EdgeInsets.symmetric(vertical: 6),
              child: Column(children: [for (final s in steps) PlanRow(step: s, isNext: identical(s, next), today: today)])),
          const SizedBox(height: 14),
          const Text(
              'Note: paying one card with another may be counted as cash advance and the bank can charge a fee. Ask your bank first.',
              style: TextStyle(fontSize: 13, color: muted)),
        ],
        const SizedBox(height: 30),
      ]),
    );
  }
}

/// Big box at the top: the one thing to do next.
class NextBox extends StatelessWidget {
  const NextBox({super.key, required this.step, required this.today});
  final RotStep step;
  final DateTime today;
  @override
  Widget build(BuildContext context) {
    final left = days(today, step.date);
    final late = left < 0;
    final overLimit = step.amount > step.payer.limit && step.payer.limit > 0;
    return box(
      color: late ? red : navy,
      pad: const EdgeInsets.all(20),
      child: DefaultTextStyle(
        style: const TextStyle(color: Colors.white),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('NEXT THING TO DO', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, letterSpacing: 1.2, color: Colors.white70)),
          const SizedBox(height: 10),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(fmt(step.date), style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w900, height: 1)),
            const SizedBox(width: 12),
            Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(inDays(left), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: Color(0xFFFFD66B)))),
          ]),
          const SizedBox(height: 16),
          Text.rich(
              TextSpan(style: const TextStyle(fontSize: 21, height: 1.35, color: Colors.white), children: [
                const TextSpan(text: 'Pay the '),
                TextSpan(text: step.paid!.name.toUpperCase(), style: const TextStyle(fontWeight: FontWeight.w900)),
                const TextSpan(text: ' bill\nusing your '),
                TextSpan(text: step.payer.name.toUpperCase(), style: const TextStyle(fontWeight: FontWeight.w900)),
                const TextSpan(text: ' card'),
              ])),
          const SizedBox(height: 8),
          Text(pkr(step.amount), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
          if (overLimit) ...[
            const SizedBox(height: 8),
            Text('⚠ More than ${step.payer.name} limit (${pkr(step.payer.limit)})',
                style: const TextStyle(fontSize: 15, color: Color(0xFFFFD66B), fontWeight: FontWeight.w700)),
          ],
          const SizedBox(height: 18),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: green, foregroundColor: Colors.white),
            onPressed: () {
              Plan.i.toggleDone(step);
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text('Done! ${step.paid!.name} is free to use again.'),
                  action: SnackBarAction(label: 'UNDO', onPressed: () => Plan.i.toggleDone(step))));
            },
            icon: const Icon(Icons.check_circle, size: 26),
            label: const Text('I have paid it'),
          ),
        ]),
      ),
    );
  }
}

/// Shown when no plan is made yet.
class StartPlanBox extends StatelessWidget {
  const StartPlanBox({super.key});
  @override
  Widget build(BuildContext context) => box(
        color: navy,
        pad: const EdgeInsets.all(20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Start your plan', style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          const Text('Tell me which card you used and how much. I will tell you which bill to pay and with which card, every time.',
              style: TextStyle(color: Colors.white70, fontSize: 16, height: 1.4)),
          const SizedBox(height: 18),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: navy),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const StartPlan())),
            child: const Text('Start'),
          ),
        ]),
      );
}

class CardTile extends StatelessWidget {
  const CardTile({super.key, required this.card, required this.next, required this.today});
  final CardInfo card;
  final RotStep? next;
  final DateTime today;
  @override
  Widget build(BuildContext context) {
    final p = Plan.i;
    String status;
    Color sc;
    if (next != null && next!.paid!.id == card.id) {
      status = 'Bill to pay: ${pkr(next!.amount)} by ${fmt(next!.date)}';
      sc = red;
    } else if (next != null && next!.payer.id == card.id) {
      status = 'Keep free: will pay ${next!.paid!.name} on ${fmt(next!.date)}';
      sc = const Color(0xFFB7791F);
    } else {
      final c = p.cycleOf(card, today);
      status = 'Use today → pay by ${fmt(c.due)} (${days(today, c.due)} days)';
      sc = green;
    }
    return box(
      child: Row(children: [
        Container(width: 8, height: 64, decoration: BoxDecoration(color: card.col, borderRadius: BorderRadius.circular(4))),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(card.name, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: navy)),
            const SizedBox(height: 2),
            Text('Bill on ${th(card.stmt)} · Pay by ${th(card.due)} · Limit ${pkr(card.limit)}',
                style: const TextStyle(fontSize: 14, color: muted)),
            const SizedBox(height: 6),
            Text(status, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: sc)),
          ]),
        ),
      ]),
    );
  }
}

class PlanRow extends StatelessWidget {
  const PlanRow({super.key, required this.step, required this.isNext, required this.today});
  final RotStep step;
  final bool isNext;
  final DateTime today;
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
      subtitle: Text('${fmtY(step.date)} · ${pkr(step.amount)}', style: const TextStyle(fontSize: 14)),
      trailing: isNext ? const Text('NEXT', style: TextStyle(fontWeight: FontWeight.w900, color: navy)) : null,
    );
  }
}

// ───────────────────────────── start / restart the plan

class StartPlan extends StatefulWidget {
  const StartPlan({super.key});
  @override
  State<StartPlan> createState() => _StartPlanState();
}

class _StartPlanState extends State<StartPlan> {
  CardInfo? card;
  DateTime date = d0(DateTime.now());
  final amountC = TextEditingController();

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
    final other = card == null ? null : p.cards.firstWhere((c) => c.id != card!.id);
    return Scaffold(
      appBar: AppBar(title: const Text('Start plan')),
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
                  height: 80,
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
        const SizedBox(height: 26),
        const Text('2. How much?', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: navy)),
        const SizedBox(height: 10),
        TextField(
            controller: amountC,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700),
            decoration: const InputDecoration(prefixText: 'Rs  '),
            onChanged: (_) => setState(() {})),
        const SizedBox(height: 26),
        const Text('3. On which date?', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: navy)),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(60)),
          icon: const Icon(Icons.calendar_month),
          label: Text(fmtY(date), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
          onPressed: () async {
            final d = await showDatePicker(context: context, initialDate: date, firstDate: DateTime(2024), lastDate: DateTime(2035));
            if (d != null) setState(() => date = d0(d));
          },
        ),
        if (ok) ...[
          const SizedBox(height: 24),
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
                    p.rotation = {'start': card!.id, 'amount': amount, 'date': iso(date), 'done': <String>[]};
                    p.save();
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

// ───────────────────────────── settings (simple)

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
                    contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    leading: Icon(i, color: c, size: 30),
                    title: Text(t, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: c)),
                    subtitle: Text(s, style: const TextStyle(fontSize: 14)),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: onTap,
                  ),
                ),
              );
          return Scaffold(
            appBar: AppBar(title: const Text('Settings')),
            body: ListView(padding: const EdgeInsets.all(16), children: [
              for (final c in p.cards)
                item(Icons.credit_card, 'Change ${c.name} card', 'Bill on ${th(c.stmt)} · Pay by ${th(c.due)} · ${pkr(c.limit)}',
                    () => Navigator.push(context, MaterialPageRoute(builder: (_) => AddCard(edit: c)))),
              item(Icons.restart_alt, p.rotation == null ? 'Start plan' : 'Start a new plan', 'Choose card, amount and date again',
                  () => Navigator.push(context, MaterialPageRoute(builder: (_) => const StartPlan()))),
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Material(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  child: SwitchListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    secondary: const Icon(Icons.notifications_active, color: navy, size: 30),
                    title: const Text('Reminders', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: navy)),
                    subtitle: const Text('Alert 1 day before and on the day, 10 AM', style: TextStyle(fontSize: 14)),
                    value: p.remindersOn,
                    onChanged: (v) async {
                      if (v) await Permission.notification.request();
                      await p.setReminders(v);
                    },
                  ),
                ),
              ),
              const SizedBox(height: 20),
              item(Icons.delete_forever, 'Delete everything', 'Remove both cards and the plan', () async {
                final yes = await showDialog<bool>(
                    context: context,
                    builder: (d) => AlertDialog(
                          title: const Text('Delete everything?'),
                          content: const Text('Both cards and your plan will be removed.'),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('No')),
                            FilledButton(style: FilledButton.styleFrom(minimumSize: const Size(80, 44), backgroundColor: red), onPressed: () => Navigator.pop(d, true), child: const Text('Delete')),
                          ],
                        ));
                if (yes == true) {
                  p.cards.clear();
                  p.spends.clear();
                  p.bills.clear();
                  p.rotation = null;
                  await p.save();
                  if (context.mounted) Navigator.pop(context);
                }
              }, c: red),
            ]),
          );
        },
      );
}
