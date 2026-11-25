import 'package:flutter/material.dart';

import '../providers/wilayah_selection.dart';

class WilayahFields extends StatelessWidget {
  const WilayahFields({
    super.key,
    required this.selection,
    this.enabled = true,
  });
  final WilayahSelection selection;
  final bool enabled;
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: selection,
    builder: (context, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (selection.loading || selection.locating)
          const LinearProgressIndicator(),
        DropdownButtonFormField<String>(
          key: ValueKey('kecamatan-${selection.kecamatanId}'),
          initialValue: selection.kecamatanId,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Kecamatan'),
          items: [
            for (final w in selection.kecamatan)
              DropdownMenuItem(value: w.id, child: Text(w.name)),
          ],
          onChanged: enabled && !selection.loading
              ? selection.selectKecamatan
              : null,
          validator: (value) => value == null ? 'Pilih kecamatan.' : null,
        ),
        const SizedBox(height: 16),
        DropdownButtonFormField<String>(
          key: ValueKey(
            'kelurahan-${selection.kelurahanId}-${selection.kecamatanId}',
          ),
          initialValue: selection.kelurahanId,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Kelurahan (wajib)'),
          items: [
            for (final w in selection.kelurahan)
              DropdownMenuItem(value: w.id, child: Text(w.name)),
          ],
          onChanged: enabled && selection.kecamatanId != null
              ? selection.selectKelurahan
              : null,
          validator: (value) => value == null ? 'Pilih kelurahan.' : null,
        ),
        if (selection.message != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(selection.message!),
          ),
        if (selection.items.isEmpty && !selection.loading)
          TextButton(
            onPressed: enabled ? selection.load : null,
            child: const Text('Muat ulang wilayah'),
          ),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 8),
          child: Text(
            'Batas wilayah bersifat indikatif (data Juni 2023), bukan batas resmi.',
          ),
        ),
      ],
    ),
  );
}
