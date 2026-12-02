import 'package:flutter/material.dart';
import '../services/auth_service.dart';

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
  bool busy = false, obscure = true;
  VoidCallback? onSuccess;
  String? error;

  Future<void> _login() async {
    if (busy) return;
    setState(() { busy = true; error = null; });
    try {
      await AuthService.instance.login(email.text, password.text);
      if (mounted) {
        if (widget.onSuccess != null) widget.onSuccess!();
        else if (Navigator.canPop(context)) Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) setState(() => error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }
  @override
  void dispose() { email.dispose(); password.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    return Scaffold(
      appBar: AppBar(title: Text(hi ? 'DOJO WALK Login' : 'DOJO WALK Login')),
      body: ListView(padding: const EdgeInsets.all(24), children: [
        const SizedBox(height: 24),
        const Icon(Icons.shield_outlined, size: 64, color: Color(0xFFF47B20)),
        const SizedBox(height: 16),
        Text(hi ? 'अपने अकाउंट में लॉगिन करें' : 'Sign in to your account',
          textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge),
        if (widget.notice != null) ...[
          const SizedBox(height: 12),
          Text(widget.notice!, textAlign: TextAlign.center,
            style: TextStyle(color: Theme.of(context).colorScheme.error, fontWeight: FontWeight.w600)),
        ],
        const SizedBox(height: 24),
        TextField(controller: email, keyboardType: TextInputType.emailAddress,
          autocorrect: false, decoration: InputDecoration(labelText: hi ? 'ईमेल' : 'Email', border: const OutlineInputBorder())),
        const SizedBox(height: 14),
        TextField(controller: password, obscureText: obscure,
          decoration: InputDecoration(labelText: hi ? 'पासवर्ड' : 'Password',
            border: const OutlineInputBorder(),
            suffixIcon: IconButton(icon: Icon(obscure ? Icons.visibility : Icons.visibility_off),
              onPressed: () => setState(() => obscure = !obscure)))),
        if (error != null) ...[
          const SizedBox(height: 12),
          Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
        ],
        const SizedBox(height: 20),
        FilledButton(
          onPressed: busy ? null : _login,
          child: busy ? const SizedBox(height:20,width:20,child:CircularProgressIndicator(strokeWidth:2))
            : Text(hi ? 'लॉगिन करें' : 'Login'),
        ),
        const SizedBox(height: 12),
        Text(hi
          ? 'यह अकाउंट एडमिन द्वारा सुरक्षित तरीके से बनाया जाता है। ऐप में सार्वजनिक Registration उपलब्ध नहीं है।'
          : 'Accounts are provisioned securely by the administrator. Public registration is disabled.',
          textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall),
      ]),
    );
  }
}
