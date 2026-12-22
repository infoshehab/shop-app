import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

late Database db;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  db = await openDatabase(
    p.join(await getDatabasesPath(), 'shophisab.db'),
    version: 1,
    onCreate: (d, v) => d.execute(
        'CREATE TABLE products(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, category TEXT, buy REAL NOT NULL, sell REAL NOT NULL, stock INTEGER NOT NULL)'),
  );
  runApp(MaterialApp(
    title: 'ShopHisab',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(colorSchemeSeed: const Color(0xFFC2410C)),
    home: const Home(),
  ));
}

// বাংলা অঙ্ক লিখলেও হিসাব হবে
double? number(String s) {
  const bn = '০১২৩৪৫৬৭৮৯';
  for (var i = 0; i < 10; i++) {
    s = s.replaceAll(bn[i], '$i');
  }
  final n = double.tryParse(s.trim());
  return (n == null || !n.isFinite || n < 0) ? null : n;
}

String taka(num n) => '৳${n == n.roundToDouble() ? n.toInt() : n.toStringAsFixed(2)}';

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  List<Map<String, Object?>> items = [];
  String query = '';

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final rows = await db.query('products', orderBy: 'id DESC');
    if (mounted) setState(() => items = rows);
  }

  Future<void> edit([Map<String, Object?>? item]) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => ProductForm(item: item)));
    load();
  }

  Future<void> remove(Map<String, Object?> item) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('পণ্যটি মুছবেন?'),
        content: Text('${item['name']}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('না')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('মুছুন')),
        ],
      ),
    );
    if (ok == true) {
      await db.delete('products', where: 'id = ?', whereArgs: [item['id']]);
      load();
    }
  }

  @override
  Widget build(BuildContext context) {
    num cost = 0, sale = 0;
    var low = 0;
    for (final i in items) {
      final s = i['stock'] as int;
      cost += s * (i['buy'] as num);
      sale += s * (i['sell'] as num);
      if (s <= 3) low++;
    }
    final q = query.toLowerCase();
    final shown = items
        .where((i) => '${i['name']} ${i['category']}'.toLowerCase().contains(q))
        .toList();
    return Scaffold(
      appBar: AppBar(title: const Text('ShopHisab')),
      floatingActionButton: FloatingActionButton.extended(
          onPressed: () => edit(), icon: const Icon(Icons.add), label: const Text('পণ্য যোগ')),
      body: ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 90), children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
                'মোট পণ্য: ${items.length}\nস্টক মূল্য (ক্রয়দরে): ${taka(cost)}\nস্টক মূল্য (বিক্রয়দরে): ${taka(sale)}\nসম্ভাব্য লাভ: ${taka(sale - cost)}\nলো-স্টক: $low',
                style: const TextStyle(fontSize: 16, height: 1.7)),
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search), hintText: 'পণ্য খুঁজুন', border: OutlineInputBorder()),
          onChanged: (v) => setState(() => query = v),
        ),
        const SizedBox(height: 8),
        if (shown.isEmpty)
          const Padding(padding: EdgeInsets.all(32), child: Center(child: Text('কোনো পণ্য নেই'))),
        for (final i in shown)
          Card(
            child: ListTile(
              title: Text('${i['name']}'),
              subtitle: Text(
                  '${i['category']}\nস্টক: ${i['stock']}${(i['stock'] as int) <= 3 ? ' (কম!)' : ''}\nক্রয় ${taka(i['buy'] as num)} • বিক্রয় ${taka(i['sell'] as num)} • লাভ ${taka((i['sell'] as num) - (i['buy'] as num))}'),
              isThreeLine: true,
              onTap: () => edit(i),
              trailing: IconButton(
                  icon: const Icon(Icons.delete_outline, color: Colors.red), onPressed: () => remove(i)),
            ),
          ),
      ]),
    );
  }
}

class ProductForm extends StatefulWidget {
  final Map<String, Object?>? item;
  const ProductForm({super.key, this.item});
  @override
  State<ProductForm> createState() => _ProductFormState();
}

class _ProductFormState extends State<ProductForm> {
  final form = GlobalKey<FormState>();
  late final c = {
    for (final k in ['name', 'category', 'buy', 'sell', 'stock'])
      k: TextEditingController(text: '${widget.item?[k] ?? ''}')
  };
  bool saving = false;

  @override
  void dispose() {
    for (final x in c.values) {
      x.dispose();
    }
    super.dispose();
  }

  Widget field(String key, String label, {bool numeric = false, bool whole = false, bool required = true}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextFormField(
          controller: c[key],
          keyboardType: numeric ? TextInputType.number : TextInputType.text,
          decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
          validator: (v) {
            if (required && (v ?? '').trim().isEmpty) return 'এটি পূরণ করুন';
            if (numeric) {
              final n = number(v!);
              if (n == null || (whole && n != n.roundToDouble())) return 'সঠিক সংখ্যা দিন';
            }
            return null;
          },
        ),
      );

  Future<void> save() async {
    if (saving || !form.currentState!.validate()) return;
    saving = true;
    final data = <String, Object?>{
      'name': c['name']!.text.trim(),
      'category': c['category']!.text.trim(),
      'buy': number(c['buy']!.text),
      'sell': number(c['sell']!.text),
      'stock': number(c['stock']!.text)!.toInt(),
    };
    if (widget.item == null) {
      await db.insert('products', data);
    } else {
      await db.update('products', data, where: 'id = ?', whereArgs: [widget.item!['id']]);
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.item == null ? 'নতুন পণ্য' : 'পণ্য এডিট')),
        body: Form(
          key: form,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(children: [
              field('name', 'পণ্যের নাম'),
              field('category', 'ক্যাটাগরি', required: false),
              field('buy', 'ক্রয়দর', numeric: true),
              field('sell', 'বিক্রয়দর', numeric: true),
              field('stock', 'স্টক', numeric: true, whole: true),
              FilledButton(onPressed: save, child: const Text('সেভ করুন')),
            ]),
          ),
        ),
      );
}
