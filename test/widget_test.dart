import 'package:flutter_test/flutter_test.dart';
import 'package:pashe_achi_app_project/core/phone_hash.dart';

void main() {
  test('phone hash ignores formatting', () {
    expect(phoneHash('+880 1712-000000'), phoneHash('8801712000000'));
    expect(phoneHash(''), isEmpty);
  });
}
