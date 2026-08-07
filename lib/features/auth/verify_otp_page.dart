// Validates the SMS OTP and signs users into the experience.
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pin_code_fields/pin_code_fields.dart';
import 'package:sms_autofill/sms_autofill.dart';
import '../../core/theme/widgets/primary_button.dart';
import '../../providers/providers.dart';

class VerifyOtpPage extends ConsumerStatefulWidget {
  const VerifyOtpPage({
    super.key,
    required this.verificationId,
    required this.phoneNumber,
    this.redirectTo,
  });

  final String verificationId;
  final String phoneNumber;
  final String? redirectTo;

  @override
  ConsumerState<VerifyOtpPage> createState() => _VerifyOtpPageState();
}

class _VerifyOtpPageState extends ConsumerState<VerifyOtpPage> with CodeAutoFill {
  final _otpController = TextEditingController();
  bool _loading = false;
  int _timeLeft = 90;
  int _resendCount = 0;
  static const int _maxResends = 2;
  Timer? _timer;
  late String _activeVerificationId;

  @override
  void initState() {
    super.initState();
    _activeVerificationId = widget.verificationId;
    listenForCode();
    _startTimer();
  }

  @override
  void dispose() {
    cancel();
    _timer?.cancel();
    _otpController.dispose();
    super.dispose();
  }

  void _startTimer() {
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_timeLeft == 0) {
        timer.cancel();
      } else {
        setState(() => _timeLeft--);
      }
    });
  }

  /// Extracts user-friendly error message from exception
  String _getOtpErrorMessage(dynamic error) {
    final errorString = error.toString().toLowerCase();
    
    if (errorString.contains('invalid-verification-code')) {
      return '❌ Invalid OTP code. Please check and try again.';
    } else if (errorString.contains('code-expired') || errorString.contains('session-expired')) {
      return '⏱️ OTP has expired. Please request a new one.';
    } else if (errorString.contains('too-many-requests')) {
      return '🔒 Too many attempts. Please try again in a few minutes.';
    } else if (errorString.contains('network')) {
      return '📡 Network error. Please check your internet and try again.';
    } else if (errorString.contains('invalid-phone-number')) {
      return '📞 Invalid phone number. Please try again.';
    } else if (errorString.contains('already-linked') || errorString.contains('already-registered')) {
      return '👤 This phone number is already in use. Please try again.';
    } else if (errorString.contains('user-disabled')) {
      return '🚫 This account has been disabled. Please contact support.';
    } else if (errorString.contains('operation-not-allowed')) {
      return '⚙️ Verification is currently unavailable. Please try again later.';
    } else {
      return '❌ Verification failed. Please try again.';
    }
  }

  @override
  void codeUpdated() {
    if (code != null) {
      _otpController.text = code!;
    }
  }

  Future<void> _verifyOtp() async {
    if (_otpController.text.length < 6) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter the complete 6-digit OTP'),
          backgroundColor: Colors.red,
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }
    setState(() => _loading = true);
    final auth = ref.read(authServiceProvider);
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    try {
      await auth.verifyOtp(_activeVerificationId, _otpController.text.trim());
      if (!context.mounted) return;
      messenger.showSnackBar(
        const SnackBar(
          content: Text('✓ OTP verified successfully! Welcome to Zudex'),
          backgroundColor: Colors.green,
          duration: Duration(seconds: 1),
        ),
      );
      final next = widget.redirectTo?.trim() ?? '';
      router.go(next.isNotEmpty ? next : '/home');
    } catch (error) {
      if (!context.mounted) return;
      _otpController.clear();
      String errorMessage = _getOtpErrorMessage(error);
      messenger.showSnackBar(
        SnackBar(
          content: Text(errorMessage),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 4),
        ),
      );
    } finally {
      if (context.mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _resendOtp() async {
    if (_resendCount >= _maxResends) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Resend limit reached. Please try again later.'),
          backgroundColor: Colors.orange,
          duration: Duration(seconds: 3),
        ),
      );
      return;
    }

    final auth = ref.read(authServiceProvider);
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _timeLeft = 90;
      _otpController.clear();
    });
    _timer?.cancel();
    _startTimer();
    try {
      final newVerificationId = await auth.sendOtp(widget.phoneNumber);
      if (!context.mounted) return;
      if (newVerificationId == 'auto-sign-in') {
        final next = widget.redirectTo?.trim() ?? '';
        GoRouter.of(context).go(next.isNotEmpty ? next : '/home');
        return;
      }
      setState(() => _resendCount++);
      _activeVerificationId = newVerificationId;
      messenger.showSnackBar(
        const SnackBar(
          content: Text('✓ New OTP sent successfully'),
          backgroundColor: Colors.green,
          duration: Duration(seconds: 2),
        ),
      );
    } catch (error) {
      if (!context.mounted) return;
      String errorMessage = _getOtpErrorMessage(error);
      messenger.showSnackBar(
        SnackBar(
          content: Text(errorMessage),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 4),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Verify OTP')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Enter the code sent to ${widget.phoneNumber}',
                style: Theme.of(context).textTheme.bodyLarge,
              ),
              const SizedBox(height: 24),
              PinCodeTextField(
                appContext: context,
                length: 6,
                controller: _otpController,
                keyboardType: TextInputType.number,
                animationType: AnimationType.fade,
                pinTheme: PinTheme(
                  shape: PinCodeFieldShape.box,
                  borderRadius: BorderRadius.circular(12),
                  fieldHeight: 50,
                  fieldWidth: 44,
                ),
                onChanged: (_) {},
              ),
              const SizedBox(height: 16),
              Text('Resend available in $_timeLeft seconds ($_resendCount/$_maxResends used)'),
              TextButton(
                onPressed: (_timeLeft == 0 && !_loading && _resendCount < _maxResends) ? _resendOtp : null,
                child: const Text('Resend OTP'),
              ),
              const Spacer(),
              PrimaryButton(
                label: 'Verify & Continue',
                isLoading: _loading,
                onPressed: _loading ? null : _verifyOtp,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
