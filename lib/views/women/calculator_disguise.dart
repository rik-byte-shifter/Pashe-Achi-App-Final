import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:math_expressions/math_expressions.dart';

import 'quick_exit.dart';
import 'package:pashe_achi_app_project/l10n/l10n.dart';

String hashPin(String code, String salt) => sha256.convert(utf8.encode('$salt:$code')).toString();

class PinStore {
  static const _storage = FlutterSecureStorage();

  static Future<void> setPins({required String unlock, required String duress}) async {
    if (unlock == duress) {
      throw ArgumentError('The two codes must be different');
    }
    final salt = base64Url.encode(List<int>.generate(16, (_) => Random.secure().nextInt(256)));
    await _storage.write(key: 'pin_salt', value: salt);
    await _storage.write(key: 'pin_unlock', value: hashPin(unlock, salt));
    await _storage.write(key: 'pin_duress', value: hashPin(duress, salt));
  }

  static Future<bool> enabled() async {
    try {
      return (await _storage.read(key: 'pin_unlock')) != null;
    } catch (_) {
      return false;
    }
  }

  static Future<String?> check(String code) async {
    final salt = await _storage.read(key: 'pin_salt') ?? '';
    final hash = hashPin(code, salt);
    if (hash == await _storage.read(key: 'pin_unlock')) return 'unlock';
    if (hash == await _storage.read(key: 'pin_duress')) return 'duress';
    return null;
  }

  static Future<void> clear() async {
    await _storage.delete(key: 'pin_salt');
    await _storage.delete(key: 'pin_unlock');
    await _storage.delete(key: 'pin_duress');
  }
}

class CalculatorDisguise extends StatefulWidget {
  const CalculatorDisguise({super.key, required this.onUnlock, required this.onDuress});

  final VoidCallback onUnlock;
  final Future<void> Function() onDuress;

  @override
  State<CalculatorDisguise> createState() => _CalculatorDisguiseState();
}

class _CalculatorDisguiseState extends State<CalculatorDisguise> {
  String _expr = '';
  String _display = '0';

  Future<void> _equals() async {
    final mode = await PinStore.check(_expr);
    if (mode == 'unlock') {
      widget.onUnlock();
      return;
    }
    if (mode == 'duress') {
      await widget.onDuress();
      return;
    }
    try {
      final expression = Parser().parse(_expr.replaceAll('×', '*').replaceAll('÷', '/'));
      final value = expression.evaluate(EvaluationType.REAL, ContextModel()) as double;
      setState(() {
        _display = value == value.roundToDouble() ? value.toInt().toString() : value.toStringAsFixed(4);
        _expr = '';
      });
    } catch (_) {
      setState(() {
        _display = 'Error';
        _expr = '';
      });
    }
  }

  void _tap(String key) {
    if (key == 'C') {
      setState(() {
        _expr = '';
        _display = '0';
      });
      return;
    }
    if (key == '=') {
      _equals();
      return;
    }
    setState(() {
      _expr += key;
      _display = _expr;
    });
  }

  @override
  Widget build(BuildContext context) {
    const keys = ['7', '8', '9', '÷', '4', '5', '6', '×', '1', '2', '3', '-', 'C', '0', '=', '+'];
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(children: [
          Expanded(
            child: Container(
              alignment: Alignment.bottomRight,
              padding: const EdgeInsets.all(24),
              child: Text(_display, style: const TextStyle(color: Colors.white, fontSize: 56), maxLines: 1),
            ),
          ),
          GridView.count(
            crossAxisCount: 4,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.all(12),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            children: [
              for (final key in keys)
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    shape: const CircleBorder(),
                    backgroundColor: '÷×-+= '.contains(key) ? Colors.orange : Colors.grey[850],
                  ),
                  onPressed: () => _tap(key),
                  child: Text(key, style: const TextStyle(fontSize: 26, color: Colors.white)),
                ),
            ],
          ),
        ]),
      ),
    );
  }
}

class PinSetupScreen extends StatefulWidget {
  const PinSetupScreen({super.key});

  @override
  State<PinSetupScreen> createState() => _PinSetupScreenState();
}

class _PinSetupScreenState extends State<PinSetupScreen> {
  final _unlock = TextEditingController();
  final _duress = TextEditingController();
  String? _error;

  Future<void> _save() async {
    final unlock = _unlock.text.trim();
    final duress = _duress.text.trim();
    if (!RegExp(r'^\d{4,6}$').hasMatch(unlock) || !RegExp(r'^\d{4,6}$').hasMatch(duress)) {
      setState(() => _error = 'Use 4 to 6 digits for each code.');
      return;
    }
    if (unlock == duress) {
      setState(() => _error = 'The two codes must be different.');
      return;
    }
    await PinStore.setPins(unlock: unlock, duress: duress);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(context.tr('Next time the app opens, it looks like a calculator. Your second code sends a silent SOS.')),
    ));
    Navigator.pop(context);
  }

  @override
  void dispose() {
    _unlock.dispose();
    _duress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return WomenScaffold(
      title: context.tr('Calculator lock'),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(context.tr('If someone forces you to open the app, type your second code and press equals. The app shows a weather screen and alerts your circle. The icon and name can still say Pashe Achi. Changing those is future work.'),
          ),
          const SizedBox(height: 12),
          TextField(controller: _unlock, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: context.tr('Unlock code'))),
          TextField(controller: _duress, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: context.tr('Second code'))),
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, style: const TextStyle(color: Colors.red))),
          const SizedBox(height: 16),
          FilledButton(onPressed: _save, child: Text(context.tr('Save codes'))),
          TextButton(onPressed: () async { await PinStore.clear(); if (context.mounted) Navigator.pop(context); }, child: Text(context.tr('Remove codes'))),
        ],
      ),
    );
  }
}
