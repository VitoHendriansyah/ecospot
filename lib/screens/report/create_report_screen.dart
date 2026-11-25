import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:provider/provider.dart';

import '../../models/profile.dart';
import '../../models/report_submission.dart';
import '../../providers/auth_provider.dart';
import '../../providers/create_report_provider.dart';
import '../../services/image_service.dart';
import '../../widgets/report_location_picker.dart';
import '../../widgets/nearby_reports_dialog.dart';
import '../../widgets/wilayah_fields.dart';

class CreateReportScreen extends StatefulWidget {
  const CreateReportScreen({super.key, this.tileProviderFactory});
  final TileProvider Function()? tileProviderFactory;
  @override
  State<CreateReportScreen> createState() => _CreateReportScreenState();
}

class _CreateReportScreenState extends State<CreateReportScreen>
    with WidgetsBindingObserver {
  final _form = GlobalKey<FormState>();
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final state = context.read<CreateReportProvider>();
      await state.locate();
      if (mounted && state.location.needsPermission && state.position == null) {
        await _locate();
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final form = context.read<CreateReportProvider>();
    if (state == AppLifecycleState.resumed &&
        form.position == null &&
        (form.location.needsGpsSettings || form.location.needsAppSettings)) {
      unawaited(form.locate());
    }
  }

  Future<void> _locate() async {
    final state = context.read<CreateReportProvider>();
    if (state.location.needsAppSettings || state.location.needsGpsSettings) {
      await state.openLocationSettings();
      return;
    }
    if (state.location.needsPermission) {
      final accepted = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Gunakan lokasi Anda?'),
          content: const Text(
            'Lokasi digunakan untuk mengisi titik sampah. Anda juga bisa memilih titik sendiri pada peta tanpa memberi izin GPS.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Pilih manual'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Lanjutkan'),
            ),
          ],
        ),
      );
      if (!mounted || accepted != true) return;
    }
    await state.locate(requestPermission: true);
  }

  Future<void> _pick(PhotoSource source) async {
    final state = context.read<CreateReportProvider>();
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          source == PhotoSource.camera
              ? 'Ambil foto sampah'
              : 'Pilih foto sampah',
        ),
        content: const Text(
          'Foto digunakan sebagai bukti laporan dan akan dapat dilihat pengguna lain. Pilih foto titik sampah yang jelas.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Lanjutkan'),
          ),
        ],
      ),
    );
    if (mounted && accepted == true) await state.addPhotos(source);
  }

  Future<void> _submit() async {
    final state = context.read<CreateReportProvider>();
    final valid = _form.currentState!.validate();
    // Provider validation also covers photos/location and the frozen retry payload.
    if (!valid && !state.locked) return;
    final result = await state.submit(
      chooseDuplicate: (reports) async {
        if (!mounted) return null;
        final choice = await showDialog<DuplicateChoice>(
          context: context,
          barrierDismissible: false,
          builder: (_) => NearbyReportsDialog(reports: reports),
        );
        if (!mounted) return null;
        final auth = context.read<AuthProvider>();
        return auth.status == AuthStatus.ready &&
                auth.profile?.id == state.authorId &&
                auth.profile?.role == UserRole.warga
            ? choice
            : null;
      },
    );
    if (!mounted) return;
    if (state.savedAsDraft) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Disimpan sebagai draf')));
      Navigator.pop(context);
      return;
    }
    if (state.supportedReport != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(state.supportMessage!)));
      Navigator.pop(context);
      return;
    }
    if (mounted && result != null) Navigator.pop(context, result);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<CreateReportProvider>();
    final auth = context.watch<AuthProvider>();
    if (auth.profile?.id != state.authorId ||
        auth.profile?.role != UserRole.warga ||
        auth.status != AuthStatus.ready) {
      return Scaffold(
        appBar: AppBar(title: const Text('Buat laporan')),
        body: const Center(
          child: Text('Sesi berubah. Kembali lalu masuk sebagai warga.'),
        ),
      );
    }
    return PopScope(
      canPop: !state.isSubmitting && !state.isPicking,
      child: Scaffold(
        appBar: AppBar(title: const Text('Buat laporan')),
        body: SafeArea(
          child: Form(
            key: _form,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  'Foto titik sampah (${state.photos.length}/3)',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const Text('Wajib 1–3 foto. Foto diperkecil sebelum diunggah.'),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final photo in state.photos)
                      SizedBox(
                        width: 96,
                        height: 108,
                        child: Stack(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: Image.memory(
                                photo.bytes,
                                width: 96,
                                height: 108,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) =>
                                    const Icon(Icons.broken_image_outlined),
                              ),
                            ),
                            Positioned(
                              top: 0,
                              right: 0,
                              child: IconButton.filledTonal(
                                tooltip: 'Hapus foto',
                                iconSize: 18,
                                onPressed: state.locked
                                    ? null
                                    : () => state.removePhoto(photo.id),
                                icon: const Icon(Icons.close),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: state.locked || state.photos.length >= 3
                          ? null
                          : () => _pick(PhotoSource.camera),
                      icon: const Icon(Icons.camera_alt_outlined),
                      label: const Text('Kamera'),
                    ),
                    OutlinedButton.icon(
                      onPressed: state.locked || state.photos.length >= 3
                          ? null
                          : () => _pick(PhotoSource.gallery),
                      icon: const Icon(Icons.photo_library_outlined),
                      label: const Text('Galeri'),
                    ),
                  ],
                ),
                if (state.isPicking)
                  const Column(
                    children: [
                      LinearProgressIndicator(),
                      Text('Menyiapkan foto…'),
                    ],
                  ),
                const SizedBox(height: 24),
                Text(
                  'Lokasi titik sampah (wajib)',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                ReportLocationPicker(
                  tileProviderFactory: widget.tileProviderFactory,
                  position: state.position,
                  onChanged: state.selectPosition,
                  enabled: !state.locked,
                ),
                if (state.position == null)
                  Text(
                    'Lokasi belum dipilih.',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                if (state.locationMessage != null) Text(state.locationMessage!),
                TextButton.icon(
                  onPressed: state.locked || state.isLocating ? null : _locate,
                  icon: const Icon(Icons.my_location),
                  label: Text(
                    state.isLocating
                        ? 'Mencari lokasi…'
                        : state.location.needsGpsSettings
                        ? 'Aktifkan GPS'
                        : state.location.needsAppSettings
                        ? 'Pengaturan izin lokasi'
                        : 'Gunakan GPS',
                  ),
                ),
                const SizedBox(height: 16),
                if (state.wilayah case final wilayah?) ...[
                  WilayahFields(selection: wilayah, enabled: !state.locked),
                  const SizedBox(height: 16),
                ],
                DropdownButtonFormField<WasteType>(
                  initialValue: state.wasteType,
                  decoration: const InputDecoration(labelText: 'Jenis sampah'),
                  items: [
                    for (final type in WasteType.values)
                      DropdownMenuItem(value: type, child: Text(type.label)),
                  ],
                  onChanged: state.locked
                      ? null
                      : (value) {
                          state.wasteType = value;
                        },
                  validator: (value) =>
                      value == null ? 'Pilih jenis sampah.' : null,
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<WasteVolume>(
                  initialValue: state.volume,
                  decoration: const InputDecoration(
                    labelText: 'Perkiraan volume',
                  ),
                  items: [
                    for (final volume in WasteVolume.values)
                      DropdownMenuItem(
                        value: volume,
                        child: Text(volume.label),
                      ),
                  ],
                  onChanged: state.locked
                      ? null
                      : (value) {
                          state.volume = value;
                        },
                  validator: (value) =>
                      value == null ? 'Pilih perkiraan volume.' : null,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  initialValue: state.description,
                  enabled: !state.locked,
                  maxLength: 300,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: 'Deskripsi (opsional)',
                    hintText: 'Ceritakan kondisi titik sampah.',
                  ),
                  onChanged: (value) {
                    state.description = value;
                  },
                ),
                if (state.error != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      state.error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                if (state.isSubmitting) ...[
                  const LinearProgressIndicator(),
                  const SizedBox(height: 8),
                  Text(state.progress, textAlign: TextAlign.center),
                ],
                if (state.locked && !state.isSubmitting && !state.isPicking)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 12),
                    child: Text(
                      'Data pengiriman dikunci agar percobaan ulang tetap memakai laporan yang sama. Tekan Coba kirim lagi untuk melanjutkan.',
                    ),
                  ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: state.isSubmitting || state.isPicking
                      ? null
                      : _submit,
                  icon: const Icon(Icons.send_outlined),
                  label: Text(
                    state.isSubmitting
                        ? 'Mengirim…'
                        : state.locked
                        ? 'Coba kirim lagi'
                        : 'Kirim laporan',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
