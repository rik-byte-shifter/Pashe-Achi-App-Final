import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../services/ai/gemini_assistant.dart';
import '../../services/ai/moderation.dart';
import '../../services/women/evidence_vault.dart';
import '../../services/women/statement_builder.dart';
import 'quick_exit.dart';
import 'package:pashe_achi_app_project/l10n/l10n.dart';

class StatementScreen extends StatefulWidget {
  const StatementScreen({super.key});

  @override
  State<StatementScreen> createState() => _StatementScreenState();
}

class _StatementScreenState extends State<StatementScreen> {
  final _when = TextEditingController();
  final _place = TextEditingController();
  final _what = TextEditingController();
  final _who = TextEditingController();
  final _witnesses = TextEditingController();
  bool _improve = false;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((prefs) {
      _when.text = prefs.getString('statement_when') ?? '';
      _place.text = prefs.getString('statement_place') ?? '';
      _what.text = prefs.getString('statement_what') ?? '';
      _who.text = prefs.getString('statement_who') ?? '';
      _witnesses.text = prefs.getString('statement_witnesses') ?? '';
      if (mounted) setState(() {});
    });
  }

  Future<void> _saveDraft() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('statement_when', _when.text);
    await prefs.setString('statement_place', _place.text);
    await prefs.setString('statement_what', _what.text);
    await prefs.setString('statement_who', _who.text);
    await prefs.setString('statement_witnesses', _witnesses.text);
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.tr('Draft saved on this phone.'))));
  }

  Future<void> _pdf() async {
    var description = _what.text;
    if (_improve) {
      final moderation = moderateText(description);
      if (moderation.held) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Remove ${moderation.reasons.join(', ')} before using the optional helper.')));
        return;
      }
      final reply = await GeminiAssistant.instance.askSupport(
        'Rewrite this statement more clearly. Do not add facts. Do not add names. Text: $description',
      );
      description = reply.text;
    }
    final evidence = await EvidenceVault().items();
    final file = await buildStatementPdf(StatementDraft(
      when: _when.text,
      place: _place.text,
      description: description,
      accused: _who.text,
      witnesses: _witnesses.text,
      evidence: evidence,
    ));
    await Printing.sharePdf(bytes: await file.readAsBytes(), filename: 'statement.pdf');
  }

  @override
  void dispose() {
    for (final controller in [_when, _place, _what, _who, _witnesses]) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return WomenScaffold(
      title: context.tr('Statement draft'),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(context.tr('Nothing is uploaded. Share only if you choose to. This is a draft, not a filed case.')),
        TextField(controller: _when, decoration: InputDecoration(labelText: context.tr('Date and time'))),
        TextField(controller: _place, decoration: InputDecoration(labelText: context.tr('Place'))),
        TextField(controller: _what, decoration: InputDecoration(labelText: context.tr('What happened, in your words')), maxLines: 5),
        TextField(controller: _who, decoration: InputDecoration(labelText: context.tr('Person involved, if you want to include them'))),
        TextField(controller: _witnesses, decoration: InputDecoration(labelText: context.tr('Witnesses'))),
        SwitchListTile(
          value: _improve,
          onChanged: (value) => setState(() => _improve = value),
          title: Text(context.tr('Improve the wording with AI')),
          subtitle: Text(context.tr('Off by default. The text would leave the phone. Remove names, phone numbers, and ID numbers first.')),
        ),
        FilledButton(onPressed: _saveDraft, child: Text(context.tr('Save draft'))),
        OutlinedButton(onPressed: _pdf, child: Text(context.tr('Make PDF and share'))),
      ]),
    );
  }
}
