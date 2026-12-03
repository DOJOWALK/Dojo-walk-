import 'package:flutter/material.dart';
import '../services/auth_service.dart';

const _loginOrange = Color(0xFFF47B20);
const _loginSlate = Color(0xFF475569);

class LoginPage extends StatefulWidget {
  const LoginPage({super.key, this.onSuccess, this.notice});
  final VoidCallback? onSuccess;
  final String? notice;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final email = TextEditingController();
  final password = TextEditingController();
  bool busy = false;
  bool obscure = true;
  String? error;

  Future<void> _login() async {
    if (busy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await AuthService.instance.login(email.text.trim(), password.text);
      if (!mounted) return;
      if (widget.onSuccess != null) {
        widget.onSuccess!();
      } else if (Navigator.canPop(context)) {
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        setState(() => error = e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  InputDecoration _fieldDecoration({
    required String label,
    required String hint,
    required IconData icon,
    Widget? suffix,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: Icon(icon, color: _loginSlate),
      suffixIcon: suffix,
      filled: true,
      fillColor: Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFF26313D)
          : const Color(0xFFF7F8FA),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 17),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: _loginSlate.withValues(alpha: 0.18)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: _loginSlate.withValues(alpha: 0.18)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: _loginOrange, width: 1.7),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(22, 22, 22, 28),
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  child: Column(
                    children: [
                      const Text(
                        'DOJO WALK',
                        style: TextStyle(
                          color: _loginOrange,
                          fontSize: 25,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.4,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        hi ? 'आपका पर्सनल वॉक मैनेजर' : 'Your personal walk manager',
                        style: theme.textTheme.bodySmall?.copyWith(color: _loginSlate),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 22),
                Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    color: theme.cardColor,
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(
                      color: dark ? Colors.white12 : const Color(0xFFE7EAF0),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: dark ? 0.10 : 0.045),
                        blurRadius: 22,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        hi ? 'वापसी पर स्वागत है!' : 'Welcome back!',
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: dark ? Colors.white : const Color(0xFF1F2937),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        hi ? 'जारी रखने के लिए अपने अकाउंट में लॉगिन करें।' : 'Sign in to continue to your workspace.',
                        style: theme.textTheme.bodyMedium?.copyWith(color: _loginSlate),
                      ),
                      if (widget.notice != null) ...[
                        const SizedBox(height: 15),
                        _MessagePanel(message: widget.notice!, isError: true),
                      ],
                      const SizedBox(height: 22),
                      TextField(
                        controller: email,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        autocorrect: false,
                        enableSuggestions: false,
                        decoration: _fieldDecoration(
                          label: hi ? 'ईमेल एड्रेस' : 'Email address',
                          hint: hi ? 'अपना ईमेल दर्ज करें' : 'Enter your email',
                          icon: Icons.mail_outline_rounded,
                        ),
                      ),
                      const SizedBox(height: 15),
                      TextField(
                        controller: password,
                        obscureText: obscure,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _login(),
                        decoration: _fieldDecoration(
                          label: hi ? 'पासवर्ड' : 'Password',
                          hint: hi ? 'अपना पासवर्ड दर्ज करें' : 'Enter your password',
                          icon: Icons.lock_outline_rounded,
                          suffix: IconButton(
                            tooltip: obscure ? (hi ? 'पासवर्ड दिखाएँ' : 'Show password') : (hi ? 'पासवर्ड छिपाएँ' : 'Hide password'),
                            icon: Icon(
                              obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                              color: _loginSlate,
                            ),
                            onPressed: () => setState(() => obscure = !obscure),
                          ),
                        ),
                      ),
                      if (error != null) ...[
                        const SizedBox(height: 14),
                        _MessagePanel(message: error!, isError: true),
                      ],
                      const SizedBox(height: 22),
                      SizedBox(
                        height: 54,
                        child: FilledButton.icon(
                          onPressed: busy ? null : _login,
                          style: FilledButton.styleFrom(
                            backgroundColor: _loginOrange,
                            foregroundColor: Colors.white,
                            disabledBackgroundColor: _loginOrange.withValues(alpha: 0.55),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                          ),
                          icon: busy
                              ? const SizedBox(
                                  width: 19,
                                  height: 19,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.login_rounded),
                          label: Text(busy ? (hi ? 'लॉगिन हो रहा है...' : 'Signing in...') : (hi ? 'लॉगिन करें' : 'Sign in')),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.verified_user_outlined, size: 17, color: _loginSlate),
                    const SizedBox(width: 7),
                    Flexible(
                      child: Text(
                        hi
                            ? 'आपका अकाउंट एडमिन द्वारा सुरक्षित रूप से बनाया जाता है।'
                            : 'Your account is securely managed by the administrator.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(color: _loginSlate),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  hi ? 'सार्वजनिक रजिस्ट्रेशन उपलब्ध नहीं है।' : 'Public registration is disabled.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: _loginSlate.withValues(alpha: 0.8),
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MessagePanel extends StatelessWidget {
  const _MessagePanel({required this.message, required this.isError});
  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final color = isError ? Theme.of(context).colorScheme.error : _loginSlate;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.22)),
      ),
      child: Text(
        message,
        style: TextStyle(color: color, fontWeight: FontWeight.w600),
      ),
    );
  }
}
