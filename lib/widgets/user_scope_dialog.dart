import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/profile.dart';
import '../models/wilayah.dart';
import '../providers/admin_overview_provider.dart';
import '../providers/auth_provider.dart';
import '../services/wilayah_service.dart';
import 'routing_action_dialog.dart';

class UserScopeDialog extends StatefulWidget {
  const UserScopeDialog({super.key, required this.user});
  final Profile user;
  @override
  State<UserScopeDialog> createState() => _UserScopeDialogState();
}

class _UserScopeDialogState extends State<UserScopeDialog> {
  final _form = GlobalKey<FormState>();
  late UserRole _role = widget.user.role;
  late String? _scope = widget.user.wilayahId;
  List<Wilayah> _regions = [];
  String? _error;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final rows = await context.read<WilayahService>().loadWilayah();
      if (mounted) setState(() => _regions = rows);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Wilayah belum dapat dimuat. Tutup lalu coba lagi.',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AdminOverviewProvider>();
    final actor = context.watch<AuthProvider>().profile;
    final targets = _regions
        .where(
          (w) =>
              wilayahWithin(_regions, w.id, actor?.wilayahId) &&
              (_role != UserRole.verifikator || w.level == 'kelurahan') &&
              (_role != UserRole.admin ||
                  w.level == 'kota' ||
                  w.level == 'kecamatan'),
        )
        .toList();
    final chosen = targets.any((w) => w.id == _scope) ? _scope : null;
    return PopScope(
      canPop: !state.isBusy,
      child: AlertDialog(
        title: Text('Peran dan cakupan ${widget.user.name}'),
        content: SingleChildScrollView(
          child: Form(
            key: _form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<UserRole>(
                  initialValue: _role,
                  decoration: const InputDecoration(labelText: 'Peran'),
                  items: [
                    for (final role in UserRole.values)
                      DropdownMenuItem(value: role, child: Text(role.label)),
                  ],
                  onChanged: state.isBusy
                      ? null
                      : (role) {
                          if (role != null) {
                            setState(() {
                              _role = role;
                              _scope = null;
                            });
                          }
                        },
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  key: ValueKey('scope-$_role-$chosen'),
                  initialValue: chosen,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Cakupan wilayah',
                  ),
                  items: [
                    for (final w in targets)
                      DropdownMenuItem(
                        value: w.id,
                        child: Text('${w.name} (${w.level})'),
                      ),
                  ],
                  onChanged: state.isBusy
                      ? null
                      : (id) => setState(() => _scope = id),
                  validator: (v) =>
                      v == null ? 'Pilih cakupan yang sesuai peran.' : null,
                ),
                if (_error != null) Text(_error!),
                if (state.error != null)
                  Text(
                    state.error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                if (state.isBusy) const LinearProgressIndicator(),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: state.isBusy ? null : () => Navigator.pop(context),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: state.isBusy
                ? null
                : () async {
                    if (!_form.currentState!.validate()) return;
                    final saved = await state.changeScopedUser(
                      widget.user,
                      _role,
                      _scope!,
                    );
                    if (context.mounted && saved) Navigator.pop(context, true);
                  },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
  }
}
