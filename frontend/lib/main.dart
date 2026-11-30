import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

// Relative URL: Nginx proxies /api/ to the backend replicas.
const String api = '/api';
const Color brand = Color(0xFFE23744);

void main() => runApp(const FoodApp());

class FoodApp extends StatelessWidget {
  const FoodApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'FoodExpress',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorSchemeSeed: brand,
          useMaterial3: true,
          scaffoldBackgroundColor: const Color(0xFFF6F6F8),
        ),
        home: const Shell(),
      );
}

class MenuItem {
  final String id, name, desc, category, emoji;
  final int price;
  MenuItem.fromJson(Map<String, dynamic> j)
      : id = j['id'] as String,
        name = j['name'] as String,
        desc = j['description'] as String,
        category = j['category'] as String,
        emoji = j['emoji'] as String,
        price = j['price'] as int;
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int tab = 0;
  bool loading = true;
  bool placing = false;
  String? error;
  String category = 'All';
  List<MenuItem> menu = [];
  List<dynamic> orders = [];
  final Map<String, int> cart = {};
  Timer? timer;

  final nameC = TextEditingController();
  final phoneC = TextEditingController();
  final addressC = TextEditingController();

  static const int deliveryFee = 30;

  @override
  void initState() {
    super.initState();
    loadMenu();
    loadOrders();
    timer = Timer.periodic(const Duration(seconds: 5), (_) => loadOrders());
  }

  @override
  void dispose() {
    timer?.cancel();
    nameC.dispose();
    phoneC.dispose();
    addressC.dispose();
    super.dispose();
  }

  Future<void> loadMenu() async {
    try {
      final r = await http.get(Uri.parse('$api/menu'));
      final list = (jsonDecode(utf8.decode(r.bodyBytes)) as List)
          .map((e) => MenuItem.fromJson(e as Map<String, dynamic>))
          .toList();
      if (!mounted) return;
      setState(() {
        menu = list;
        loading = false;
        error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        loading = false;
        error = 'Cannot reach the server. Please try again.';
      });
    }
  }

  Future<void> loadOrders() async {
    try {
      final r = await http.get(Uri.parse('$api/orders'));
      final list = jsonDecode(utf8.decode(r.bodyBytes)) as List;
      if (!mounted) return;
      setState(() => orders = list);
    } catch (_) {}
  }

  int get subtotal {
    int s = 0;
    cart.forEach((id, q) {
      final m = menu.where((x) => x.id == id);
      if (m.isNotEmpty) s += m.first.price * q;
    });
    return s;
  }

  int get cartCount => cart.values.fold(0, (a, b) => a + b);

  void change(String id, int d) => setState(() {
        final n = (cart[id] ?? 0) + d;
        if (n <= 0) {
          cart.remove(id);
        } else {
          cart[id] = n;
        }
      });

  void snack(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> placeOrder() async {
    if (nameC.text.trim().isEmpty ||
        phoneC.text.trim().length < 10 ||
        addressC.text.trim().isEmpty) {
      snack('Please enter your name, a 10-digit phone and address');
      return;
    }
    setState(() => placing = true);
    try {
      final r = await http.post(
        Uri.parse('$api/orders'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'customer_name': nameC.text.trim(),
          'phone': phoneC.text.trim(),
          'address': addressC.text.trim(),
          'items': cart.entries
              .map((e) => {'item_id': e.key, 'qty': e.value})
              .toList(),
        }),
      );
      if (r.statusCode == 201) {
        setState(() {
          cart.clear();
          tab = 2;
        });
        await loadOrders();
        snack('Order placed successfully!');
      } else {
        snack('Could not place the order. Please try again.');
      }
    } catch (_) {
      snack('Network error. Please try again.');
    }
    if (mounted) setState(() => placing = false);
  }

