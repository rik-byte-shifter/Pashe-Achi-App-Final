import 'package:flutter/material.dart';

import '../core/app_colors.dart';
import '../core/network/server_config.dart';
import '../l10n/l10n.dart';

/// Shows whether the backend is reachable and lets the user retry or change it.
class ServerStatusChip extends StatefulWidget {
  const ServerStatusChip({super.key});

  @override
  State<ServerStatusChip> createState() => _ServerStatusChipState();
}

class _ServerStatusChipState extends State<ServerStatusChip> {
  bool _checking = false;
  bool _ok = ServerConfig.lastCheckReachable;

  @override
  void initState() {
    super.initState();
    if (!_ok) _recheck(rediscover: false);
  }

  Future<void> _recheck({bool rediscover = true}) async {
    setState(() => _checking = true);
    final ok = rediscover ? await ServerConfig.resolve() : await ServerConfig.ping(ServerConfig.apiBase);
    if (!mounted) return;
    setState(() {
      _ok = ok;
      _checking = false;
    });
  }

  Future<void> _openDialog() async {
    final controller = TextEditingController(text: ServerConfig.root);
    final messenger = ScaffoldMessenger.of(context);
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr('Server')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.tr('Paste the address printed by start_demo.ps1, or tap Auto-detect.'),
              style: const TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: const InputDecoration(
                hintText: 'https://xxxx.trycloudflare.com',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, '__auto__'),
            child: Text(context.tr('Auto-detect')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: Text(context.tr('Connect')),
          ),
        ],
      ),
    );
    if (result == null || !mounted) return;
    if (result == '__auto__') {
      await _recheck();
    } else {
      setState(() => _checking = true);
      final ok = await ServerConfig.setManual(result);
      if (!mounted) return;
      setState(() {
        _ok = ok;
        _checking = false;
      });
      if (!ok) {
        messenger.showSnackBar(
          SnackBar(content: Text(L10n.t('That server did not respond. Check the address.'))),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = _checking
        ? Colors.amber
        : _ok
            ? AppColors.success
            : Colors.redAccent;
    final label = _checking
        ? context.tr('Connecting to server...')
        : _ok
            ? context.tr('Server connected')
            : context.tr('Server unreachable - tap to fix');
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: _checking ? null : _openDialog,
      onLongPress: _checking ? null : _recheck,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withValues(alpha: 0.5)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_checking)
              const SizedBox(width: 10, height: 10, child: CircularProgressIndicator(strokeWidth: 1.5))
            else
              Icon(Icons.circle, size: 10, color: color),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
