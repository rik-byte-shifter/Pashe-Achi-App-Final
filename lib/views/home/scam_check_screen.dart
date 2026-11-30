import 'package:flutter/material.dart';

import '../../core/app_colors.dart';
import '../../services/ai/assistant_context.dart';
import '../../services/ai/gemini_tools.dart';
import 'assistant_screen.dart';
import 'package:pashe_achi_app_project/l10n/l10n.dart';

class ScamCheckScreen extends StatefulWidget {
  const ScamCheckScreen({super.key});

  @override
  State<ScamCheckScreen> createState() => _ScamCheckScreenState();
}

class _ScamCheckScreenState extends State<ScamCheckScreen> {
  final _controller = TextEditingController();
  Map<String, dynamic>? _result;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    final text = _controller.text.trim();
    if (text.isEmpty) {
      setState(() {
        _result = null;
        _error = context.tr('Paste a message first.');
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _result = null;
    });
    final result = await checkScam(text);
    if (!mounted) return;
    setState(() {
      _result = result;
      _busy = false;
      if ((result['verdict']?.toString() ?? '').isEmpty) {
        _error = context.tr('Could not check this message. Try again.');
      }
    });
  }

  Color _verdictColor(String verdict) {
    switch (verdict) {
      case 'scam':
        return Colors.redAccent;
      case 'suspicious':
        return Colors.orangeAccent;
      case 'likely_ok':
        return Colors.greenAccent;
      default:
        return Colors.white70;
    }
  }

  @override
  Widget build(BuildContext context) {
    final verdict = _result?['verdict']?.toString() ?? '';
    final reasons = (_result?['reasons'] is List)
        ? (_result!['reasons'] as List).map((e) => e.toString()).join('\n• ')
        : (_result?['reasons']?.toString() ?? '');
    final advice = _result?['advice']?.toString() ?? '';
    final source = _result?['source']?.toString();

    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      appBar: AppBar(backgroundColor: AppColors.surfaceDark, title: Text(context.tr('Scam check'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            context.tr('Paste a message. Do not include your PIN or OTP. Nothing is saved.'),
            style: const TextStyle(color: Colors.white70),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            maxLines: 6,
            style: const TextStyle(color: Colors.white),
            decoration: InputDecoration(
              hintText: context.tr('Paste the SMS'),
              hintStyle: const TextStyle(color: Colors.white38),
              filled: true,
              fillColor: AppColors.surfaceCard,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
            ),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _busy ? null : _check,
            child: Text(_busy ? context.tr('Checking…') : context.tr('Check')),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () {
              final text = _controller.text.trim();
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => AssistantScreen(
                    launch: AssistantLaunchContext(
                      source: 'scam',
                      scamText: text.isEmpty ? null : text,
                      seedMessage: text.isEmpty
                          ? context.tr('Is this SMS a scam?')
                          : context.tr('Is this SMS a scam?'),
                      autoSendSeed: text.isNotEmpty,
                    ),
                  ),
                ),
              );
            },
            icon: const Icon(Icons.support_agent),
            label: Text(context.tr('Ask the safety assistant')),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(_error!, style: const TextStyle(color: Colors.orangeAccent)),
            ),
          if (_result == null && !_busy && _error == null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                context.tr('If the check is offline, do not trust the message. Never share a PIN.'),
                style: const TextStyle(color: Colors.white54),
              ),
            ),
          if (verdict.isNotEmpty) ...[
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.surfaceCard,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _verdictColor(verdict).withValues(alpha: 0.5)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    verdict.toUpperCase(),
                    style: TextStyle(
                      color: _verdictColor(verdict),
                      fontWeight: FontWeight.bold,
                      fontSize: 18,
                    ),
                  ),
                  if (advice.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(advice, style: const TextStyle(color: Colors.white)),
                  ],
                  if (reasons.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text('• $reasons', style: const TextStyle(color: Colors.white70)),
                  ],
                  if (source == 'local') ...[
                    const SizedBox(height: 8),
                    Text(
                      context.tr('Checked offline (local rules). Stay cautious.'),
                      style: const TextStyle(color: Colors.white54, fontSize: 12),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
