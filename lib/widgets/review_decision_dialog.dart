import 'package:flutter/material.dart';

class ReviewDecisionDialog extends StatefulWidget {
  const ReviewDecisionDialog({super.key, required this.reject});
  final bool reject;
  @override
  State<ReviewDecisionDialog> createState() => _ReviewDecisionDialogState();
}

class _ReviewDecisionDialogState extends State<ReviewDecisionDialog> {
  final _form = GlobalKey<FormState>();
  final _reason = TextEditingController();
  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.reject ? 'Tolak laporan' : 'Verifikasi laporan?'),
    content: Form(
      key: _form,
      child: widget.reject
          ? TextFormField(
              controller: _reason,
              maxLength: 1000,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Alasan penolakan'),
              validator: (v) => v == null || v.trim().isEmpty
                  ? 'Alasan penolakan wajib diisi.'
                  : null,
            )
          : const Text(
              'Pastikan isi dan lokasi laporan benar berada dalam kelurahan Anda.',
            ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Batal'),
      ),
      FilledButton(
        onPressed: () {
          if (_form.currentState!.validate()) {
            Navigator.pop(context, _reason.text.trim());
          }
        },
        child: Text(widget.reject ? 'Tolak' : 'Verifikasi'),
      ),
    ],
  );
}
