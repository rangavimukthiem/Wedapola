import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:geolocator/geolocator.dart';
import '../../../core/location/location_service.dart';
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
  bool _equipmentProvided = false;
  bool _nearHazard = false;
  bool _submitting = false;
  bool _loadingLocation = true;
  String? _locationError;
  Position? _currentPosition;
  late DateTime _startDate;
  late DateTime _endDate;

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

      await ref
          .read(activeJobProvider.notifier)
          .postJobRequest(
            categoryId: _selectedCategoryId,
            categoryName: _selectedCategoryName,
            description: _descCtrl.text.trim(),
            equipmentProvided: _equipmentProvided,
            nearHazard: _nearHazard,
            locationLabel: _locationCtrl.text.trim(),
            latitude: position.latitude,
            longitude: position.longitude,
            startDate: _startDate,
            endDate: _endDate,
          );
      if (mounted) context.go('/active-job');
    } catch (error) {
      if (mounted) {
        setState(() => _submitting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(error.toString().replaceFirst('Exception: ', '')),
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

  String _formatDate(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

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
            data: (cats) => DropdownButtonFormField<int>(
              initialValue: cats.any((c) => c.id == _selectedCategoryId)
                  ? _selectedCategoryId
                  : cats.first.id,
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
            ),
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
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.event_available_outlined),
                  title: const Text('Start date'),
                  subtitle: Text(_formatDate(_startDate)),
                  trailing: const Icon(Icons.calendar_today_outlined),
                  onTap: _submitting ? null : _selectStartDate,
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.event_busy_outlined),
                  title: const Text('End date'),
                  subtitle: Text(_formatDate(_endDate)),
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
