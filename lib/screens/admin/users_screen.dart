import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/profile.dart';
import '../../providers/auth_provider.dart';
import '../../providers/admin_overview_provider.dart';
import '../../services/scoped_workflow_service.dart';
import '../../widgets/user_scope_dialog.dart';

class UsersScreen extends StatefulWidget {
  const UsersScreen({super.key});
  @override
  State<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends State<UsersScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(context.read<AdminOverviewProvider>().refreshUsers());
      }
    });
  }

  Future<void> _change(
    AdminOverviewProvider state,
    Profile user,
    UserRole? role,
  ) async {
    if (role == null || role == user.role) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Ubah peran pengguna?'),
        content: Text('${user.name}: ${user.role.label} → ${role.label}'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Ubah peran'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    final viewer = context.read<AuthProvider>().profile;
    if (viewer?.id != state.viewerId || viewer?.role != UserRole.admin) return;
    await state.changeRole(user, role);
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AdminOverviewProvider>();
    final users = state.filteredUsers;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  decoration: const InputDecoration(
                    labelText: 'Cari nama atau ID pengguna',
                    prefixIcon: Icon(Icons.search),
                  ),
                  onChanged: state.search,
                ),
              ),
              IconButton(
                tooltip: 'Muat ulang pengguna',
                onPressed: state.isBusy ? null : state.refreshUsers,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
        ),
        if (state.isBusy) const LinearProgressIndicator(),
        if (state.error != null)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              state.error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        if (state.message != null)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(state.message!),
          ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: state.refreshUsers,
            child: ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              itemCount: users.isEmpty ? 1 : users.length,
              itemBuilder: (context, index) {
                if (users.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      state.isBusy
                          ? 'Memuat pengguna…'
                          : 'Pengguna tidak ditemukan.',
                    ),
                  );
                }
                final user = users[index];
                final self = user.id == state.viewerId;
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          self ? '${user.name} (Anda)' : user.name,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        Text(
                          user.id,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        if (context.read<ScopedWorkflowService?>() != null)
                          OutlinedButton.icon(
                            onPressed: state.isBusy || self
                                ? null
                                : () => showDialog<bool>(
                                    context: context,
                                    builder: (_) =>
                                        ChangeNotifierProvider.value(
                                          value: state,
                                          child: UserScopeDialog(user: user),
                                        ),
                                  ),
                            icon: const Icon(Icons.manage_accounts_outlined),
                            label: const Text('Atur peran dan cakupan'),
                          )
                        else
                          DropdownButton<UserRole>(
                            isExpanded: true,
                            value: user.role,
                            onChanged: state.isBusy || self
                                ? null
                                : (value) => _change(state, user, value),
                            items: [
                              for (final role in UserRole.values)
                                DropdownMenuItem(
                                  value: role,
                                  child: Text(role.label),
                                ),
                            ],
                          ),
                        if (self)
                          const Text(
                            'Anda tidak dapat menurunkan peran admin sendiri.',
                          ),
                        Text(
                          'Cakupan: ${user.wilayahName ?? (user.wilayahId ?? 'Belum ditentukan')}',
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}
