import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../providers/draft_provider.dart';
import '../../widgets/draft_list.dart';

/// Only local, account-scoped data; no role routing or server access is granted.
class DraftsScreen extends StatelessWidget {
  const DraftsScreen({super.key, required this.authorId});
  final String authorId;
  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final state = context.watch<DraftProvider>();
    return Scaffold(
      appBar: AppBar(title: const Text('Draf tersimpan')),
      body: auth.sessionUserId != authorId
          ? const Center(
              child: Text('Sesi berubah. Kembali dan masuk ke akun pelapor.'),
            )
          : RefreshIndicator(
              onRefresh: state.reload,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                children: [
                  const Text(
                    'Draf tersimpan di HP. Pengiriman menunggu koneksi dan profil akun berhasil dimuat.',
                  ),
                  const SizedBox(height: 16),
                  const DraftList(),
                  if (state.drafts.isEmpty && !state.isLoading)
                    const Text('Belum ada draf tersimpan.'),
                ],
              ),
            ),
    );
  }
}
