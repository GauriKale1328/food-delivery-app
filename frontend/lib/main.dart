import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

// Relative URL: Nginx proxies /api/ to the backend replicas.
const String apiBase = '/api';

void main() => runApp(const App());

class App extends StatelessWidget {
  const App({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Food Delivery',
        theme: ThemeData(colorSchemeSeed: Colors.deepOrange, useMaterial3: true),
        home: const OrdersPage(),
      );
}

class OrdersPage extends StatefulWidget {
  const OrdersPage({super.key});
  @override
  State<OrdersPage> createState() => _OrdersPageState();
}

class _OrdersPageState extends State<OrdersPage> {
  final _name = TextEditingController();
  final _item = TextEditingController();
  final _qty = TextEditingController(text: '1');
  final _addr = TextEditingController();
  List<dynamic> _orders = [];
  String _msg = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await http.get(Uri.parse('$apiBase/orders'));
      setState(() => _orders = jsonDecode(r.body) as List<dynamic>);
    } catch (e) {
      setState(() => _msg = 'Cannot reach backend: $e');
    }
  }

  Future<void> _place() async {
    try {
      final r = await http.post(
        Uri.parse('$apiBase/orders'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'customer_name': _name.text,
          'item': _item.text,
          'quantity': int.tryParse(_qty.text) ?? 1,
          'address': _addr.text,
        }),
      );
      if (r.statusCode == 201) {
        final o = jsonDecode(r.body);
        setState(() => _msg = 'Order saved! Handled by backend container: ${o['served_by']}');
        _item.clear();
        await _load();
      } else {
        setState(() => _msg = 'Error: ${r.body}');
      }
    } catch (e) {
      setState(() => _msg = 'Cannot reach backend: $e');
    }
  }

  Widget _field(TextEditingController c, String label) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: TextField(
          controller: c,
          decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Food Delivery'), actions: [
        IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
      ]),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: ListView(padding: const EdgeInsets.all(16), children: [
            _field(_name, 'Customer name'),
            _field(_item, 'Food item'),
            _field(_qty, 'Quantity'),
            _field(_addr, 'Delivery address'),
            FilledButton(onPressed: _place, child: const Text('Place order')),
            if (_msg.isNotEmpty)
              Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Text(_msg)),
            const Divider(height: 32),
            Text('Orders (${_orders.length})', style: Theme.of(context).textTheme.titleLarge),
            ..._orders.map((o) => Card(
                  child: ListTile(
                    leading: const Icon(Icons.fastfood),
                    title: Text('${o['quantity']} x ${o['item']} — ${o['customer_name']}'),
                    subtitle: Text('${o['address']}\nStatus: ${o['status']} | backend: ${o['served_by']}'),
                    isThreeLine: true,
                  ),
                )),
          ]),
        ),
      ),
    );
  }
}
