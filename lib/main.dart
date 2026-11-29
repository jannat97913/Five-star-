import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const supabaseUrl = 'SUPABASE_URL';
const supabaseAnonKey = 'SUPABASE_ANON_KEY';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(url: supabaseUrl, anonKey: supabaseAnonKey);
  runApp(const FiveStarApp());
}

final db = Supabase.instance.client;

class FiveStarApp extends StatelessWidget {
  const FiveStarApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: '5 Star',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF145B4A)),
      useMaterial3: true),
    home: const AuthGate(),
  );
}

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});
  @override
  Widget build(BuildContext context) => StreamBuilder(
    stream: db.auth.onAuthStateChange,
    builder: (context, snapshot) {
      if (db.auth.currentUser == null) return const LoginPage();
      return const HomePage();
    },
  );
}

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}
class _LoginPageState extends State<LoginPage> {
  final email = TextEditingController(), password = TextEditingController();
  bool loading = false;
  String? error;
  Future<void> login() async {
    setState(() { loading = true; error = null; });
    try {
      await db.auth.signInWithPassword(email: email.text.trim(), password: password.text);
    } on AuthException catch (e) { setState(() => error = e.message); }
    finally { if (mounted) setState(() => loading = false); }
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 420),
      child: Padding(padding: const EdgeInsets.all(24), child: Column(
        mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Icon(Icons.storefront, size: 56, color: Color(0xFF145B4A)),
          const SizedBox(height: 12),
          Text('5 Star', textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineMedium),
          const Text('Distributor Edition · BDT (৳)', textAlign: TextAlign.center),
          const SizedBox(height: 24),
          TextField(controller: email, decoration: const InputDecoration(labelText: 'Email', border: OutlineInputBorder())),
          const SizedBox(height: 12),
          TextField(controller: password, obscureText: true,
            decoration: const InputDecoration(labelText: 'Password', border: OutlineInputBorder())),
          if (error != null) Padding(padding: const EdgeInsets.only(top: 8),
            child: Text(error!, style: const TextStyle(color: Colors.red))),
          const SizedBox(height: 16),
          FilledButton(onPressed: loading ? null : login,
            child: Text(loading ? 'Please wait…' : 'Log in')),
        ],
      )),
    )),
  );
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}
class _HomePageState extends State<HomePage> {
  int index = 0;
  final titles = const ['Dashboard', 'Sales', 'Customers', 'Products', 'Collections'];
  @override
  Widget build(BuildContext context) {
    final pages = [const DashboardPage(), const SalesPage(), const CustomersPage(),
      const ProductsPage(), const CollectionsPage()];
    return Scaffold(
      appBar: AppBar(title: Text('5 Star · ${titles[index]}'),
        actions: [IconButton(tooltip: 'Sign out', onPressed: () => db.auth.signOut(),
          icon: const Icon(Icons.logout))]),
      body: pages[index],
      bottomNavigationBar: NavigationBar(selectedIndex: index,
        onDestinationSelected: (v) => setState(() => index = v),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.dashboard_outlined), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.point_of_sale), label: 'Sales'),
          NavigationDestination(icon: Icon(Icons.people_outline), label: 'Customers'),
          NavigationDestination(icon: Icon(Icons.inventory_2_outlined), label: 'Products'),
          NavigationDestination(icon: Icon(Icons.payments_outlined), label: 'Collections'),
        ]),
    );
  }
}

String money(num value) => '৳ ${value.toStringAsFixed(2)}';

class DashboardPage extends StatelessWidget {
  const DashboardPage({super.key});
  Future<Map<String, num>> totals() async {
    final sales = await db.from('sales').select('total');
    final collections = await db.from('collections').select('amount');
    final purchases = await db.from('sale_items').select('quantity,unit_cost,line_total');
    final totalSales = sales.fold<num>(0, (a, r) => a + (r['total'] as num));
    final totalCollections = collections.fold<num>(0, (a, r) => a + (r['amount'] as num));
    final cogs = purchases.fold<num>(0, (a, r) => a + ((r['quantity'] as num) * (r['unit_cost'] as num)));
    return {'sales': totalSales, 'collections': totalCollections, 'cogs': cogs,
      'gross': totalSales - cogs, 'due': totalSales - totalCollections};
  }
  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: totals(),
    builder: (context, snapshot) {
      if (snapshot.hasError) return Center(child: Text('Could not load dashboard: ${snapshot.error}'));
      if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
      final d = snapshot.data!;
      return RefreshIndicator(onRefresh: () async => (context as Element).markNeedsBuild(),
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Text('Business overview', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          Wrap(spacing: 12, runSpacing: 12, children: [
            metric('Total sales', d['sales']!),
            metric('Collections', d['collections']!),
            metric('Outstanding*', d['due']!),
            metric('Gross profit*', d['gross']!),
          ]),
          const SizedBox(height: 16),
          const Text('*Starter estimate. For accurate due and profit, reconcile opening balances, returns, discounts and invoice-level allocations.'),
        ]),
      );
    },
  );
}
Widget metric(String title, num value) => SizedBox(width: 155, child: Card(
  child: Padding(padding: const EdgeInsets.all(16), child: Column(
    crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title), const SizedBox(height: 8),
      Text(money(value), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
    ],
  )),
));

