import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/utils/auth_validators.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/auth_form_layout.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.onRegister, this.onGuest});
  final VoidCallback onRegister;
  final VoidCallback? onGuest;
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _hidden = true;

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    await context.read<AuthProvider>().signIn(_email.text, _password.text);
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    return AuthFormLayout(
      title: 'Masuk ke EcoSpot',
      subtitle: 'Masuk untuk ikut menjaga kebersihan lingkungan.',
      child: Form(
        key: _form,
        child: AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _email,
                enabled: !auth.isBusy,
                decoration: const InputDecoration(
                  labelText: 'Email',
                  prefixIcon: Icon(Icons.email_outlined),
                ),
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.username],
                autocorrect: false,
                validator: AuthValidators.email,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _password,
                enabled: !auth.isBusy,
                obscureText: _hidden,
                autofillHints: const [AutofillHints.password],
                textInputAction: TextInputAction.done,
                autocorrect: false,
                enableSuggestions: false,
                validator: AuthValidators.password,
                onFieldSubmitted: (_) {
                  if (!auth.isBusy) _submit();
                },
                decoration: InputDecoration(
                  labelText: 'Kata sandi',
                  prefixIcon: const Icon(Icons.lock_outline),
                  suffixIcon: IconButton(
                    tooltip: _hidden
                        ? 'Tampilkan kata sandi'
                        : 'Sembunyikan kata sandi',
                    onPressed: () => setState(() => _hidden = !_hidden),
                    icon: Icon(
                      _hidden
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              AuthError(message: auth.error),
              FilledButton(
                onPressed: auth.isBusy ? null : _submit,
                child: Text(auth.isBusy ? 'Sedang masuk…' : 'Masuk'),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: auth.isBusy || !auth.canSignInWithGoogle
                    ? null
                    : auth.signInWithGoogle,
                child: const Text('Masuk dengan Google'),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: auth.isBusy ? null : widget.onRegister,
                child: const Text('Belum punya akun? Daftar'),
              ),
              if (widget.onGuest != null)
                OutlinedButton.icon(
                  onPressed: auth.isBusy ? null : widget.onGuest,
                  icon: const Icon(Icons.visibility_outlined),
                  label: const Text('Lanjut sebagai Guest'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
