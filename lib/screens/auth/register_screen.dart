import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/utils/auth_validators.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/auth_form_layout.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key, required this.onLogin});
  final VoidCallback onLogin;
  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _hidden = true;

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    await context.read<AuthProvider>().register(
      _name.text,
      _email.text,
      _password.text,
    );
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    return AuthFormLayout(
      title: 'Daftar EcoSpot',
      subtitle: 'Buat akun untuk mulai berkontribusi.',
      child: Form(
        key: _form,
        child: AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _name,
                enabled: !auth.isBusy,
                decoration: const InputDecoration(
                  labelText: 'Nama',
                  prefixIcon: Icon(Icons.person_outline),
                ),
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.name],
                validator: AuthValidators.name,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _email,
                enabled: !auth.isBusy,
                decoration: const InputDecoration(
                  labelText: 'Email',
                  prefixIcon: Icon(Icons.email_outlined),
                ),
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.email],
                autocorrect: false,
                validator: AuthValidators.email,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _password,
                enabled: !auth.isBusy,
                obscureText: _hidden,
                autofillHints: const [AutofillHints.newPassword],
                textInputAction: TextInputAction.done,
                autocorrect: false,
                enableSuggestions: false,
                validator: AuthValidators.newPassword,
                onFieldSubmitted: (_) {
                  if (!auth.isBusy) _submit();
                },
                decoration: InputDecoration(
                  labelText: 'Kata sandi',
                  helperText: 'Minimal 8 karakter',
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
                child: Text(auth.isBusy ? 'Sedang mendaftar…' : 'Daftar'),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: auth.isBusy || !auth.canSignInWithGoogle
                    ? null
                    : auth.signInWithGoogle,
                child: const Text('Masuk dengan Google'),
              ),
              TextButton(
                onPressed: auth.isBusy ? null : widget.onLogin,
                child: const Text('Sudah punya akun? Masuk'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
