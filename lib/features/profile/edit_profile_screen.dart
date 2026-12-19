import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/utils/validators.dart';
import '../../core/widgets/game_cover_image.dart';
import '../../core/widgets/ps_avatar.dart';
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
  final _coverCropKey = GlobalKey();

  late final TextEditingController _displayNameCtrl;
  late final TextEditingController _bioCtrl;
  late final TextEditingController _genreCtrl;
  late final TextEditingController _avatarCtrl;
  late final TextEditingController _coverCtrl;

  Uint8List? _pendingCoverBytes;
  String _pendingCoverMime = 'image/jpeg';
  String _pendingCoverExt = 'jpg';
  double _coverAlignY = 0.0; // -1.0 (top) to 1.0 (bottom)
  double _coverScale = 1.0; // 1.0 to 2.0
  bool _coverAdjusted = false;

  Uint8List? _pendingAvatarBytes;
  String _pendingAvatarMime = 'image/jpeg';
  String _pendingAvatarExt = 'jpg';

  bool _showUrlFields = false;
  bool _saving = false;
  String? _statusMessage;
  String? _errorMessage;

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

  ({String mime, String ext}) _detectMime(String filename) {
    final lower = filename.toLowerCase();
    if (lower.endsWith('.png')) return (mime: 'image/png', ext: 'png');
    if (lower.endsWith('.webp')) return (mime: 'image/webp', ext: 'webp');
    return (mime: 'image/jpeg', ext: 'jpg');
  }

  Future<({Uint8List bytes, String name})?> _pickImageBytes({
    required double maxWidth,
  }) async {
    // Primary: ImagePicker (works smoothly on Android gallery & mobile web).
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: maxWidth,
        imageQuality: 85,
      );
      if (picked != null) {
        final bytes = await picked.readAsBytes();
        if (bytes.isNotEmpty) {
          return (bytes: bytes, name: picked.name);
        }
      }
    } catch (_) {
      // Fallback below for desktop/web browsers where ImagePicker may throw.
    }

    // Fallback: FilePicker with bytes (reliable on Flutter Web & desktop).
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['png', 'jpg', 'jpeg', 'webp'],
        withData: true,
      );
      final file = result?.files.singleOrNull;
      if (file != null && file.bytes != null && file.bytes!.isNotEmpty) {
        return (bytes: file.bytes!, name: file.name);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Could not open image picker: $e';
        });
      }
    }
    return null;
  }

  Future<void> _selectCoverImage() async {
    setState(() => _errorMessage = null);
    final result = await _pickImageBytes(maxWidth: 1600);
    if (result == null || !mounted) return;

    const maxBytes = 3 * 1024 * 1024;
    if (result.bytes.length > maxBytes) {
      setState(() {
        _errorMessage =
            'Cover image is too large (${(result.bytes.length / (1024 * 1024)).toStringAsFixed(1)} MB). Max allowed is 3 MB.';
      });
      return;
    }

    final meta = _detectMime(result.name);
    setState(() {
      _pendingCoverBytes = result.bytes;
      _pendingCoverMime = meta.mime;
      _pendingCoverExt = meta.ext;
      _coverAlignY = 0.0;
      _coverScale = 1.0;
      _coverAdjusted = false;
      _errorMessage = null;
    });
  }

  Future<void> _selectAvatarImage() async {
    setState(() => _errorMessage = null);
    final result = await _pickImageBytes(maxWidth: 512);
    if (result == null || !mounted) return;

    const maxBytes = 2 * 1024 * 1024;
    if (result.bytes.length > maxBytes) {
      setState(() {
        _errorMessage =
            'Avatar image is too large (${(result.bytes.length / (1024 * 1024)).toStringAsFixed(1)} MB). Max allowed is 2 MB.';
      });
      return;
    }

    final meta = _detectMime(result.name);
    setState(() {
      _pendingAvatarBytes = result.bytes;
      _pendingAvatarMime = meta.mime;
      _pendingAvatarExt = meta.ext;
      _errorMessage = null;
    });
  }

  Future<void> _showCoverActionSheet() async {
    final hasCover =
        _pendingCoverBytes != null || _coverCtrl.text.trim().isNotEmpty;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.bgSecondary,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(
                  Icons.photo_library_outlined,
                  color: AppColors.psBlueBright,
                ),
                title: const Text('Choose Cover from Device'),
                subtitle: const Text('PNG, JPG or WebP (max 3 MB)'),
                onTap: () {
                  Navigator.pop(ctx);
                  _selectCoverImage();
                },
              ),
              ListTile(
                leading: const Icon(
                  Icons.link_rounded,
                  color: AppColors.textSecondary,
                ),
                title: const Text('Use Image URL'),
                onTap: () {
                  Navigator.pop(ctx);
                  setState(() => _showUrlFields = true);
                },
              ),
              if (hasCover)
                ListTile(
                  leading: const Icon(
                    Icons.delete_outline_rounded,
                    color: AppColors.danger,
                  ),
                  title: const Text(
                    'Remove Cover Image',
                    style: TextStyle(color: AppColors.danger),
                  ),
                  onTap: () {
                    Navigator.pop(ctx);
                    setState(() {
                      _pendingCoverBytes = null;
                      _coverCtrl.clear();
                      _coverAlignY = 0.0;
                      _coverScale = 1.0;
                      _coverAdjusted = false;
                    });
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<Uint8List?> _captureCroppedCoverBytes() async {
    if (_pendingCoverBytes == null) return null;
    if (!_coverAdjusted) return _pendingCoverBytes;

    try {
      final boundary = _coverCropKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) return _pendingCoverBytes;
      final pixelRatio = (1280 / boundary.size.width).clamp(1.5, 3.0);
      final image = await boundary.toImage(pixelRatio: pixelRatio);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (byteData != null) {
        final pngBytes = byteData.buffer.asUint8List();
        if (pngBytes.length <= 3 * 1024 * 1024) {
          return pngBytes;
        }
      }
    } catch (_) {
      // Fallback to original bytes if offscreen rasterization fails.
    }
    return _pendingCoverBytes;
  }

  Future<String> _uploadBinary({
    required SupabaseClient client,
    required String bucket,
    required String uid,
    required Uint8List bytes,
    required String mimeType,
    required String extension,
  }) async {
    final filename = 'img_${DateTime.now().millisecondsSinceEpoch}.$extension';
    final path = '$uid/$filename';
    await client.storage.from(bucket).uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(
            contentType: mimeType,
            upsert: true,
          ),
        );
    final baseUrl = client.storage.from(bucket).getPublicUrl(path);
    return '$baseUrl?v=${DateTime.now().millisecondsSinceEpoch}';
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final current = ref.read(profileProvider).profile;
    if (current == null) return;

    setState(() {
      _saving = true;
      _errorMessage = null;
      _statusMessage = 'Preparing changes...';
    });

    final client = SupabaseService.instance.client;
    final auth = ref.read(authControllerProvider);
    final uid = auth.userId;

    String? nextCoverUrl =
        _coverCtrl.text.trim().isEmpty ? null : _coverCtrl.text.trim();
    String? nextAvatarUrl =
        _avatarCtrl.text.trim().isEmpty ? null : _avatarCtrl.text.trim();

    if (_pendingCoverBytes != null || _pendingAvatarBytes != null) {
      if (client == null || uid == null || !auth.isAuthenticated) {
        if (mounted) {
          setState(() {
            _saving = false;
            _statusMessage = null;
            _errorMessage =
                'Sign in with Supabase to upload images from your device.';
          });
        }
        return;
      }

      try {
        if (_pendingCoverBytes != null) {
          setState(() => _statusMessage = 'Uploading cover image...');
          final bytesToUpload = await _captureCroppedCoverBytes();
          if (bytesToUpload != null) {
            final isCroppedPng =
                _coverAdjusted && bytesToUpload != _pendingCoverBytes;
            nextCoverUrl = await _uploadBinary(
              client: client,
              bucket: 'covers',
              uid: uid,
              bytes: bytesToUpload,
              mimeType: isCroppedPng ? 'image/png' : _pendingCoverMime,
              extension: isCroppedPng ? 'png' : _pendingCoverExt,
            );
            _coverCtrl.text = nextCoverUrl;
          }
        }

        if (_pendingAvatarBytes != null) {
          setState(() => _statusMessage = 'Uploading avatar...');
          nextAvatarUrl = await _uploadBinary(
            client: client,
            bucket: 'avatars',
            uid: uid,
            bytes: _pendingAvatarBytes!,
            mimeType: _pendingAvatarMime,
            extension: _pendingAvatarExt,
          );
          _avatarCtrl.text = nextAvatarUrl;
        }
      } catch (e) {
        if (mounted) {
          setState(() {
            _saving = false;
            _statusMessage = null;
            _errorMessage =
                'Image upload failed (previous image kept): $e. Ensure Supabase Storage bucket "covers" and RLS policies from migration 0004_storage_buckets.sql are active.';
          });
        }
        return;
      }
    }

    try {
      setState(() => _statusMessage = 'Saving profile...');
      await ref.read(profileProvider.notifier).updateProfile(
            current.copyWith(
              displayName: _displayNameCtrl.text.trim(),
              bio: _bioCtrl.text.trim(),
              favoriteGenre: _genreCtrl.text.trim().isEmpty
                  ? null
                  : _genreCtrl.text.trim(),
              avatarUrl: nextAvatarUrl,
              coverUrl: nextCoverUrl,
            ),
          );

      if (mounted) {
        setState(() {
          _saving = false;
          _statusMessage = null;
          _pendingCoverBytes = null;
          _pendingAvatarBytes = null;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Profile updated successfully.')),
        );
        context.pop();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _statusMessage = null;
          _errorMessage = 'Could not save profile: $e';
        });
      }
    }
  }

  Widget _buildCoverVisual() {
    if (_pendingCoverBytes != null) {
      return RepaintBoundary(
        key: _coverCropKey,
        child: Transform.scale(
          scale: _coverScale,
          child: Image.memory(
            _pendingCoverBytes!,
            fit: BoxFit.cover,
            alignment: Alignment(0, _coverAlignY),
            width: double.infinity,
            height: double.infinity,
          ),
        ),
      );
    }

    final savedUrl = _coverCtrl.text.trim();
    if (savedUrl.isNotEmpty) {
      return CachedNetworkImage(
        imageUrl: GameCoverImage.resolveImageUrl(savedUrl) ?? savedUrl,
        fit: BoxFit.cover,
        memCacheWidth: 1200,
        width: double.infinity,
        height: double.infinity,
        placeholder: (_, __) => const _CoverFallbackBanner(),
        errorWidget: (_, __, ___) => const _CoverFallbackBanner(),
      );
    }

    return const _CoverFallbackBanner();
  }

  Widget _buildAvatarPreview() {
    if (_pendingAvatarBytes != null) {
      return Container(
        width: 68,
        height: 68,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: AppColors.bgSecondary, width: 3),
        ),
        child: ClipOval(
          child: Image.memory(
            _pendingAvatarBytes!,
            fit: BoxFit.cover,
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.bgSecondary, width: 3),
      ),
      child: PsAvatar(
        displayName: _displayNameCtrl.text.isEmpty
            ? 'Player'
            : _displayNameCtrl.text,
        imageUrl:
            _avatarCtrl.text.trim().isEmpty ? null : _avatarCtrl.text.trim(),
        radius: 31,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasPendingCover = _pendingCoverBytes != null;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Edit Profile'),
        actions: [
          TextButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? 'Saving...' : 'Save'),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.sm,
          AppSpacing.md,
          AppSpacing.xxl,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 660),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Interactive Hero Cover & Avatar Preview
                  Container(
                    decoration: BoxDecoration(
                      color: AppColors.bgSecondary,
                      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                      border: Border.all(color: AppColors.borderStrong),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Stack(
                          clipBehavior: Clip.none,
                          children: [
                            GestureDetector(
                              onTap: hasPendingCover
                                  ? null
                                  : _showCoverActionSheet,
                              onVerticalDragUpdate: hasPendingCover
                                  ? (details) {
                                      setState(() {
                                        _coverAlignY = (_coverAlignY -
                                                details.delta.dy / 90.0)
                                            .clamp(-1.0, 1.0);
                                        _coverAdjusted = true;
                                      });
                                    }
                                  : null,
                              child: SizedBox(
                                height: 170,
                                width: double.infinity,
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    ClipRect(child: _buildCoverVisual()),
                                    const IgnorePointer(
                                      child: DecoratedBox(
                                        decoration: BoxDecoration(
                                          gradient: LinearGradient(
                                            begin: Alignment.topCenter,
                                            end: Alignment.bottomCenter,
                                            colors: [
                                              Color(0x200A0C10),
                                              Color(0xD814161A),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                    Positioned(
                                      right: 12,
                                      top: 12,
                                      child: Material(
                                        color: const Color(0xCC0D1016),
                                        borderRadius: BorderRadius.circular(8),
                                        child: InkWell(
                                          onTap: _showCoverActionSheet,
                                          borderRadius:
                                              BorderRadius.circular(8),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 7,
                                            ),
                                            decoration: BoxDecoration(
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                              border: Border.all(
                                                color: AppColors.borderStrong,
                                              ),
                                            ),
                                            child: const Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(
                                                  Icons.photo_camera_outlined,
                                                  size: 15,
                                                  color: AppColors.textPrimary,
                                                ),
                                                SizedBox(width: 6),
                                                Text(
                                                  'Cover Image',
                                                  style: TextStyle(
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w600,
                                                    color:
                                                        AppColors.textPrimary,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    if (hasPendingCover)
                                      const Positioned(
                                        left: 12,
                                        top: 12,
                                        child: IgnorePointer(
                                          child: DecoratedBox(
                                            decoration: BoxDecoration(
                                              color: Color(0xCC0D1016),
                                              borderRadius: BorderRadius.all(
                                                Radius.circular(6),
                                              ),
                                            ),
                                            child: Padding(
                                              padding: EdgeInsets.symmetric(
                                                horizontal: 8,
                                                vertical: 4,
                                              ),
                                              child: Text(
                                                'Drag or slide to position',
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  color:
                                                      AppColors.textSecondary,
                                                  fontWeight: FontWeight.w500,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                            Positioned(
                              left: 16,
                              bottom: -24,
                              child: GestureDetector(
                                onTap: _selectAvatarImage,
                                child: Stack(
                                  children: [
                                    _buildAvatarPreview(),
                                    Positioned(
                                      right: 0,
                                      bottom: 0,
                                      child: Container(
                                        width: 24,
                                        height: 24,
                                        decoration: BoxDecoration(
                                          color: AppColors.psBlue,
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: AppColors.bgSecondary,
                                            width: 2,
                                          ),
                                        ),
                                        child: const Icon(
                                          Icons.edit_rounded,
                                          size: 12,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 34),
                        if (hasPendingCover)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.swap_vert_rounded,
                                      size: 15,
                                      color: AppColors.textSecondary,
                                    ),
                                    const SizedBox(width: 6),
                                    const Text(
                                      'Position',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                    Expanded(
                                      child: Slider(
                                        value: _coverAlignY,
                                        min: -1.0,
                                        max: 1.0,
                                        onChanged: (v) => setState(() {
                                          _coverAlignY = v;
                                          _coverAdjusted = true;
                                        }),
                                      ),
                                    ),
                                  ],
                                ),
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.zoom_in_rounded,
                                      size: 15,
                                      color: AppColors.textSecondary,
                                    ),
                                    const SizedBox(width: 6),
                                    const Text(
                                      'Zoom',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                    Expanded(
                                      child: Slider(
                                        value: _coverScale,
                                        min: 1.0,
                                        max: 2.0,
                                        onChanged: (v) => setState(() {
                                          _coverScale = v;
                                          _coverAdjusted = true;
                                        }),
                                      ),
                                    ),
                                  ],
                                ),
                                Row(
                                  children: [
                                    TextButton.icon(
                                      onPressed: _selectCoverImage,
                                      icon: const Icon(
                                        Icons.refresh_rounded,
                                        size: 16,
                                      ),
                                      label: const Text('Pick Another'),
                                    ),
                                    const Spacer(),
                                    TextButton(
                                      onPressed: () => setState(() {
                                        _pendingCoverBytes = null;
                                        _coverAlignY = 0.0;
                                        _coverScale = 1.0;
                                        _coverAdjusted = false;
                                      }),
                                      child: const Text('Discard'),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          )
                        else
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                            child: Text(
                              'Tap Cover Image to upload and frame a banner, or tap your avatar to update it.',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                      ],
                    ),
                  ),

                  if (_errorMessage != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.danger.withValues(alpha: 0.12),
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusSm),
                        border: Border.all(
                          color: AppColors.danger.withValues(alpha: 0.45),
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.error_outline_rounded,
                            size: 18,
                            color: AppColors.danger,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _errorMessage!,
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: 18),
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    decoration: BoxDecoration(
                      color: AppColors.bgSecondary,
                      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextFormField(
                          controller: _displayNameCtrl,
                          onChanged: (_) => setState(() {}),
                          decoration:
                              const InputDecoration(labelText: 'Display Name'),
                          validator: (v) =>
                              Validators.requiredField(v, label: 'Display Name'),
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _bioCtrl,
                          maxLines: 3,
                          decoration: const InputDecoration(labelText: 'Bio'),
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _genreCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Favorite Genre',
                            hintText: 'e.g. Action RPG, Soulslike, Indie',
                          ),
                        ),
                        const SizedBox(height: 10),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: () =>
                                setState(() => _showUrlFields = !_showUrlFields),
                            icon: Icon(
                              _showUrlFields
                                  ? Icons.expand_less_rounded
                                  : Icons.link_rounded,
                              size: 16,
                            ),
                            label: Text(
                              _showUrlFields
                                  ? 'Hide Image URLs'
                                  : 'Paste Image URLs Instead',
                            ),
                          ),
                        ),
                        if (_showUrlFields) ...[
                          const SizedBox(height: 8),
                          TextFormField(
                            controller: _avatarCtrl,
                            onChanged: (_) => setState(() {}),
                            decoration: const InputDecoration(
                              labelText: 'Avatar URL (optional)',
                            ),
                            validator: Validators.optionalUrl,
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _coverCtrl,
                            onChanged: (_) => setState(() {
                              _pendingCoverBytes = null;
                            }),
                            decoration: const InputDecoration(
                              labelText: 'Cover Image URL (optional)',
                            ),
                            validator: Validators.optionalUrl,
                          ),
                        ],
                      ],
                    ),
                  ),

                  const SizedBox(height: 20),
                  ElevatedButton(
                    onPressed: _saving ? null : _save,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Text(
                        _saving
                            ? (_statusMessage ?? 'Saving...')
                            : 'Save Changes',
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CoverFallbackBanner extends StatelessWidget {
  const _CoverFallbackBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF101929),
            Color(0xFF13151B),
            Color(0xFF1A1E28),
          ],
        ),
      ),
    );
  }
}
