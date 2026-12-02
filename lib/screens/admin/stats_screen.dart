import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../services/region_recap_service.dart';
import 'region_recap_screen.dart';

class StatsScreen extends StatelessWidget {
  const StatsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final service = context.watch<RegionRecapService?>();
    final profile = context.watch<AuthProvider?>()?.profile;
    if (service == null) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('Layanan rekap wilayah belum tersedia.'),
        ),
      );
    }
    return RegionRecapScreen(
      key: ValueKey((service, profile?.id, profile?.wilayahId)),
      service: service,
      viewerId: profile?.id,
      viewerScopeId: profile?.wilayahId,
      embedded: true,
    );
  }
}
