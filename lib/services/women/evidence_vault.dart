import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:encrypt/encrypt.dart' as enc;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:geolocator/geolocator.dart';
import 'package:path_provider/path_provider.dart';

String evidenceChain(String previous, String hash, String timestamp) {
  return sha256.convert(utf8.encode('$previous|$hash|$timestamp')).toString();
}

class EvidenceItem {
  EvidenceItem(this.id, this.kind, this.sha256, this.createdAt, this.lat, this.lng, this.chain, this.note);
  final String id, kind, sha256, chain, note;
  final String createdAt;
  final double? lat, lng;

  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind,
        'sha256': sha256,
        'createdAt': createdAt,
        'lat': lat,
        'lng': lng,
        'chain': chain,
        'note': note,
      };
}

class EvidenceVault {
  static const _storage = FlutterSecureStorage();

  Future<Directory> _dir() async {
    final directory = Directory('${(await getApplicationDocumentsDirectory()).path}/vault');
    if (!await directory.exists()) await directory.create(recursive: true);
    return directory;
  }

  Future<enc.Key> _key() async {
    var stored = await _storage.read(key: 'vault_key');
    if (stored == null) {
      stored = base64Encode(enc.Key.fromSecureRandom(32).bytes);
      await _storage.write(key: 'vault_key', value: stored);
    }
    return enc.Key(base64Decode(stored));
  }

  Future<File> _manifest() async => File('${(await _dir()).path}/manifest.json');

  Future<List<Map<String, dynamic>>> items() async {
    final file = await _manifest();
    if (!await file.exists()) return [];
    return (jsonDecode(await file.readAsString()) as List).cast<Map<String, dynamic>>();
  }

  Future<EvidenceItem> add(File original, String kind, {String note = ''}) async {
    final bytes = await original.readAsBytes();
    final hash = sha256.convert(bytes).toString();
    Position? position;
    try {
      position = await Geolocator.getLastKnownPosition();
    } catch (_) {}

    final iv = enc.IV.fromSecureRandom(12);
    final aes = enc.Encrypter(enc.AES(await _key(), mode: enc.AESMode.gcm));
    final sealed = aes.encryptBytes(bytes, iv: iv).bytes;
    final id = DateTime.now().microsecondsSinceEpoch.toString();
    final directory = await _dir();
    await File('${directory.path}/$id.bin').writeAsBytes([...iv.bytes, ...sealed]);

    final list = await items();
    final previous = list.isEmpty ? 'GENESIS' : list.last['chain'] as String;
    final timestamp = DateTime.now().toUtc().toIso8601String();
    final chain = evidenceChain(previous, hash, timestamp);
    final item = EvidenceItem(id, kind, hash, timestamp, position?.latitude, position?.longitude, chain, note);
    list.add(item.toJson());
    await (await _manifest()).writeAsString(jsonEncode(list));
    try {
      await original.delete();
    } catch (_) {}
    return item;
  }

  Future<bool> verifyChain() async {
    var previous = 'GENESIS';
    for (final item in await items()) {
      final expect = evidenceChain(previous, item['sha256'] as String, item['createdAt'] as String);
      if (expect != item['chain']) return false;
      previous = item['chain'] as String;
    }
    return true;
  }

  Future<Uint8List> open(String id) async {
    final raw = await File('${(await _dir()).path}/$id.bin').readAsBytes();
    final iv = enc.IV(Uint8List.fromList(raw.sublist(0, 12)));
    final aes = enc.Encrypter(enc.AES(await _key(), mode: enc.AESMode.gcm));
    return Uint8List.fromList(aes.decryptBytes(enc.Encrypted(Uint8List.fromList(raw.sublist(12))), iv: iv));
  }
}
