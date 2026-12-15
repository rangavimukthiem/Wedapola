import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:geolocator/geolocator.dart';
import '../../../core/location/location_service.dart';
import '../../../core/network/api_error.dart';
import '../../../core/utils/date_format.dart';
import '../../home/data/home_repository.dart';
import '../../home/providers/home_provider.dart';
import '../providers/active_job_provider.dart';

class PostJobScreen extends ConsumerStatefulWidget {
  const PostJobScreen({super.key});

  @override
  ConsumerState<PostJobScreen> createState() => _PostJobScreenState();
}

class _PostJobScreenState extends ConsumerState<PostJobScreen> {
  final _descCtrl = TextEditingController();
  final _locationCtrl = TextEditingController();
  int _selectedCategoryId = 14;
  String _selectedCategoryName = 'Electrical & Wiring';
  String _urgency = 'MEDIUM';
  bool _equipmentProvided = false;
  bool _nearHazard = false;
  bool _submitting = false;
  bool _loadingLocation = true;
  String? _locationError;
  Position? _currentPosition;
  late DateTime _startDate;
  late DateTime _endDate;

  static const _urgencyOptions = [
    ('LOW', 'Flexible'),
    ('MEDIUM', 'Normal'),
    ('HIGH', 'Urgent'),
    ('EMERGENCY', 'Emergency'),
  ];

