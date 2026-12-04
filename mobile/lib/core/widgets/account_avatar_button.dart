import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../network/api_client.dart';

class AccountAvatarButton extends ConsumerStatefulWidget {
  const AccountAvatarButton({super.key});

  @override
  ConsumerState<AccountAvatarButton> createState() =>
      _AccountAvatarButtonState();
}

class _AccountAvatarButtonState extends ConsumerState<AccountAvatarButton> {
  final ImagePicker _imagePicker = ImagePicker();
  String? _avatarUrl;
  bool _isUploading = false;

  @override
  void initState() {
    super.initState();
    _loadAvatar();
  }

  Future<void> _loadAvatar() async {
    try {
      final response = await ref.read(dioProvider).get('/users/me');
      final data = response.data;
      final profile = data is Map ? data['profile'] : null;
      final avatarUrl = profile is Map
          ? profile['avatar_url']?.toString()
          : null;
      if (mounted) {
        setState(() => _avatarUrl = avatarUrl);
      }
    } on DioException catch (error) {
      if (mounted) {
        _showMessage(
          _serverMessage(error, 'Could not load your profile photo.'),
        );
      }
    }
  }

  Future<void> _selectAndUploadAvatar() async {
    XFile? image;
    try {
      image = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 85,
      );
    } catch (error) {
      if (mounted) _showMessage('Could not open your photos: $error');
      return;
    }
    if (image == null || !mounted) return;

    final detectedMimeType = image.mimeType ?? _mimeTypeFromPath(image.path);
    final mimeType = detectedMimeType == 'image/jpg'
        ? 'image/jpeg'
        : detectedMimeType;
    if (mimeType == null ||
        !const {'image/jpeg', 'image/png', 'image/webp'}.contains(mimeType)) {
      _showMessage('Choose a JPEG, PNG, or WebP image.');
      return;
    }

    setState(() => _isUploading = true);
    try {
      final extension = mimeType.split('/').last.replaceFirst('jpeg', 'jpg');
      final multipartFile = MultipartFile.fromBytes(
        await image.readAsBytes(),
        filename: 'avatar.$extension',
        contentType: DioMediaType.parse(mimeType),
      );
      final response = await ref
          .read(dioProvider)
          .post(
            '/users/me/avatar',
            data: FormData.fromMap({'avatar': multipartFile}),
          );
      final data = response.data;
      final avatarUrl = data is Map ? data['avatarUrl']?.toString() : null;
      if (avatarUrl == null || avatarUrl.isEmpty) {
        throw const FormatException(
          'The server did not return the updated profile photo.',
        );
      }
      if (mounted) {
        setState(() => _avatarUrl = avatarUrl);
        _showMessage('Profile photo updated.');
      }
    } on DioException catch (error) {
      if (mounted) {
        _showMessage(
          _serverMessage(error, 'Could not update your profile photo.'),
        );
      }
    } on FormatException catch (error) {
      if (mounted) _showMessage(error.message);
    } catch (error) {
      if (mounted) _showMessage('Could not update your profile photo: $error');
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  String? _mimeTypeFromPath(String path) {
    final extension = path.split('.').last.toLowerCase();
    switch (extension) {
      case 'jpg':
      case 'jpeg':
        return 'image/jpeg';
      case 'png':
        return 'image/png';
      case 'webp':
        return 'image/webp';
      default:
        return null;
    }
  }

  String _serverMessage(DioException error, String fallback) {
    final responseData = error.response?.data;
    if (responseData is Map && responseData['error'] is String) {
      return responseData['error'] as String;
    }
    return fallback;
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return IconButton(
      tooltip: 'Change profile photo',
      onPressed: _isUploading ? null : _selectAndUploadAvatar,
      icon: _isUploading
          ? const SizedBox(
              width: 30,
              height: 30,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : CircleAvatar(
              radius: 19,
              backgroundColor: colorScheme.primaryContainer,
              child: _avatarUrl == null
                  ? Icon(
                      Icons.person_rounded,
                      color: colorScheme.onPrimaryContainer,
                    )
                  : ClipOval(
                      child: Image.network(
                        _avatarUrl!,
                        width: 38,
                        height: 38,
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) => Icon(
                          Icons.person_rounded,
                          color: colorScheme.onPrimaryContainer,
                        ),
                      ),
                    ),
            ),
    );
  }
}