  // ---------- reusable widgets ----------
  Widget qtyControl(String id) {
    final q = cart[id] ?? 0;
    if (q == 0) {
      return OutlinedButton(
        onPressed: () => change(id, 1),
        style: OutlinedButton.styleFrom(
          foregroundColor: brand,
          side: const BorderSide(color: brand),
        ),
        child: const Text('ADD'),
      );
    }
    return Container(
      decoration: BoxDecoration(
          color: brand, borderRadius: BorderRadius.circular(20)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        IconButton(
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.remove, color: Colors.white, size: 18),
          onPressed: () => change(id, -1),
        ),
        Text('$q',
            style: const TextStyle(
                color: Colors.white, fontWeight: FontWeight.bold)),
        IconButton(
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.add, color: Colors.white, size: 18),
          onPressed: () => change(id, 1),
        ),
      ]),
    );
  }

  Widget emojiBox(String e, {double size = 72}) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: const Color(0xFFFFF1E6),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(e, style: TextStyle(fontSize: size * 0.5)),
      );

  Widget menuTile(MenuItem m) => Card(
        elevation: 0,
        color: Colors.white,
        margin: const EdgeInsets.only(bottom: 12),
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            emojiBox(m.emoji),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(m.name,
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 16)),
                    const SizedBox(height: 2),
                    Text(m.desc,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: Colors.grey.shade600, fontSize: 12)),
                    const SizedBox(height: 6),
                    Text('₹${m.price}',
                        style:
                            const TextStyle(fontWeight: FontWeight.w700)),
                  ]),
            ),
            const SizedBox(width: 8),
            qtyControl(m.id),
          ]),
        ),
      );

  Widget emptyState(String emoji, String text, String button, int goTo) =>
      Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(emoji, style: const TextStyle(fontSize: 64)),
          const SizedBox(height: 8),
          Text(text,
              style:
                  const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () => setState(() => tab = goTo),
            style: FilledButton.styleFrom(backgroundColor: brand),
            child: Text(button),
          ),
        ]),
      );

  // ---------- pages ----------
  Widget menuPage() {
    final cats = ['All', ...{...menu.map((m) => m.category)}];
    final items =
        menu.where((m) => category == 'All' || m.category == category).toList();
    return ListView(padding: const EdgeInsets.all(16), children: [
      Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
              colors: [Color(0xFFE23744), Color(0xFFFF7A45)]),
          borderRadius: BorderRadius.circular(20),
        ),
        child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Hungry? 😋',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 26,
                      fontWeight: FontWeight.w800)),
              SizedBox(height: 4),
              Text('Fresh food delivered to your door in minutes.',
                  style: TextStyle(color: Colors.white)),
            ]),
      ),
      const SizedBox(height: 16),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: cats
              .map((c) => Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(c),
                      selected: category == c,
                      selectedColor: brand,
                      labelStyle: TextStyle(
                          color: category == c ? Colors.white : Colors.black87),
                      onSelected: (_) => setState(() => category = c),
                    ),
                  ))
              .toList(),
        ),
      ),
      const SizedBox(height: 16),
      ...items.map(menuTile),
      const SizedBox(height: 70),
    ]);
  }

  Widget billRow(String a, String b, {bool bold = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(a,
              style: TextStyle(
                  fontWeight: bold ? FontWeight.w800 : FontWeight.normal)),
          Text(b,
              style: TextStyle(
                  fontWeight: bold ? FontWeight.w800 : FontWeight.normal)),
        ]),
      );

  Widget field(TextEditingController c, String label, IconData icon,
          {TextInputType? type, int lines = 1}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
          controller: c,
          keyboardType: type,
          maxLines: lines,
          decoration: InputDecoration(
            labelText: label,
            prefixIcon: Icon(icon),
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none),
          ),
        ),
      );

  Widget cartPage() {
    if (cart.isEmpty) {
      return emptyState('🛒', 'Your cart is empty', 'Browse menu', 0);
    }
    final total = subtotal + deliveryFee;
    final lines = cart.entries.where((e) => menu.any((m) => m.id == e.key));
    return ListView(padding: const EdgeInsets.all(16), children: [
      const Text('Your order',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
      const SizedBox(height: 10),
      ...lines.map((e) {
        final m = menu.firstWhere((x) => x.id == e.key);
        return Card(
          elevation: 0,
          color: Colors.white,
          margin: const EdgeInsets.only(bottom: 8),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14)),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(children: [
              emojiBox(m.emoji, size: 48),
              const SizedBox(width: 10),
              Expanded(
                  child: Text(m.name,
                      style: const TextStyle(fontWeight: FontWeight.w600))),
              qtyControl(m.id),
              const SizedBox(width: 10),
              SizedBox(
                  width: 60,
                  child: Text('₹${m.price * e.value}',
                      textAlign: TextAlign.right,
                      style: const TextStyle(fontWeight: FontWeight.w700))),
            ]),
          ),
        );
      }),
      const SizedBox(height: 8),
      Card(
        elevation: 0,
        color: Colors.white,
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(children: [
            billRow('Item total', '₹$subtotal'),
            billRow('Delivery fee', '₹$deliveryFee'),
            const Divider(),
            billRow('To pay', '₹$total', bold: true),
          ]),
        ),
      ),
      const SizedBox(height: 16),
      const Text('Delivery details',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
      const SizedBox(height: 10),
      field(nameC, 'Full name', Icons.person),
      field(phoneC, 'Phone number', Icons.phone, type: TextInputType.phone),
      field(addressC, 'Delivery address', Icons.location_on, lines: 2),
      const SizedBox(height: 6),
      FilledButton(
        onPressed: placing ? null : placeOrder,
        style: FilledButton.styleFrom(
            backgroundColor: brand,
            minimumSize: const Size.fromHeight(52),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14))),
        child: placing
            ? const SizedBox(
                height: 22,
                width: 22,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: Colors.white))
            : Text('Place order  •  ₹$total',
                style: const TextStyle(fontSize: 16)),
      ),
    ]);
  }

  Widget ordersPage() {
    if (orders.isEmpty) {
      return emptyState('📦', 'No orders yet', 'Order now', 0);
    }
    return RefreshIndicator(
      onRefresh: loadOrders,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Your orders',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          ...orders.map((o) => orderCard(o as Map<String, dynamic>)),
        ],
      ),
    );
  }

  Widget orderCard(Map<String, dynamic> o) {
    const steps = ['PLACED', 'PREPARING', 'OUT_FOR_DELIVERY', 'DELIVERED'];
    const labels = {
      'PLACED': 'Order placed',
      'PREPARING': 'Preparing your food',
      'OUT_FOR_DELIVERY': 'Out for delivery',
      'DELIVERED': 'Delivered',
    };
    final status = (o['status'] ?? 'PLACED').toString();
    final idx = steps.indexOf(status) < 0 ? 0 : steps.indexOf(status);
    final done = idx == 3;
    final color = done ? Colors.green : Colors.orange.shade800;
    final id = (o['id'] ?? '').toString();
    final shortId = id.length > 6 ? id.substring(id.length - 6) : id;
    final items = (o['items'] as List?) ?? [];
    String time = '';
    try {
      final t = DateTime.parse(o['created_at'].toString()).toLocal();
      time =
          '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    } catch (_) {}

    return Card(
      elevation: 0,
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text('Order #$shortId',
                style: const TextStyle(
                    fontWeight: FontWeight.w800, fontSize: 16)),
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                  color: color.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(20)),
              child: Text(labels[status] ?? status,
                  style: TextStyle(
                      color: color,
                      fontWeight: FontWeight.w700,
                      fontSize: 12)),
            ),
          ]),
          const SizedBox(height: 4),
          Text('${o['customer_name']}  •  $time',
              style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: (idx + 1) / 4,
              minHeight: 6,
              color: done ? Colors.green : brand,
              backgroundColor: Colors.grey.shade200,
            ),
          ),
          const SizedBox(height: 10),
          ...items.map<Widget>((it) => Text('${it['qty']} × ${it['name']}')),
          const Divider(height: 20),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text('Total  ₹${o['total']}',
                style: const TextStyle(fontWeight: FontWeight.w800)),
            Text('served by ${o['served_by']}',
                style: TextStyle(color: Colors.grey.shade500, fontSize: 11)),
          ]),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget body;
    if (loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (error != null && menu.isEmpty) {
      body = Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('😕', style: TextStyle(fontSize: 56)),
          Text(error!),
          const SizedBox(height: 12),
          FilledButton(onPressed: loadMenu, child: const Text('Retry')),
        ]),
      );
    } else {
      body = tab == 0 ? menuPage() : (tab == 1 ? cartPage() : ordersPage());
    }

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: const Text('🍴 FoodExpress',
            style: TextStyle(color: brand, fontWeight: FontWeight.w800)),
      ),
      body: Center(
        child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720), child: body),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        destinations: [
          const NavigationDestination(
              icon: Icon(Icons.restaurant_menu), label: 'Menu'),
          NavigationDestination(
            icon: Badge(
              label: Text('$cartCount'),
              isLabelVisible: cartCount > 0,
              child: const Icon(Icons.shopping_cart),
            ),
            label: 'Cart',
          ),
          const NavigationDestination(
              icon: Icon(Icons.receipt_long), label: 'Orders'),
        ],
      ),
    );
  }
}
