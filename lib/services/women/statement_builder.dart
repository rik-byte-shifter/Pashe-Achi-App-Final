import 'dart:io';

import 'package:flutter/services.dart' show Uint8List;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';

String escapeStatement(String value) {
  return value.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('\n', '<br>');
}

class StatementDraft {
  StatementDraft({
    required this.when,
    required this.place,
    required this.description,
    this.accused = '',
    this.witnesses = '',
    this.evidence = const [],
  });

  final String when, place, description, accused, witnesses;
  final List<Map<String, dynamic>> evidence;
}

Future<File> buildStatementPdf(StatementDraft draft) async {
  final rows = draft.evidence.map((item) {
    final hash = (item['sha256'] as String?) ?? '';
    final prefix = hash.length > 16 ? hash.substring(0, 16) : hash;
    return '<tr><td>${escapeStatement('${item['kind']}')}</td><td>${escapeStatement('${item['createdAt']}')}</td><td style="font-family:monospace">${escapeStatement(prefix)}…</td></tr>';
  }).join();
  final html = '''
<html><body style="font-family: sans-serif; font-size: 13px; line-height: 1.5">
<h2>Incident statement (draft prepared on my phone)</h2>
<p><b>Date / time:</b> ${escapeStatement(draft.when)}<br><b>Place:</b> ${escapeStatement(draft.place)}</p>
<h3>What happened (in my words)</h3><p>${escapeStatement(draft.description)}</p>
${draft.accused.isEmpty ? '' : '<h3>Person(s) involved (if known)</h3><p>${escapeStatement(draft.accused)}</p>'}
${draft.witnesses.isEmpty ? '' : '<h3>Witnesses</h3><p>${escapeStatement(draft.witnesses)}</p>'}
${rows.isEmpty ? '' : '<h3>Evidence kept (SHA-256 prefix)</h3><table border="1" cellpadding="4" cellspacing="0"><tr><th>Type</th><th>Saved at (UTC)</th><th>Hash</th></tr>$rows</table>'}
<p style="color:#666">This is a draft to help me remember and explain. A lawyer, the helpline or police can advise how to file. This file stays on the phone until I choose to share it.</p>
</body></html>''';
  final Uint8List bytes = await Printing.convertHtml(format: PdfPageFormat.a4, html: html);
  final directory = await getApplicationDocumentsDirectory();
  final file = File('${directory.path}/statement_${DateTime.now().millisecondsSinceEpoch}.pdf');
  return file.writeAsBytes(bytes);
}