class SalesPage extends StatefulWidget {
  const SalesPage({super.key});
  @override
  State<SalesPage> createState() => _SalesPageState();
}
class _SalesPageState extends State<SalesPage> {
  final customerId = TextEditingController(), invoice = TextEditingController(), total = TextEditingController();
  String saleType = 'wholesale', payment = 'cash';
  String? message;
  Future<void> save() async {
    try {
      final member = await db.from('workspace_members').select('workspace_id')
        .eq('user_id', db.auth.currentUser!.id).single();
      await db.from('sales').insert({
        'workspace_id': member['workspace_id'], 'invoice_no': invoice.text.trim(),
        'customer_id': customerId.text.trim(), 'sale_type': saleType,
        'payment_type': payment, 'subtotal': num.parse(total.text),
        'total': num.parse(total.text), 'discount': 0,
        'created_by': db.auth.currentUser!.id,
      });
      setState(() => message = 'Invoice saved. Add invoice line items in the next workflow step.');
    } catch (e) { setState(() => message = 'Save failed: $e'); }
  }
  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(16), children: [
    const Text('New sales invoice', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
    const SizedBox(height: 12),
    TextField(controller: invoice, decoration: const InputDecoration(labelText: 'Invoice number')),
    TextField(controller: customerId, decoration: const InputDecoration(labelText: 'Customer ID (UUID)')),
    DropdownButtonFormField(value: saleType, decoration: const InputDecoration(labelText: 'Sales type'),
      items: const [DropdownMenuItem(value: 'wholesale', child: Text('Wholesale')),
        DropdownMenuItem(value: 'retail', child: Text('Retail'))],
      onChanged: (v) => setState(() => saleType = v!)),
    DropdownButtonFormField(value: payment, decoration: const InputDecoration(labelText: 'Payment terms'),
      items: const [DropdownMenuItem(value: 'cash', child: Text('Cash')),
        DropdownMenuItem(value: 'credit', child: Text('Credit')),
        DropdownMenuItem(value: 'partial', child: Text('Partial payment'))],
      onChanged: (v) => setState(() => payment = v!)),
    TextField(controller: total, keyboardType: TextInputType.number,
      decoration: const InputDecoration(labelText: 'Invoice total (৳)')),
    const SizedBox(height: 16),
    FilledButton(onPressed: save, child: const Text('Save invoice')),
    if (message != null) Text(message!),
  ]);
}

class CustomersPage extends StatelessWidget {
  const CustomersPage({super.key});
  @override
  Widget build(BuildContext context) => DataListPage(table: 'customers',
    title: 'Customers', columns: 'id,name,customer_type,phone');
}
class ProductsPage extends StatelessWidget {
  const ProductsPage({super.key});
  @override
  Widget build(BuildContext context) => DataListPage(table: 'products',
    title: 'Products', columns: 'id,name,sku,unit,retail_price,wholesale_price');
}
class CollectionsPage extends StatelessWidget {
  const CollectionsPage({super.key});
  @override
  Widget build(BuildContext context) => DataListPage(table: 'collections',
    title: 'Collections', columns: 'id,customer_id,amount,payment_method,collection_date');
}
class DataListPage extends StatelessWidget {
  final String table, title, columns;
  const DataListPage({super.key, required this.table, required this.title, required this.columns});
  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: db.from(table).select(columns).order('created_at', ascending: false).limit(100),
    builder: (context, snapshot) {
      if (snapshot.hasError) return Center(child: Text('Load error: ${snapshot.error}'));
      if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
      final rows = snapshot.data as List;
      if (rows.isEmpty) return Center(child: Text('No $title yet'));
      return ListView.builder(itemCount: rows.length, itemBuilder: (context, i) {
        final row = rows[i] as Map<String, dynamic>;
        return ListTile(title: Text(row['name']?.toString() ?? row['id'].toString()),
          subtitle: Text(row.entries.where((e) => e.key != 'id' && e.key != 'name')
            .map((e) => '${e.key}: ${e.value}').join(' · ')));
      });
    },
  );
}
