import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_error.dart';
import '../../../core/profile/user_profile_provider.dart';
import '../../auth/providers/app_mode_provider.dart';
import '../../home/providers/home_provider.dart';
import '../data/kyc_upload_service.dart';

final kycImagePickerProvider = Provider<ImagePicker>((ref) => ImagePicker());

class WorkerKycScreen extends ConsumerStatefulWidget {
  const WorkerKycScreen({super.key});

  @override
  ConsumerState<WorkerKycScreen> createState() => _WorkerKycScreenState();
}

class _WorkerKycScreenState extends ConsumerState<WorkerKycScreen> {
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _bioCtrl = TextEditingController();
  final _nicCtrl = TextEditingController();
  final _qualificationsCtrl = TextEditingController();
  final _referencesCtrl = TextEditingController();
  final _guarantorCtrl = TextEditingController();
  final _guarantorPhoneCtrl = TextEditingController();
  final Set<int> _selectedCategoryIds = {};
  final Set<String> _uploadedDocuments = {};
  final Map<String, XFile> _pendingDocuments = {};
  double _radiusKm = 15;
  bool _saving = false;
  bool _prefilledProfile = false;
  String? _uploadingDocument;
  int _uploadAttempt = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _prefillProfile());
  }

  Future<void> _prefillProfile() async {
    if (_prefilledProfile) return;
    _prefilledProfile = true;
    try {
      final profile = await ref.read(userProfileProvider.future);
      if (!mounted) return;
      if (_nameCtrl.text.isEmpty && profile.name.isNotEmpty) {
        _nameCtrl.text = profile.name;
      }
      if (_phoneCtrl.text.isEmpty && profile.phone.isNotEmpty) {
        _phoneCtrl.text = profile.phone;
      }
    } catch (_) {
      // Fields stay editable if profile cannot be fetched.
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _bioCtrl.dispose();
    _nicCtrl.dispose();
    _qualificationsCtrl.dispose();
    _referencesCtrl.dispose();
    _guarantorCtrl.dispose();
    _guarantorPhoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _captureAndUpload(
    String docType,
    String label,
    CameraDevice camera, {
    ImageSource source = ImageSource.camera,
  }) async {
    if (_uploadingDocument != null) return;
    setState(() {
      _uploadingDocument = docType;
      _uploadAttempt = 0;
    });
    try {
      final image =
          _pendingDocuments[docType] ??
          await ref.read(kycImagePickerProvider).pickImage(
            source: source,
            preferredCameraDevice: camera,
            imageQuality: 85,
            maxWidth: 2000,
            maxHeight: 2000,
          );
      if (image == null) return;
      final mimeType = kycImageMimeType(image);
      if (mimeType == null) {
        if (mounted) {
          _showMessage('Choose a JPEG, PNG, or WebP image for $label.');
        }
        return;
      }
      _pendingDocuments[docType] = image;

      await _uploadImage(docType, label, image);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Could not upload $label: ${formatApiError(error, fallback: 'Upload failed.')}',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _uploadingDocument = null);
    }
  }

  Future<void> _chooseSourceAndUpload(
    String docType,
    String label,
    CameraDevice camera,
  ) async {
    if (_uploadingDocument != null) return;
    if (_pendingDocuments.containsKey(docType)) {
      await _captureAndUpload(docType, label, camera);
      return;
    }

    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined),
              title: Text('Take $label photo'),
              onTap: () => Navigator.pop(sheetContext, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text('Attach existing $label image'),
              onTap: () => Navigator.pop(sheetContext, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;
    await _captureAndUpload(docType, label, camera, source: source);
  }

  Future<void> _uploadImage(String docType, String label, XFile image) async {
    await uploadKycDocument(
      dio: ref.read(dioProvider),
      image: image,
      docType: docType,
      onAttempt: (attempt) {
        if (mounted) setState(() => _uploadAttempt = attempt);
      },
    );
    if (!mounted) return;
    setState(() {
      _uploadedDocuments.add(docType);
      _pendingDocuments.remove(docType);
    });
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('$label uploaded securely')));
  }

  Widget _documentTile(
    String docType,
    String label,
    IconData icon,
    CameraDevice camera, {
    bool allowGallery = false,
  }) {
    final uploaded = _uploadedDocuments.contains(docType);
    final uploading = _uploadingDocument == docType;
    final hasPending = _pendingDocuments.containsKey(docType);
    return Card(
      child: ListTile(
        leading: Icon(
          uploaded ? Icons.check_circle : icon,
          color: uploaded ? Colors.green : Colors.blue,
        ),
        title: Text(label),
        subtitle: Text(
          uploading
              ? 'Checking connection and uploading ($_uploadAttempt/$kycUploadMaxAttempts)…'
              : uploaded
              ? 'Uploaded'
              : hasPending
              ? 'Upload failed. Tap to retry the saved image'
              : allowGallery
              ? 'Take a photo or attach an existing image'
              : 'Capture using camera',
        ),
        trailing: uploading
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : allowGallery && !hasPending
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Take $label photo',
                    onPressed: _uploadingDocument == null
                        ? () => _captureAndUpload(
                            docType,
                            label,
                            camera,
                            source: ImageSource.camera,
                          )
                        : null,
                    icon: const Icon(Icons.camera_alt_outlined),
                  ),
                  IconButton(
                    tooltip: 'Attach existing $label image',
                    onPressed: _uploadingDocument == null
                        ? () => _captureAndUpload(
                            docType,
                            label,
                            camera,
                            source: ImageSource.gallery,
                          )
                        : null,
                    icon: const Icon(Icons.photo_library_outlined),
                  ),
                ],
              )
            : const Icon(Icons.camera_alt_outlined),
        onTap: _uploadingDocument == null
            ? () => allowGallery
                  ? _chooseSourceAndUpload(docType, label, camera)
                  : _captureAndUpload(docType, label, camera)
            : null,
      ),
    );
  }

  Future<void> _submit() async {
    final name = _nameCtrl.text.trim();
    final phone = _phoneCtrl.text.trim();
    final bio = _bioCtrl.text.trim();
    final qualifications = _qualificationsCtrl.text.trim();
    final nic = _nicCtrl.text.trim();

    if (name.isEmpty || bio.isEmpty || qualifications.isEmpty) {
      _showMessage('Enter your full name, experience bio, and qualifications');
      return;
    }
    if (!RegExp(r'^[+0-9()\-\s]{7,20}$').hasMatch(phone)) {
      _showMessage('Enter a valid phone number');
      return;
    }
    if (!RegExp(r'^([0-9]{9}[vVxX]|[0-9]{12})$').hasMatch(nic)) {
      _showMessage('Enter a valid Sri Lankan NIC number');
      return;
    }
    if (_selectedCategoryIds.isEmpty) {
      _showMessage('Select at least one worker skill');
      return;
    }
    final referenceLinks = _referencesCtrl.text
        .split(RegExp(r'[\r\n,]+'))
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)
        .toList();
    if (referenceLinks.any((value) => !value.startsWith('https://'))) {
      _showMessage('Reference links must start with https://');
      return;
    }

    setState(() => _saving = true);
    try {
      await ref
          .read(dioProvider)
          .put(
            '/kyc/details',
            data: {
              'name': name,
              'phone': phone,
              'bio': bio,
              'nicNumber': nic,
              'qualifications': qualifications,
              'referenceLinks': referenceLinks,
              'categoryIds': _selectedCategoryIds.toList(),
              'serviceRadius': _radiusKm.round(),
              'guarantorName': _guarantorCtrl.text.trim(),
              'guarantorPhone': _guarantorPhoneCtrl.text.trim(),
            },
          );
      await ref.read(appModeProvider.notifier).setWorkerKycStatus('PENDING');
      ref.invalidate(userProfileProvider);
      if (mounted) {
        _showMessage('KYC submitted. Your profile is pending admin review.');
        context.go('/');
      }
    } catch (error) {
      if (mounted) {
        _showMessage(
          'Could not submit KYC: ${formatApiError(error, fallback: 'Submission failed.')}',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final bottomNavigationInset = MediaQuery.of(context).viewPadding.bottom;
    final categoriesAsync = ref.watch(categoriesProvider);
    final profile = ref.watch(userProfileProvider).asData?.value;
    final rejectionReason = profile?.workerKycRejectionReason;
    final loadingCategories = categoriesAsync.isLoading;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Worker profile and KYC'),
        actions: [
          IconButton(
            tooltip: 'Return home',
            onPressed: _saving ? null : () => context.go('/'),
            icon: const Icon(Icons.home_rounded),
          ),
        ],
      ),
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (rejectionReason != null && rejectionReason.trim().isNotEmpty) ...[
              Card(
                color: const Color(0xFFFFEBEE),
                child: ListTile(
                  leading: Icon(
                    Icons.warning_amber_rounded,
                    color: Theme.of(context).colorScheme.error,
                  ),
                  title: const Text(
                    'Previous submission needs updates',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text(rejectionReason),
                ),
              ),
              const SizedBox(height: 12),
            ],
            const Text(
              'Basic worker details',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _nameCtrl,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Full name'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Phone number'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _bioCtrl,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: 'Worker profile / experience',
              ),
            ),
            const SizedBox(height: 18),
            const Text(
              'Niche skills',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            categoriesAsync.when(
              loading: () => const LinearProgressIndicator(),
              error: (error, _) => Row(
                children: [
                  Expanded(
                    child: Text(
                      'Could not load worker skills: ${formatApiError(error, fallback: 'Please retry.')}',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Retry skills',
                    onPressed: () => ref.invalidate(categoriesProvider),
                    icon: const Icon(Icons.refresh_rounded),
                  ),
                ],
              ),
              data: (categories) => Wrap(
                spacing: 8,
                children: categories.map((category) {
                  return FilterChip(
                    label: Text(category.nameEn),
                    selected: _selectedCategoryIds.contains(category.id),
                    onSelected: (selected) => setState(() {
                      if (selected) {
                        _selectedCategoryIds.add(category.id);
                      } else {
                        _selectedCategoryIds.remove(category.id);
                      }
                    }),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _qualificationsCtrl,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: 'Qualifications and training',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _referencesCtrl,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: 'Reference links (one HTTPS URL per line)',
                hintText: 'https://example.com/reference',
              ),
            ),
            const SizedBox(height: 18),
            const Text(
              'Sri Lankan NIC details',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _nicCtrl,
              decoration: const InputDecoration(
                labelText: 'NIC number (9 digits + V/X or 12 digits)',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _guarantorCtrl,
              decoration: const InputDecoration(
                labelText: 'Referee / guarantor name',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _guarantorPhoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Referee phone'),
            ),
            const SizedBox(height: 18),
            const Text(
              'Identity documents',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const Text(
              'Take a photo or attach an existing image for your NIC front and back. Selfie must be captured live with your camera.',
            ),
            const SizedBox(height: 8),
            _documentTile(
              'nic_front',
              'NIC front',
              Icons.badge_outlined,
              CameraDevice.rear,
              allowGallery: true,
            ),
            _documentTile(
              'nic_back',
              'NIC back',
              Icons.badge_outlined,
              CameraDevice.rear,
              allowGallery: true,
            ),
            _documentTile(
              'selfie',
              'Selfie',
              Icons.face_retouching_natural_outlined,
              CameraDevice.front,
            ),
            const SizedBox(height: 18),
            Text(
              'Service radius (${_radiusKm.round()} km)',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            Slider(
              value: _radiusKm,
              min: 5,
              max: 50,
              divisions: 9,
              label: '${_radiusKm.round()} km',
              onChanged: (value) => setState(() => _radiusKm = value),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
      bottomNavigationBar: Padding(
        padding: EdgeInsets.fromLTRB(16, 8, 16, bottomNavigationInset + 12),
        child: ElevatedButton(
          onPressed:
              _saving ||
                  loadingCategories ||
                  _uploadingDocument != null ||
                  _uploadedDocuments.length != 3
              ? null
              : _submit,
          child: Text(_saving ? 'Submitting…' : 'Submit KYC for review'),
        ),
      ),
    );
  }
}
