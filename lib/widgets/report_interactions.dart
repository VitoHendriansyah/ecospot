import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/utils/report_date.dart';
import '../providers/report_interaction_provider.dart';

class ReportInteractions extends StatefulWidget {
  const ReportInteractions({super.key, required this.initialSupportCount});
  final int initialSupportCount;
  @override
  State<ReportInteractions> createState() => _ReportInteractionsState();
}

class _ReportInteractionsState extends State<ReportInteractions> {
  late final TextEditingController _comment = TextEditingController(
    text: context.read<ReportInteractionProvider>().draft,
  );
  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<ReportInteractionProvider>();
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Dukungan: ${state.report?.supportCount ?? widget.initialSupportCount}',
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: state.isBusy ? null : state.support,
          icon: Icon(
            state.hasSupported ? Icons.thumb_up : Icons.thumb_up_outlined,
          ),
          label: const Text('Saya juga melihat ini'),
        ),
        if (state.error != null || state.message != null)
          Semantics(
            liveRegion: true,
            child: Container(
              padding: const EdgeInsets.all(12),
              margin: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(
                color: state.error != null
                    ? theme.colorScheme.errorContainer
                    : theme.colorScheme.secondaryContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                state.error ?? state.message!,
                style: TextStyle(
                  color: state.error != null
                      ? theme.colorScheme.onErrorContainer
                      : theme.colorScheme.onSecondaryContainer,
                ),
              ),
            ),
          ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: Text('Komentar', style: theme.textTheme.titleMedium),
            ),
            IconButton(
              tooltip: 'Muat ulang interaksi',
              onPressed: state.isBusy ? null : state.load,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        if (state.isLoading) const LinearProgressIndicator(),
        TextField(
          controller: _comment,
          enabled: !state.isCommenting && !state.hasPendingComment,
          minLines: 2,
          maxLines: 4,
          maxLength: 500,
          maxLengthEnforcement: MaxLengthEnforcement.none,
          onChanged: (text) => state.draft = text,
          decoration: const InputDecoration(
            labelText: 'Tulis komentar',
            hintText: 'Tambahkan informasi tentang laporan ini.',
          ),
        ),
        if (state.hasPendingComment && !state.isCommenting)
          const Text(
            'Komentar tetap disimpan pada form. Coba kirim lagi untuk memeriksa pengiriman yang sama.',
          ),
        FilledButton(
          onPressed: state.isBusy
              ? null
              : () async {
                  if (await state.sendComment() && mounted) _comment.clear();
                },
          child: Text(
            state.isCommenting
                ? 'Mengirim komentar…'
                : state.hasPendingComment
                ? 'Coba kirim komentar lagi'
                : 'Kirim komentar',
          ),
        ),
        const SizedBox(height: 12),
        if (!state.isLoading && state.comments.isEmpty)
          const Text('Belum ada komentar.'),
        for (final comment in state.comments)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    comment.authorName ?? 'Pengguna',
                    style: theme.textTheme.titleSmall,
                  ),
                  Text(
                    formatReportDate(comment.createdAt),
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 4),
                  Text(comment.text),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
