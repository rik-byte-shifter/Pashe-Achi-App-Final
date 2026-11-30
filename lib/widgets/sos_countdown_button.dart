import 'package:flutter/material.dart';

class SosCountdownButton extends StatelessWidget {
  final int countdown;
  final bool isLoading;
  final VoidCallback onStart;
  final VoidCallback onCancel;

  const SosCountdownButton({
    super.key,
    required this.countdown,
    required this.isLoading,
    required this.onStart,
    required this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    final running = countdown > 0;
    return SizedBox(
      width: double.infinity,
      height: 100,
      child: ElevatedButton(
        onPressed: isLoading ? null : (running ? onCancel : onStart),
        style: ElevatedButton.styleFrom(
          backgroundColor: running ? Colors.orange : Colors.red,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          elevation: 10,
        ),
        child: isLoading
            ? const CircularProgressIndicator(color: Colors.white)
            : Text(
                running ? 'CANCEL ($countdown)' : 'SEND SOS ALERT',
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
      ),
    );
  }
}
