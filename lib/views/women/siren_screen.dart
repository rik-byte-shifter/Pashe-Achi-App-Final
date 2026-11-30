import 'package:flutter/material.dart';

import '../../services/women/siren_service.dart';
import 'quick_exit.dart';
import 'package:pashe_achi_app_project/l10n/l10n.dart';

class SirenScreen extends StatefulWidget {
  const SirenScreen({super.key});

  @override
  State<SirenScreen> createState() => _SirenScreenState();
}

class _SirenScreenState extends State<SirenScreen> {
  final _siren = SirenService();

  @override
  void dispose() {
    _siren.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return WomenScaffold(
      title: context.tr('Siren'),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(children: [
          Text(context.tr('A loud alarm can deter someone or make a situation worse. It starts only when you tap, and it never starts by itself.')),
          const Spacer(),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(72), backgroundColor: _siren.on ? Colors.grey : Colors.red),
            onPressed: () async {
              if (_siren.on) {
                await _siren.stop();
              } else {
                await _siren.start();
              }
              if (mounted) setState(() {});
            },
            child: Text(_siren.on ? 'Stop' : 'Start siren and light'),
          ),
        ]),
      ),
    );
  }
}
