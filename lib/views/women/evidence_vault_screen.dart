import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:share_plus/share_plus.dart';

import '../../services/women/evidence_vault.dart';
import 'quick_exit.dart';
import 'package:pashe_achi_app_project/l10n/l10n.dart';

class EvidenceVaultScreen extends StatefulWidget {
  const EvidenceVaultScreen({super.key});

  @override
  State<EvidenceVaultScreen> createState() => _EvidenceVaultScreenState();
}

class _EvidenceVaultScreenState extends State<EvidenceVaultScreen> {
  final _vault = EvidenceVault();
  final _recorder = AudioRecorder();
  bool _recording = false;
  List<Map<String, dynamic>> _items = [];
  bool? _intact;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final items = await _vault.items();
    final intact = await _vault.verifyChain();
    if (mounted) setState(() { _items = items; _intact = intact; });
  }

  Future<void> _addFile(File file, String kind, {String note = ''}) async {
    await _vault.add(file, kind, note: note);
    await _reload();
  }

  Future<void> _share(String id, String kind) async {
    final bytes = await _vault.open(id);
    final directory = await getTemporaryDirectory();
    final file = File('${directory.path}/evidence_$id${kind == 'audio' ? '.m4a' : kind == 'note' ? '.txt' : '.jpg'}');
    await file.writeAsBytes(bytes);
    await SharePlus.instance.share(ShareParams(files: [XFile(file.path)], text: 'Shared because I chose to. Ask a lawyer or 109 how to use this.'));
  }

  @override
  void dispose() {
    _recorder.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return WomenScaffold(
      title: context.tr('Evidence vault'),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(context.tr('Files stay on this phone, encrypted. A hash chain shows if an earlier item was changed. That is not a promise a court will accept it. Ask a lawyer or the 109 helpline how to use it. A phone an abuser can unlock can still be a risk, which is why this sits behind the calculator lock and a hidden preview.'),
        ),
        Text(_intact == null ? '' : _intact! ? 'Chain check: no entry was edited or removed.' : 'Chain check: a later link no longer matches.'),
        Wrap(spacing: 8, children: [
          OutlinedButton(
            onPressed: () async {
              final image = await ImagePicker().pickImage(source: ImageSource.camera);
              if (image != null) await _addFile(File(image.path), 'photo');
            },
            child: Text(context.tr('Photo')),
          ),
          OutlinedButton(
            onPressed: () async {
              if (_recording) {
                final path = await _recorder.stop();
                setState(() => _recording = false);
                if (path != null) await _addFile(File(path), 'audio');
                return;
              }
              if (!await _recorder.hasPermission()) return;
              final directory = await getTemporaryDirectory();
              await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc), path: '${directory.path}/rec_${DateTime.now().millisecondsSinceEpoch}.m4a');
              setState(() => _recording = true);
            },
            child: Text(_recording ? 'Stop recording' : 'Record audio'),
          ),
          OutlinedButton(
            onPressed: () async {
              final controller = TextEditingController();
              final note = await showDialog<String>(
                context: context,
                builder: (context) => AlertDialog(
                  title: Text(context.tr('Note')),
                  content: TextField(controller: controller, maxLines: 4),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('Cancel'))),
                    FilledButton(onPressed: () => Navigator.pop(context, controller.text), child: Text(context.tr('Save'))),
                  ],
                ),
              );
              if (note == null || note.trim().isEmpty) return;
              final directory = await getTemporaryDirectory();
              final file = File('${directory.path}/note.txt');
              await file.writeAsString(note);
              await _addFile(file, 'note', note: note);
            },
            child: Text(context.tr('Text note')),
          ),
        ]),
        if (_recording) Text(context.tr('Recording. This indicator stays visible until you stop.')),
        for (final item in _items)
          ListTile(
            title: Text('${item['kind']} · ${(item['sha256'] as String).substring(0, 8)}'),
            subtitle: Text(item['createdAt'] as String),
            trailing: TextButton(onPressed: () => _share(item['id'] as String, item['kind'] as String), child: Text(context.tr('Share'))),
          ),
      ]),
    );
  }
}