  @override
  void initState() {
    super.initState();
    _startDate = DateUtils.dateOnly(DateTime.now());
    _endDate = _startDate.add(const Duration(days: 7));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadDeviceLocation();
    });
  }

  @override
  void dispose() {
    _descCtrl.dispose();
    _locationCtrl.dispose();
    super.dispose();
  }

  Future<Position?> _loadDeviceLocation() async {
    if (mounted) {
      setState(() {
        _loadingLocation = true;
        _locationError = null;
      });
    }

    try {
      final position = await LocationService.getCurrentPosition();
      String areaLabel;
      String? areaError;
      try {
        areaLabel = await LocationService.getAreaLabel(position);
      } catch (_) {
        areaLabel =
            'GPS ${position.latitude.toStringAsFixed(5)}, '
            '${position.longitude.toStringAsFixed(5)}';
        areaError = 'Could not identify the area. Using GPS coordinates.';
      }

      if (mounted) {
        setState(() {
          _currentPosition = position;
          _locationCtrl.text = areaLabel;
          _locationError = areaError;
        });
      }
      return position;
    } catch (error) {
      if (mounted) {
        setState(() => _locationError = error.toString());
      }
      return null;
    } finally {
      if (mounted) setState(() => _loadingLocation = false);
    }
  }

  Future<void> _submitJob() async {
    if (_descCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a job description')),
      );
      return;
    }

    setState(() => _submitting = true);
    try {
      final position = _currentPosition ?? await _loadDeviceLocation();
      if (position == null) {
        throw LocationAccessException(
          _locationError ?? 'Could not get your device location.',
        );
      }

      final categories = ref.read(categoriesProvider).asData?.value;
      var categoryId = _selectedCategoryId;
      var categoryName = _selectedCategoryName;
      if (categories != null &&
          categories.isNotEmpty &&
          !categories.any((c) => c.id == categoryId)) {
        final first = categories.first;
        categoryId = first.id;
        categoryName = first.nameEn;
      }

      await ref
          .read(activeJobProvider.notifier)
          .postJobRequest(
            categoryId: categoryId,
            categoryName: categoryName,
            description: _descCtrl.text.trim(),
            equipmentProvided: _equipmentProvided,
            nearHazard: _nearHazard,
            locationLabel: _locationCtrl.text.trim(),
            latitude: position.latitude,
            longitude: position.longitude,
            startDate: _startDate,
            endDate: _endDate,
            urgency: _urgency,
          );
      if (mounted) context.go('/active-job');
    } catch (error) {
      if (mounted) {
        setState(() => _submitting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              formatApiError(error, fallback: 'Could not post this job.'),
            ),
          ),
        );
      }
    }
  }

  Future<void> _selectStartDate() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final selectedDate = await showDatePicker(
      context: context,
      initialDate: _startDate.isBefore(today) ? today : _startDate,
      firstDate: today,
      lastDate: DateTime(2100),
    );
    if (selectedDate == null || !mounted) return;
    setState(() {
      _startDate = DateUtils.dateOnly(selectedDate);
      if (_endDate.isBefore(_startDate)) _endDate = _startDate;
    });
  }

  Future<void> _selectEndDate() async {
    final selectedDate = await showDatePicker(
      context: context,
      initialDate: _endDate.isBefore(_startDate) ? _startDate : _endDate,
      firstDate: _startDate,
      lastDate: DateTime(2100),
    );
    if (selectedDate != null && mounted) {
      setState(() => _endDate = DateUtils.dateOnly(selectedDate));
    }
  }

  @override
  Widget build(BuildContext context) {
    final catsAsync = ref.watch(categoriesProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Post Job Request')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Service Category',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          catsAsync.when(
            data: (cats) {
              final ServiceCategory selectedCategory = cats.firstWhere(
                (c) => c.id == _selectedCategoryId,
                orElse: () => cats.first,
              );
              return DropdownButtonFormField<int>(
                initialValue: selectedCategory.id,
                items: cats
                    .map(
                      (c) => DropdownMenuItem(
                        value: c.id,
                        child: Text('${c.nameEn} (${c.nameSi})'),
                      ),
                    )
                    .toList(),
                onChanged: (val) {
                  if (val == null) return;
                  final found = cats.firstWhere((c) => c.id == val);
                  setState(() {
                    _selectedCategoryId = found.id;
                    _selectedCategoryName = found.nameEn;
                  });
                },
              );
            },
            loading: () => const LinearProgressIndicator(),
            error: (_, _) => const Text('Using default Electrical category'),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _descCtrl,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Describe the issue / work needed',
              hintText: 'e.g. Trip switch trips whenever AC is turned on',
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Urgency',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: _urgencyOptions.map((option) {
              final (value, label) = option;
              return ChoiceChip(
                label: Text(label),
                selected: _urgency == value,
                onSelected: _submitting
                    ? null
                    : (_) => setState(() => _urgency = value),
              );
            }).toList(),
          ),
          const SizedBox(height: 16),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.event_available_outlined),
                  title: const Text('Start date'),
                  subtitle: Text(formatIsoDate(_startDate)),
                  trailing: const Icon(Icons.calendar_today_outlined),
                  onTap: _submitting ? null : _selectStartDate,
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.event_busy_outlined),
                  title: const Text('End date'),
                  subtitle: Text(formatIsoDate(_endDate)),
                  trailing: const Icon(Icons.calendar_today_outlined),
                  onTap: _submitting ? null : _selectEndDate,
                ),
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'This request stops appearing in search after its end date.',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _locationCtrl,
            decoration:
                const InputDecoration(
                  labelText: 'Detected area or landmark',
                  helperText:
                      'Automatically detected. Tap to correct if needed.',
                  prefixIcon: Icon(Icons.location_on_outlined),
                ).copyWith(
                  helperText: _loadingLocation
                      ? 'Getting your area from device location...'
                      : _locationError ??
                            'Automatically detected. Tap to correct if needed.',
                  helperStyle: _locationError == null
                      ? null
                      : TextStyle(color: Theme.of(context).colorScheme.error),
                  suffixIcon: _loadingLocation
                      ? const Padding(
                          padding: EdgeInsets.all(14),
                          child: SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        )
                      : IconButton(
                          tooltip: 'Refresh device location',
                          onPressed: _submitting ? null : _loadDeviceLocation,
                          icon: const Icon(Icons.my_location_rounded),
                        ),
                ),
          ),
          const SizedBox(height: 12),
          SwitchListTile(
            title: const Text('Equipment / Ladder Provided'),
            subtitle: const Text(
              'Turn ON if customer already has tools/ladder on site',
            ),
            value: _equipmentProvided,
            onChanged: (v) => setState(() => _equipmentProvided = v),
          ),
          SwitchListTile(
            title: const Text('Near Power Lines / Fragile Roof'),
            subtitle: const Text('Alerts worker to bring safety gear'),
            value: _nearHazard,
            onChanged: (v) => setState(() => _nearHazard = v),
          ),
          const SizedBox(height: 20),
          ElevatedButton.icon(
            onPressed: _submitting || _loadingLocation ? null : _submitJob,
            icon: _loadingLocation
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.send_rounded),
            label: Text(
              _loadingLocation
                  ? 'Detecting your area...'
                  : _submitting
                  ? 'Matching Nearby Workers...'
                  : 'Post Request & Get Quotes',
            ),
          ),
        ],
      ),
    );
  }
}
