import 'package:flutter/material.dart';
import '../../app/theme.dart';
import '../../data/auth.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final email = TextEditingController();
  final pass = TextEditingController();
  String? error;
  bool busy = false;

  Future<void> _submit() async {
    if (busy) return;
    if (email.text.trim().isEmpty || pass.text.isEmpty) {
      setState(() => error = 'Email va parolni kiriting');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    final err = await auth.signIn(email.text, pass.text);
    if (!mounted) return;
    setState(() {
      busy = false;
      error = err;
    });
  }

  @override
  void dispose() {
    email.dispose();
    pass.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Row(
        children: [
          Expanded(
            flex: 6,
            child: Container(
              color: AppColors.ink,
              padding: const EdgeInsets.all(48),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(children: [
                    Icon(Icons.fitness_center, color: AppColors.lime),
                    SizedBox(width: 10),
                    Text('GymPro', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700)),
                  ]),
                  Text(
                    'Zalingizning har bir\nso\'mi va har bir\ntashrifi nazoratda.',
                    style: TextStyle(color: Colors.white, fontSize: 40, height: 1.15, fontWeight: FontWeight.w800),
                  ),
                  SizedBox(),
                ],
              ),
            ),
          ),
          Expanded(
            flex: 5,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 380),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Xodim sifatida kirish',
                        style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 24),
                    TextField(
                      controller: email,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(labelText: 'Email'),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: pass,
                      obscureText: true,
                      onSubmitted: (_) => _submit(),
                      decoration: const InputDecoration(labelText: 'Parol'),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: () => showDialog(
                          context: context,
                          builder: (_) => _ResetDialog(initialEmail: email.text),
                        ),
                        child: const Text('Parolni unutdingizmi?'),
                      ),
                    ),
                    if (error != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Text(error!, style: const TextStyle(color: AppColors.danger)),
                      ),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.lime,
                          foregroundColor: AppColors.ink,
                        ),
                        onPressed: busy ? null : _submit,
                        child: busy
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.ink),
                              )
                            : const Text('Kirish', style: TextStyle(fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// D-02
class _ResetDialog extends StatefulWidget {
  final String initialEmail;
  const _ResetDialog({required this.initialEmail});

  @override
  State<_ResetDialog> createState() => _ResetDialogState();
}

class _ResetDialogState extends State<_ResetDialog> {
  late final c = TextEditingController(text: widget.initialEmail);
  String? message;
  bool ok = false;
  bool busy = false;

  Future<void> _send() async {
    if (c.text.trim().isEmpty) {
      setState(() => message = 'Emailni kiriting');
      return;
    }
    setState(() => busy = true);
    final err = await auth.resetPassword(c.text);
    if (!mounted) return;
    setState(() {
      busy = false;
      ok = err == null;
      message = err ?? 'Tiklash havolasi emailga yuborildi';
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Parolni tiklash'),
        content: SizedBox(
          width: 340,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            TextField(controller: c, decoration: const InputDecoration(labelText: 'Email')),
            if (message != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(message!, style: TextStyle(color: ok ? AppColors.ok : AppColors.danger)),
              ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Yopish')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.lime, foregroundColor: AppColors.ink),
            onPressed: busy ? null : _send,
            child: const Text('Havola yuborish'),
          ),
        ],
      );
}
