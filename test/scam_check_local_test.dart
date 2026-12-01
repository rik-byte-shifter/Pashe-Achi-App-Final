import 'package:flutter_test/flutter_test.dart';
import 'package:pashe_achi_app_project/services/ai/scam_check_local.dart';

void main() {
  test('bkash OTP request is scam', () {
    final r = checkScamLocal(
      'Your bKash account will close. Send OTP to 01700000000 now',
    );
    expect(r['verdict'], 'scam');
    expect(r['source'], 'local');
  });

  test('bangla money return trick is scam or suspicious', () {
    final r = checkScamLocal('ভুল করে টাকা চলে গেছে, পিন দিয়ে টাকা ফেরত পাঠান');
    expect(r['verdict'], anyOf('scam', 'suspicious'));
  });

  test('empty message is suspicious with advice', () {
    final r = checkScamLocal('');
    expect(r['verdict'], 'suspicious');
    expect((r['advice'] as String).isNotEmpty, isTrue);
  });

  test('real bKash cash-in receipt is likely_ok', () {
    final r = checkScamLocal(
      'Cash In Tk 2,000.00 from 01713906024 successful. Fee Tk 0.00. Balance Tk 2,034.61. TrxID DK735YVBVL at 07/11/2026 11:46. Download App: https://bKa.sh/8app',
    );
    expect(r['verdict'], 'likely_ok');
  });

  test('Shohoj payment receipt is likely_ok', () {
    final r = checkScamLocal(
      'Payment of Tk 380.00 to Shohoj Limited-1-RM46212 is successful. Balance Tk 39.61. TrxID DK5638S9GW at 05/11/2026 16:10',
    );
    expect(r['verdict'], 'likely_ok');
    expect(r['source'], 'local');
  });

  test('official bKash OTP delivery SMS is likely_ok', () {
    final r = checkScamLocal(
      'Do NOT share your OTP or PIN with anyone. Your bKash OTP for PAYMENT of Tk.760.00 to Bangladesh Railway is 627992. Expires in 2 min.',
    );
    expect(r['verdict'], 'likely_ok');
  });

  test('asking user to send OTP is still scam', () {
    final r = checkScamLocal(
      'Your bKash account will close. Send OTP to 01700000000 now',
    );
    expect(r['verdict'], 'scam');
  });

  test('official Banglalink balance & MyBL offer SMS are likely_ok', () {
    final r1 = checkScamLocal(
      'বাংলালিংক ও স্টারলিংকের সাথে কানেক্টেড থাকুন সবসময়, সবখানে। আপনার বর্তমান ব্যালেন্স ১০ টাকার কম। অনুগ্রহ করে রিচার্জ করুন। ইমারজেন্সি ব্যালেন্স ও দারুন সব অফার পেতে ডায়াল করুন *৫# অথবা ভিজিট MyBL অ্যাপ: https://mybl.digital/',
    );
    expect(r1['verdict'], 'likely_ok');

    final r2 = checkScamLocal(
      '🔥 ৳২০০: ১০ জিবি+১৫০ মিনিট-৩০ দিন\n🔥 ৳২০০: ১৫ জিবি-৩০ দিন\n\nশুধুমাত্র MyBL App (আমার অফার)-এ! 👆\nhttps://banglalink.net/cms/connect/plans/AMAR_OFFER',
    );
    expect(r2['verdict'], 'likely_ok');
  });
}
