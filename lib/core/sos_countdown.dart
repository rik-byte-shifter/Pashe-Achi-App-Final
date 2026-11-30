/// 3-second SOS arming countdown. Sending happens only when [tick] returns true.
class SosCountdown {
  int remaining;

  SosCountdown({this.remaining = 0});

  bool get isRunning => remaining > 0;

  void start([int from = 3]) {
    remaining = from;
  }

  /// Decrements one second. Returns true when the countdown finishes
  /// and the SOS should be sent.
  bool tick() {
    if (!isRunning) return false;
    if (remaining <= 1) {
      remaining = 0;
      return true;
    }
    remaining -= 1;
    return false;
  }

  void cancel() {
    remaining = 0;
  }
}
