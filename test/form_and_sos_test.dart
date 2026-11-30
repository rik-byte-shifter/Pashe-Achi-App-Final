import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pashe_achi_app_project/core/form_validators.dart';
import 'package:pashe_achi_app_project/core/locale_controller.dart';
import 'package:pashe_achi_app_project/core/sos_countdown.dart';
import 'package:pashe_achi_app_project/widgets/sos_countdown_button.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({'app_language': 'en'});
    await LocaleController.instance.setLanguage('en');
  });

  test('login validators reject empty and short values', () {
    expect(validateLoginEmail(''), 'Email is required');
    expect(validateLoginEmail('not-an-email'), 'Enter a valid email');
    expect(validateLoginEmail('person@example.com'), isNull);
    expect(validateLoginPassword('123'), 'Password must be at least 6 characters');
    expect(validateLoginPassword('secret1'), isNull);
  });

  test('alert validators enforce the firestore length limits', () {
    expect(validateAlertTitle('  '), 'Please enter a title');
    expect(validateAlertTitle('a' * 121), isNotNull);
    expect(validateAlertTitle('Robbery nearby'), isNull);
    expect(validateAlertDescription(''), isNotNull);
    expect(validateAlertDescription('b' * 1001), isNotNull);
    expect(validateAlertLocation(null), isNotNull);
  });

  test('SOS countdown sends only if it is not cancelled', () {
    final countdown = SosCountdown();
    countdown.start();
    expect(countdown.tick(), isFalse);
    expect(countdown.remaining, 2);
    countdown.cancel();
    expect(countdown.tick(), isFalse);
    expect(countdown.isRunning, isFalse);

    final finished = SosCountdown()..start(1);
    expect(finished.tick(), isTrue);
  });

  testWidgets('SOS button starts and cancels', (tester) async {
    var starts = 0;
    var cancels = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SosCountdownButton(
            countdown: 0,
            isLoading: false,
            onStart: () => starts += 1,
            onCancel: () => cancels += 1,
          ),
        ),
      ),
    );
    await tester.tap(find.text('SEND SOS ALERT'));
    expect(starts, 1);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SosCountdownButton(
            countdown: 2,
            isLoading: false,
            onStart: () => starts += 1,
            onCancel: () => cancels += 1,
          ),
        ),
      ),
    );
    await tester.tap(find.text('CANCEL (2)'));
    expect(cancels, 1);
  });

  testWidgets('alert form shows validation errors', (tester) async {
    final formKey = GlobalKey<FormState>();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Form(
            key: formKey,
            child: Column(
              children: [
                TextFormField(validator: validateAlertTitle),
                TextFormField(validator: validateAlertDescription),
                TextFormField(validator: validateAlertLocation),
              ],
            ),
          ),
        ),
      ),
    );
    expect(formKey.currentState!.validate(), isFalse);
    await tester.pump();
    expect(find.text('Please enter a title'), findsOneWidget);
    expect(find.text('Please enter a description'), findsOneWidget);
    expect(find.text('Please enter a location'), findsOneWidget);
  });
}
