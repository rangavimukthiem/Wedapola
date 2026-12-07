import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/network/api_client.dart';
import '../../../core/profile/user_profile_provider.dart';
import '../../auth/providers/app_mode_provider.dart';
import '../data/kyc_upload_service.dart';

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
  final _picker = ImagePicker();
  final Set<int> _selectedCategoryIds = {};
  final Set<String> _uploadedDocuments = {};
  final Map<String, XFile> _pendingDocuments = {};
  List<Map<String, dynamic>> _categories = [];
  String? _categoryError;
  double _radiusKm = 15;
  bool _loadingCategories = true;
  bool _saving = false;
  String? _uploadingDocument;
  int _uploadAttempt = 0;

  String _errorMessage(Object error) {
    if (error is DioException) {
      final responseData = error.response?.data;
      if (responseData is Map && responseData['error'] is String) {
        return responseData['error'] as String;
      }
      if (error.response == null) {
        return 'Cannot reach the Wedapola API. Check your connection.';
      }
    }
    return error.toString().replaceFirst('Exception: ', '');
  }

  @override
  void initState() {
    super.initState();
    _loadCategories();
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

  Future<void> _loadCategories() async {
    try {
      final response = await ref.read(dioProvider).get('/categories');
      if (response.data is! List) {
        throw const FormatException('The categories response was invalid');
      }
      if (!mounted) return;
      setState(() {
        _categories = (response.data as List)
            .map((item) => Map<String, dynamic>.from(item as Map))
            .toList();
        _loadingCategories = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _categoryError = error.toString();
        _loadingCategories = false;
      });
    }
  }

  Future<void> _captureAndUpload(
    String docType,
    String label,
    CameraDevice camera,
  ) async {
    if (_uploadingDocument != null) return;
    setState(() {
      _uploadingDocument = docType;
      _uploadAttempt = 0;
    });
    try {
      final image =
          _pendingDocuments[docType] ??
          await _picker.pickImage(
            source: ImageSource.camera,
            preferredCameraDevice: camera,
            imageQuality: 85,
            maxWidth: 2000,
            maxHeight: 2000,
          );
      if (image == null) return;
      _pendingDocuments[docType] = image;

      await _uploadImage(docType, label, image);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not upload $label: ${_errorMessage(error)}'),
        ),
      );
    } finally {
      if (mounted) setState(() => _uploadingDocument = null);
    }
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
    CameraDevice camera,
  ) {
    final uploaded = _uploadedDocuments.contains(docType);
    final uploading = _uploadingDocument == docType;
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
              ? 'Captured and uploaded'
              : _pendingDocuments.containsKey(docType)
              ? 'Upload failed. Tap to retry the saved image'
              : 'Capture using camera',
        ),
        trailing: uploading
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.camera_alt_outlined),
        onTap: _uploadingDocument == null
            ? () => _captureAndUpload(docType, label, camera)
            : null,
      ),
    );
  }

  Future<void> _submit() async {
    final nic = _nicCtrl.text.trim();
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
              'name': _nameCtrl.text.trim(),
              'phone': _phoneCtrl.text.trim(),
              'bio': _bioCtrl.text.trim(),
              'nicNumber': nic,
              'qualifications': _qualificationsCtrl.text.trim(),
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
        _showMessage('Could not submit KYC: ${_errorMessage(error)}');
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
            if (_loadingCategories) const LinearProgressIndicator(),
            if (_categoryError != null)
              Text(
                'Could not load worker skills: $_categoryError',
                style: const TextStyle(color: Colors.red),
              ),
            if (!_loadingCategories && _categoryError == null)
              Wrap(
                spacing: 8,
                children: _categories.map((category) {
                  final id = int.tryParse('${category['id']}');
                  if (id == null) return const SizedBox.shrink();
                  return FilterChip(
                    label: Text('${category['name_en'] ?? 'Skill'}'),
                    selected: _selectedCategoryIds.contains(id),
                    onSelected: (selected) => setState(() {
                      if (selected) {
                        _selectedCategoryIds.add(id);
                      } else {
                        _selectedCategoryIds.remove(id);
                      }
                    }),
                  );
                }).toList(),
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
              'Capture identity documents',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const Text(
              'Each document is captured with your camera and uploaded privately. Gallery uploads are not used.',
            ),
            const SizedBox(height: 8),
            _documentTile(
              'nic_front',
              'NIC front',
              Icons.badge_outlined,
              CameraDevice.rear,
            ),
            _documentTile(
              'nic_back',
              'NIC back',
              Icons.badge_outlined,
              CameraDevice.rear,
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
                  _loadingCategories ||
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
