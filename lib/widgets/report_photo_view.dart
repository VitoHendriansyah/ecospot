import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/report_detail.dart';
import '../providers/report_detail_provider.dart';
import '../services/report_read_service.dart';

class ReportPhotoView extends StatelessWidget {
  const ReportPhotoView({super.key, required this.photo, required this.label});
  final ReportPhotoInfo photo;
  final String label;
  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    key: ValueKey(photo.url),
    create: (_) =>
        ReportPhotoProvider(context.read<ReportReadService>(), photo.url)
          ..load(),
    child: _PhotoContent(label: label),
  );
}

class _PhotoContent extends StatelessWidget {
  const _PhotoContent({required this.label});
  final String label;
  @override
  Widget build(BuildContext context) {
    final state = context.watch<ReportPhotoProvider>();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: AspectRatio(
              aspectRatio: 4 / 3,
              child: ColoredBox(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                child: state.isLoading
                    ? const Center(child: CircularProgressIndicator())
                    : state.bytes != null
                    ? Image.memory(
                        state.bytes!,
                        fit: BoxFit.contain,
                        semanticLabel: label,
                        errorBuilder: (_, _, _) => const Center(
                          child: Text('Foto tidak dapat ditampilkan.'),
                        ),
                      )
                    : const Center(child: Icon(Icons.broken_image_outlined)),
              ),
            ),
          ),
          if (state.error != null) ...[
            Text(state.error!),
            TextButton(
              onPressed: state.load,
              child: const Text('Muat ulang foto'),
            ),
          ],
        ],
      ),
    );
  }
}
