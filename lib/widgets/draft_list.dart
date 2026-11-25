import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/draft.dart';
import '../providers/draft_provider.dart';
import 'nearby_reports_dialog.dart';
import 'report_wilayah.dart';
import '../services/wilayah_service.dart';

class DraftList extends StatelessWidget {
  const DraftList({super.key});
  Future<void> _remove(
    BuildContext context,
    DraftProvider state,
    Draft draft,
  ) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus draf ini?'),
        content: const Text('Foto lokal dan isian draf akan dihapus dari HP.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirm == true && context.mounted) await state.remove(draft);
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<DraftProvider?>();
    if (state == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (state.isLoading) const LinearProgressIndicator(),
        if (state.error != null)
          Padding(padding: const EdgeInsets.all(12), child: Text(state.error!)),
        if (state.drafts.isNotEmpty) ...[
          Text(
            'Draf offline (${state.drafts.length})',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          if (state.isSyncing)
            const Padding(
              padding: EdgeInsets.all(8),
              child: Text('Menyinkronkan draf…'),
            ),
          for (final draft in state.drafts)
            Card(
              key: ValueKey('draft-${draft.id}'),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${draft.wasteType.label} · ${draft.volume.label}',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const Chip(
                      avatar: Icon(Icons.cloud_upload_outlined, size: 18),
                      label: Text('Menunggu kirim'),
                    ),
                    if (draft.wilayahId == null &&
                        context.read<WilayahService?>() != null)
                      TextButton(
                        onPressed: state.isBusy
                            ? null
                            : () async {
                                final id = await chooseWilayah(
                                  context,
                                  context.read<WilayahService>(),
                                );
                                if (context.mounted && id != null) {
                                  await state.setWilayah(draft, id);
                                }
                              },
                        child: const Text('Pilih wilayah draf lama'),
                      ),
                    Text(
                      '${draft.photoPaths.length} foto · ${draft.createdAt.toLocal().toString().substring(0, 16)}',
                    ),
                    if (draft.description.isNotEmpty)
                      Text(
                        draft.description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    if (draft.status == DraftStatus.review)
                      const Padding(
                        padding: EdgeInsets.only(top: 8),
                        child: Text(
                          'Ada laporan dalam 50 meter. Tinjau untuk mendukung atau tetap kirim.',
                        ),
                      ),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: state.isBusy || !state.canSync
                                ? null
                                : () async {
                                    await state.review(draft, (reports) async {
                                      if (!context.mounted) return null;
                                      return showDialog(
                                        context: context,
                                        barrierDismissible: false,
                                        builder: (_) => NearbyReportsDialog(
                                          reports: reports,
                                        ),
                                      );
                                    });
                                  },
                            icon: Icon(
                              draft.status == DraftStatus.review
                                  ? Icons.find_in_page_outlined
                                  : Icons.sync,
                            ),
                            label: Text(
                              draft.status == DraftStatus.review
                                  ? 'Tinjau'
                                  : 'Coba kirim',
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Hapus draf',
                          onPressed: state.isBusy
                              ? null
                              : () => _remove(context, state, draft),
                          icon: const Icon(Icons.delete_outline),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 16),
        ],
      ],
    );
  }
}
