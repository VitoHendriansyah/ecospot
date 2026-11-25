import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../providers/notification_provider.dart';
import '../../providers/theme_provider.dart';
import '../../models/profile.dart';
import '../../services/reporter_stats_service.dart';
import '../../widgets/reporter_achievements_card.dart';
import '../../widgets/auth_form_layout.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  Future<void> _confirmSignOut(BuildContext context) async {
    final auth = context.read<AuthProvider>();
    if (auth.isBusy) return;
    final userId = auth.profile?.id;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Keluar dari akun?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted && auth.profile?.id == userId) {
      await auth.signOut();
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final profile = auth.profile!;
    final notifications = context.watch<NotificationProvider?>();
    final theme = context.watch<ThemeProvider?>();
    final colors = Theme.of(context).colorScheme;
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
            children: [
              const Icon(Icons.account_circle_outlined, size: 72),
              const SizedBox(height: 16),
              Text(
                profile.name,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              Text(profile.role.label, textAlign: TextAlign.center),
              if (profile.wilayahId != null)
                Text(
                  'Cakupan ${profile.wilayahLevel ?? 'wilayah'}: ${profile.wilayahName ?? profile.wilayahId}',
                  textAlign: TextAlign.center,
                ),
              const SizedBox(height: 32),
              if (profile.role == UserRole.warga) ...[
                ReporterAchievementsCard(
                  key: ValueKey('prestasi:${profile.id}'),
                  viewerId: profile.id,
                  service: context.read<ReporterStatsService?>(),
                ),
                const SizedBox(height: 12),
              ],
              if (theme != null) ...[
                Card(
                  margin: EdgeInsets.zero,
                  color: colors.surfaceContainerLow,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.brightness_6_outlined,
                              color: colors.primary,
                            ),
                            const SizedBox(width: 12),
                            Text(
                              'Tampilan',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<ThemeMode>(
                          key: ValueKey(theme.mode),
                          initialValue: theme.mode,
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'Tema'),
                          items: const [
                            DropdownMenuItem(
                              value: ThemeMode.light,
                              child: Text('Terang'),
                            ),
                            DropdownMenuItem(
                              value: ThemeMode.dark,
                              child: Text('Gelap'),
                            ),
                            DropdownMenuItem(
                              value: ThemeMode.system,
                              child: Text('Ikuti sistem'),
                            ),
                          ],
                          onChanged: theme.isSaving
                              ? null
                              : (mode) {
                                  if (mode != null) theme.setMode(mode);
                                },
                        ),
                        if (theme.error != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                              theme.error!,
                              style: TextStyle(color: colors.error),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              const _ProfileTile(
                icon: Icons.privacy_tip_outlined,
                title: 'Kebijakan data',
                children: [
                  Text(
                    'Nama dan peran digunakan untuk mengatur akses aplikasi. '
                    'Laporan, dukungan, dan komentar disimpan untuk menjalankan layanan EcoSpot. '
                    'Foto dan lokasi laporan dapat dilihat sesuai hak akses; foto memiliki tautan publik.',
                  ),
                  SizedBox(height: 8),
                  Text(
                    'Lokasi digunakan untuk memilih titik sampah, dan kamera untuk foto bukti. '
                    'Token perangkat digunakan untuk mengirim notifikasi. '
                    'Draf tersimpan di HP; menghapus data atau uninstall aplikasi akan menghapus draf lokal.',
                  ),
                ],
              ),
              if (notifications != null) ...[
                const SizedBox(height: 12),
                _ProfileTile(
                  icon: Icons.notifications_outlined,
                  title: 'Notifikasi',
                  children: [
                    Text(notifications.message),
                    if (notifications.available)
                      OutlinedButton.icon(
                        onPressed: notifications.isBusy || auth.isBusy
                            ? null
                            : notifications.enable,
                        icon: const Icon(Icons.notifications_outlined),
                        label: Text(
                          notifications.isBusy
                              ? 'Menyiapkan…'
                              : 'Aktifkan / coba lagi',
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                AuthError(message: auth.error),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: colors.error,
                    side: BorderSide(color: colors.error),
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: auth.isBusy
                      ? null
                      : () => _confirmSignOut(context),
                  icon: const Icon(Icons.logout),
                  label: Text(auth.isBusy ? 'Sedang keluar…' : 'Keluar'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ProfileTile extends StatelessWidget {
  const _ProfileTile({
    required this.icon,
    required this.title,
    required this.children,
  });

  final IconData icon;
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    const shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(16)),
    );
    return Card(
      margin: EdgeInsets.zero,
      color: colors.surfaceContainerLow,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        initiallyExpanded: false,
        shape: shape,
        collapsedShape: shape,
        iconColor: colors.primary,
        collapsedIconColor: colors.onSurfaceVariant,
        textColor: colors.onSurface,
        collapsedTextColor: colors.onSurface,
        leading: Icon(icon),
        title: Text(title),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}
