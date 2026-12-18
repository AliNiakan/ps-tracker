import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/utils/validators.dart';
import '../../core/widgets/ps_card.dart';
import '../../providers/profile_provider.dart';
import '../../services/supabase_service.dart';
import '../auth/auth_controller.dart';

class EditProfileScreen extends ConsumerStatefulWidget {
  const EditProfileScreen({super.key});

  @override
  ConsumerState<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends ConsumerState<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _displayNameCtrl;
  late final TextEditingController _bioCtrl;
  late final TextEditingController _genreCtrl;
  late final TextEditingController _avatarCtrl;
  late final TextEditingController _coverCtrl;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final p = ref.read(profileProvider).profile;
    _displayNameCtrl = TextEditingController(text: p?.displayName ?? '');
    _bioCtrl = TextEditingController(text: p?.bio ?? '');
    _genreCtrl = TextEditingController(text: p?.favoriteGenre ?? '');
    _avatarCtrl = TextEditingController(text: p?.avatarUrl ?? '');
    _coverCtrl = TextEditingController(text: p?.coverUrl ?? '');
  }

  @override
  void dispose() {
    _displayNameCtrl.dispose();
    _bioCtrl.dispose();
    _genreCtrl.dispose();
    _avatarCtrl.dispose();
    _coverCtrl.dispose();
    super.dispose();
  }

  Future<void> _uploadImage(String bucket, TextEditingController target) async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: bucket == 'avatars' ? 512 : 1600,
      imageQuality: 80,
    );
    if (picked == null) return;

    final client = SupabaseService.instance.client;
    final uid = ref.read(authControllerProvider).userId;
    if (client == null || uid == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Image upload requires Supabase Storage.'),
          ),
        );
      }
      return;
    }

    try {
      final bytes = await picked.readAsBytes();
      final maxBytes = bucket == 'avatars' ? 2 * 1024 * 1024 : 3 * 1024 * 1024;
      if (bytes.length > maxBytes) {
        throw Exception('File exceeds size limit.');
      }
      final path = '$uid/${DateTime.now().millisecondsSinceEpoch}_${picked.name}';
      await client.storage.from(bucket).uploadBinary(
            path,
            bytes,
            fileOptions: const FileOptions(upsert: true),
          );
      final publicUrl = client.storage.from(bucket).getPublicUrl(path);
      setState(() => target.text = publicUrl);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Upload failed: $e')),
        );
      }
    }
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final current = ref.read(profileProvider).profile;
    if (current == null) return;
    setState(() => _saving = true);

    await ref.read(profileProvider.notifier).updateProfile(
          current.copyWith(
            displayName: _displayNameCtrl.text.trim(),
            bio: _bioCtrl.text.trim(),
            favoriteGenre: _genreCtrl.text.trim().isEmpty
                ? null
                : _genreCtrl.text.trim(),
            avatarUrl: _avatarCtrl.text.trim().isEmpty
                ? null
                : _avatarCtrl.text.trim(),
            coverUrl: _coverCtrl.text.trim().isEmpty
                ? null
                : _coverCtrl.text.trim(),
          ),
        );

    if (mounted) {
      setState(() => _saving = false);
      context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Edit Profile')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: PsCard(
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      controller: _displayNameCtrl,
                      decoration:
                          const InputDecoration(labelText: 'Display Name'),
                      validator: (v) =>
                          Validators.requiredField(v, label: 'Display Name'),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _bioCtrl,
                      maxLines: 3,
                      decoration: const InputDecoration(labelText: 'Bio'),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _genreCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Favorite Genre',
                        hintText: 'e.g. Action RPG, Soulslike, Indie',
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _avatarCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Avatar URL (optional)',
                            ),
                            validator: Validators.optionalUrl,
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          tooltip: 'Upload Avatar',
                          onPressed: () => _uploadImage('avatars', _avatarCtrl),
                          icon: const Icon(Icons.upload_rounded),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _coverCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Cover Image URL (optional)',
                            ),
                            validator: Validators.optionalUrl,
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          tooltip: 'Upload Cover',
                          onPressed: () => _uploadImage('covers', _coverCtrl),
                          icon: const Icon(Icons.upload_rounded),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    ElevatedButton(
                      onPressed: _saving ? null : _save,
                      child: Text(_saving ? 'Saving...' : 'Save Changes'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
