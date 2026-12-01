import 'package:flutter/material.dart';
import '../../core/app_colors.dart';
import '../../core/auth_errors.dart';
import '../home/home_screen.dart';
import 'login_screen.dart';
import '../../services/auth_service.dart';
import '../../services/session_preferences_service.dart';
import '../../widgets/server_status_chip.dart';
import 'package:pashe_achi_app_project/l10n/l10n.dart';

class SignupScreen extends StatefulWidget {
  @override
  _SignupScreenState createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  String _passwordStrength = "";
  bool _isLoading = false;
  final AuthService _authService = AuthService();
  final SessionPreferencesService _sessionPrefs = SessionPreferencesService();

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  // Function to check password strength
  String checkPasswordStrength(String password) {
    if (password.isEmpty) {
      return "";
    }
    if (password.length < 6) {
      return "Too short";
    } else if (password.length < 8) {
      return "Weak";
    } else if (RegExp(r'^(?=.*[A-Z])(?=.*[a-z])(?=.*[0-9])(?=.*[!@#$%^&*()_+=<>?])').hasMatch(password)) {
      return "Strong";
    } else {
      return "Moderate";
    }
  }

  // Sign in with Google
  Future<void> _signInWithGoogle() async {
    if (_isLoading) return;
    setState(() => _isLoading = true);
    try {
      final result = await _authService.signInWithGoogle();
      if (result != null && mounted) {
        await _sessionPrefs.saveLoginPreference(
          rememberMe: true,
          email: result.email ?? '',
        );
        if (!mounted) return;
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (context) => const HomeScreen()),
          (route) => false,
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(localizedAuthError(e))),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  // Sign up with email and password
  Future<void> _signUpWithEmail() async {
    if (_isLoading) return;
    if (!_formKey.currentState!.validate()) {
      return;
    }

    try {
      setState(() => _isLoading = true);
      final result = await _authService.signUpWithEmailAndPassword(
        email: _emailController.text.trim(),
        password: _passwordController.text,
        name: _nameController.text.trim(),
      );

      if (result != null && mounted) {
        await _sessionPrefs.saveLoginPreference(
          rememberMe: true,
          email: _emailController.text.trim(),
        );
        if (!mounted) return;
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (context) => const HomeScreen()),
          (route) => false,
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(localizedAuthError(e))),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  String? _validateName(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Name is required';
    }
    if (value.trim().length < 2) {
      return 'Enter a valid name';
    }
    return null;
  }

  String? _validateEmail(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Email is required';
    }
    final emailRegex = RegExp(r'^[\w\.-]+@([\w-]+\.)+[\w-]{2,}$');
    if (!emailRegex.hasMatch(value.trim())) {
      return 'Enter a valid email';
    }
    return null;
  }

