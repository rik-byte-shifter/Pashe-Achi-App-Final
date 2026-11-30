import 'package:flutter_test/flutter_test.dart';
import 'package:pashe_achi_app_project/core/geo/geohash.dart';
import 'package:pashe_achi_app_project/features/support/support_flow.dart';
import 'package:pashe_achi_app_project/services/ai/moderation.dart';
import 'package:pashe_achi_app_project/services/women/evidence_vault.dart';
import 'package:pashe_achi_app_project/services/women/location_fuzz.dart';
import 'package:pashe_achi_app_project/views/women/calculator_disguise.dart';

void main() {
  test('stranger location stays inside the same geohash cell', () {
    const lat = 23.81;
    const lng = 90.41;
    final cell = GeoHash.decode(GeoHash.encode(lat, lng, precision: 6));
    final fuzzy = fuzzForStrangers(lat, lng);
    expect(fuzzy.lat, inInclusiveRange(cell.south - 0.003, cell.north + 0.003));
    expect(fuzzy.lng, inInclusiveRange(cell.west - 0.003, cell.east + 0.003));
    expect(fuzzy.lat, isNot(lat));
  });

  test('pin hashes change with the salt and the code', () {
    expect(hashPin('1234', 'a'), hashPin('1234', 'a'));
    expect(hashPin('1234', 'a'), isNot(hashPin('9999', 'a')));
    expect(hashPin('1234', 'a'), isNot(hashPin('1234', 'b')));
  });

  test('evidence chain breaks when an earlier hash changes', () {
    final first = evidenceChain('GENESIS', 'abc', 't1');
    final second = evidenceChain(first, 'def', 't2');
    expect(evidenceChain('GENESIS', 'changed', 't1'), isNot(first));
    expect(evidenceChain('other', 'def', 't2'), isNot(second));
  });

  test('naming a person is held', () {
    final decision = moderateText('A person named Karim was described in this report today');
    expect(decision.held, isTrue);
    expect(decision.reasons, contains('names a person'));
  });

  test('support copy does not blame or claim prevention', () {
    for (final node in kSupportFlow.values) {
      final blob = '${node.title['en']} ${node.body['en']} ${node.title['bn']} ${node.body['bn']}'.toLowerCase();
      expect(blob.contains("don't go out"), isFalse);
      expect(blob.contains('prevents rape'), isFalse);
      expect(blob.contains('you should not have'), isFalse);
    }
    expect(kSupportFlow['start']!.body['en'], contains('never your fault'));
    expect(kSupportFlow['now']!.body['en'], contains('999'));
    expect(kHelpline, '109');
  });
}