  String? _validatePassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Password is required';
    }
    if (value.length < 8) {
      return 'At least 8 characters required';
    }
    if (!RegExp(r'[a-z]').hasMatch(value) ||
        !RegExp(r'[A-Z]').hasMatch(value) ||
        !RegExp(r'[0-9]').hasMatch(value)) {
      return 'Include uppercase, lowercase, and a number';
    }
    return null;
  }

  String? _validateConfirmPassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Please confirm your password';
    }
    if (value != _passwordController.text) {
      return 'Passwords do not match';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 24),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
            const ServerStatusChip(),
            const SizedBox(height: 24),
            Text(context.tr('Create Account'),
              style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: Colors.white),
            ),
            const SizedBox(height: 10),
            Text(context.tr('Sign up to get started'),
              style: TextStyle(fontSize: 16, color: Colors.white70),
            ),
            const SizedBox(height: 30),

            TextFormField(
              controller: _nameController,
              textInputAction: TextInputAction.next,
              style: TextStyle(color: Colors.white),
              validator: _validateName,
              decoration: InputDecoration(
                labelText: context.tr('Full Name'),
                labelStyle: TextStyle(color: Colors.white70),
                prefixIcon: const Icon(Icons.person, color: Colors.white),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(height: 15),

            // Email TextField
            TextFormField(
              controller: _emailController,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              style: TextStyle(color: Colors.white),
              validator: _validateEmail,
              decoration: InputDecoration(
                labelText: context.tr('Email'),
                labelStyle: TextStyle(color: Colors.white70),
                prefixIcon: const Icon(Icons.email, color: Colors.white),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(height: 15),

            // Password TextField
            TextFormField(
              controller: _passwordController,
              obscureText: _obscurePassword,
              textInputAction: TextInputAction.next,
              validator: _validatePassword,
              style: TextStyle(color: Colors.white),
              onChanged: (password) {
                setState(() {
                  _passwordStrength = checkPasswordStrength(password);
                });
              },
              decoration: InputDecoration(
                labelText: context.tr('Password'),
                labelStyle: TextStyle(color: Colors.white70),
                prefixIcon: const Icon(Icons.lock, color: Colors.white),
                suffixIcon: IconButton(
                  icon: Icon(_obscurePassword ? Icons.visibility_off : Icons.visibility, color: Colors.white),
                  onPressed: () {
                    setState(() {
                      _obscurePassword = !_obscurePassword;
                    });
                  },
                ),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(height: 10),

            // Password Strength Indicator
            if (_passwordStrength.isNotEmpty)
              Text(
                "Strength: $_passwordStrength",
                style: TextStyle(
                  color: _passwordStrength == "Strong"
                      ? AppColors.success
                      : _passwordStrength == "Moderate"
                      ? AppColors.blueEnergy
                      : AppColors.neonPink,
                  fontWeight: FontWeight.bold,
                ),
              ),
            const SizedBox(height: 15),

            // Confirm Password TextField
            TextFormField(
              controller: _confirmPasswordController,
              obscureText: _obscureConfirmPassword,
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _signUpWithEmail(),
              validator: _validateConfirmPassword,
              style: TextStyle(color: Colors.white),
              decoration: InputDecoration(
                labelText: context.tr('Confirm Password'),
                labelStyle: TextStyle(color: Colors.white70),
                prefixIcon: const Icon(Icons.lock_outline, color: Colors.white),
                suffixIcon: IconButton(
                  icon: Icon(_obscureConfirmPassword ? Icons.visibility_off : Icons.visibility, color: Colors.white),
                  onPressed: () {
                    setState(() {
                      _obscureConfirmPassword = !_obscureConfirmPassword;
                    });
                  },
                ),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(height: 20),

            // Sign Up Button
            ElevatedButton(
              onPressed: _isLoading ? null : _signUpWithEmail,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                padding: const EdgeInsets.symmetric(vertical: 14),
                elevation: 10,
              ),
              child: Center(
                child: _isLoading
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                      )
                    : Text(context.tr('Sign Up'), style: TextStyle(fontSize: 18, color: Colors.white)),
              ),
            ),
            if (AuthService.googleSignInAvailable) ...[
            const SizedBox(height: 15),

            // Google Sign-In Button
            OutlinedButton(
              onPressed: _isLoading ? null : _signInWithGoogle,
              style: OutlinedButton.styleFrom(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                padding: const EdgeInsets.symmetric(vertical: 14),
                side: BorderSide(color: Colors.white70),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Image.asset(
                    "assets/images/google_logo.png",
                    height: 24,
                    errorBuilder: (_, __, ___) => const Icon(Icons.g_mobiledata, color: Colors.white, size: 28),
                  ),
                  const SizedBox(width: 10),
                  Text(context.tr('Continue with Google'), style: TextStyle(fontSize: 16, color: Colors.white)),
                ],
              ),
            ),
            ],
            const SizedBox(height: 15),

            // Already have an account?
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(context.tr('Already have an account?'), style: TextStyle(color: Colors.white70)),
                TextButton(
                  onPressed: () {
                    if (Navigator.canPop(context)) {
                      Navigator.pop(context);
                    } else {
                      Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => const LoginScreen()));
                    }
                  },
                  child: Text(context.tr('Login'), style: TextStyle(color: AppColors.accentLight)),
                ),
              ],
            ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
