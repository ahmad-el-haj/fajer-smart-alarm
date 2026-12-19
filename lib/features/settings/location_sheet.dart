import 'package:geolocator/geolocator.dart' show Geolocator;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../data/city_catalog.dart';
import '../../models/app_location.dart';
import '../../services/location_service.dart';
import '../../services/place_search.dart';
import '../../state/app_controller.dart';
import '../../theme/app_theme.dart';

Future<void> showLocationSheet(BuildContext context, {bool gps = false}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _LocationSheet(gps),
  );
}

class _LocationSheet extends StatefulWidget {
  const _LocationSheet(this.gps);
  final bool gps;

  @override
  State<_LocationSheet> createState() => _LocationSheetState();
}

class _LocationSheetState extends State<_LocationSheet>
    with WidgetsBindingObserver {
  bool _returning = false;
  bool _launchFailed = false;

  bool _searching = false;
  String? _searchMessage;
  List<AppLocation> _remote = const [];
  String? _country;
  String? _region;

  Future<void> _search() async {
    if (_searching || _query.trim().length < 2) return;
    final query = _query;
    FocusScope.of(context).unfocus();
    setState(() {
      _searching = true;
      _searchMessage = null;
    });
    try {
      final matches = await PlaceSearch.find(query);
      if (mounted && query == _query) {
        _remote = matches;
        _country = _region = null;
        if (matches.isEmpty) _searchMessage = 'جرّب اسم البلدة بلغة أخرى.';
      }
    } on Object {
      if (mounted && query == _query) {
        _searchMessage = 'تعذّر البحث العالمي. أعد المحاولة أو اختر مدينة محلية.';
      }
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<AppLocation?> _confirm(AppLocation place) async {
    if (!mounted || ModalRoute.of(context)?.isCurrent != true) return null;
    final zones = tz.timeZoneDatabase.locations.keys.toList()..sort();
    var zone = place.source == LocationSource.gps ? tz.local.name : '';
    final form = GlobalKey<FormState>();
    return showDialog<AppLocation>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('تأكيد الموقع والتوقيت'),
        scrollable: true,
        content: Form(key: form, child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('${place.cityLabel} ${place.countryName}'),
          Text('${place.latitude.toStringAsFixed(4)}, ${place.longitude.toStringAsFixed(4)}',
              textDirection: TextDirection.ltr),
          if (place.approximate) const Text('الموقع تقريبي؛ يمكنك اختيار البلدة يدوياً.'),
          const Text('تحقّق من المنطقة الزمنية. سيحل هذا الموقع محل المحفوظ ولن يتغيّر تلقائياً عند السفر.'),
          DropdownButtonFormField<String>(
            initialValue: zones.contains(zone) ? zone : null,
            validator: (id) => zones.contains(id) ? null : 'اختر توقيت الموقع',
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'المنطقة الزمنية'),
            items: [for (final id in zones) DropdownMenuItem(value: id, child: Text(id))],
            onChanged: (value) => zone = value ?? '',
          ),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('إلغاء')),
          FilledButton(onPressed: () {
            if (form.currentState?.validate() == true) {
              Navigator.pop(dialog, place.copyWith(zone: zone));
            }
          }, child: const Text('اعتماد الموقع')),
        ],
      ),
    );
  }

  Future<void> _detect() async {
    final controller = context.read<AppController>();
    if (controller.isLocating) {
      return;
    }
    setState(() => _launchFailed = false);
    if (!await controller.detectLocation(_confirm)) return;
    if (!mounted || ModalRoute.of(context)?.isCurrent != true ||
        controller.locationError != null ||
        controller.settings.location?.source != LocationSource.gps) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم تحديد موقعك بنجاح')),
    );
    Navigator.of(context).pop();
  }

  Future<void> _settings(bool services) async {
    _returning = true;
    try {
      if (await (services ? Geolocator.openLocationSettings() : Geolocator.openAppSettings())) return;
    } on Object {
      // Some vendor builds have no matching settings activity.
    }
    _returning = false;
    if (mounted) setState(() => _launchFailed = true);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_returning && state == AppLifecycleState.resumed) {
      _returning = false;
      if (ModalRoute.of(context)?.isCurrent == true) _detect();
    }
  }

  final _searchController = TextEditingController();
  final _latitudeController = TextEditingController();
  final _longitudeController = TextEditingController();
  final _cityController = TextEditingController();
  final _countryController = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.gps) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _detect();
      });
    }
    final location = context.read<AppController>().settings.location;
    if (location != null) {
      _latitudeController.text = location.latitude.toStringAsFixed(5);
      _longitudeController.text = location.longitude.toStringAsFixed(5);
      _cityController.text = location.cityLabel;
      _countryController.text = location.countryCode;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _searchController.dispose();
    _latitudeController.dispose();
    _longitudeController.dispose();
    _cityController.dispose();
    _countryController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AppController>();
    final all = [...CityCatalog.search(_query), ..._remote];
    final countries = all.map((city) => city.countryCode).where((c) => c.isNotEmpty).toSet();
    final byCountry = all.where((city) => _country == null || city.countryCode == _country);
    final regions = byCountry.map((city) => city.region).where((r) => r.isNotEmpty).toSet();
    final cities = byCountry.where((city) => _region == null || city.region == _region).toList();
    return FractionallySizedBox(
      heightFactor: 0.92,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          18,
          0,
          18,
          18 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: ListView(
          children: [
            Text('الموقع', style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 4),
            Text(
              'يُحفظ الموقع على جهازك وتُحسب مواقيت الصلاة محلياً.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: controller.isLocating ? null : _detect,
              icon: controller.isLocating
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.my_location_rounded),
              label: Text(
                controller.isLocating ? 'جارٍ تحديد الموقع…' : controller.locationError == null ? 'استخدم GPS' : 'إعادة المحاولة',
              ),
            ),
            if (controller.locationError != null) ...[
              const SizedBox(height: 8),
              Text(
                controller.locationError!,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: Theme.of(context).colorScheme.error),
              ),
              if (controller.locationFailure == LocationFailureKind.servicesDisabled)
                TextButton(onPressed: () => _settings(true), child: const Text('فتح إعدادات الموقع')),
              if (controller.locationFailure == LocationFailureKind.permissionDeniedForever ||
                  controller.locationFailure == LocationFailureKind.permissionDenied)
                TextButton(onPressed: () => _settings(false), child: const Text('فتح إعدادات التطبيق')),
              if (_launchFailed) const Text('تعذّر فتح الإعدادات. حاول يدوياً.'),
            ],
            const SizedBox(height: 18),
            TextField(
              controller: _searchController,
              onSubmitted: (_) => _search(),
              onChanged: (value) => setState(() {
                _query = value;
                _country = _region = _searchMessage = null;
                _remote = const [];
              }),
              decoration: const InputDecoration(
                hintText: 'ابحث عن مدينة…',
                prefixIcon: Icon(Icons.search_rounded),
              ),
            ),
            const SizedBox(height: 10),
            TextButton.icon(
              onPressed: _searching || _query.trim().length < 2 ? null : _search,
              icon: const Icon(Icons.public),
              label: Text(_searching ? 'جارٍ البحث…' : 'بحث عالمي بالاسم · Open-Meteo / GeoNames'),
            ),
            if (_searchMessage != null) Text(_searchMessage!),
            if (countries.length > 1 || regions.isNotEmpty)
              Wrap(children: [
                PopupMenuButton<String>(
                  tooltip: 'الدولة',
                  onSelected: (value) => setState(() {
                    _country = value.isEmpty ? null : value;
                    _region = null;
                  }),
                  itemBuilder: (_) => [
                    const PopupMenuItem(value: '', child: Text('كل الدول')),
                    for (final code in countries)
                      PopupMenuItem(value: code, child: Text('$code · ${all.firstWhere((c) => c.countryCode == code).countryName}')),
                  ],
                  child: Padding(padding: const EdgeInsets.all(10), child: Text('${_country ?? 'الدولة'} ▾')),
                ),
                if (regions.isNotEmpty)
                  PopupMenuButton<String>(
                    tooltip: 'المنطقة',
                    onSelected: (value) => setState(() => _region = value.isEmpty ? null : value),
                    itemBuilder: (_) => [
                      const PopupMenuItem(value: '', child: Text('كل المناطق')),
                      for (final area in regions) PopupMenuItem(value: area, child: Text(area)),
                    ],
                    child: Padding(padding: const EdgeInsets.all(10), child: Text('${_region ?? 'المنطقة'} ▾')),
                  ),
              ]),
            SizedBox(
              height: 240,
              child: cities.isEmpty
                  ? const Center(child: Text('لا توجد مدينة مطابقة'))
                  : ListView.separated(
                      itemCount: cities.length,
                      separatorBuilder: (_, _) => const Divider(),
                      itemBuilder: (context, index) {
                        final city = cities[index];
                        final selected =
                            controller.settings.location?.latitude == city.latitude &&
                            controller.settings.location?.longitude == city.longitude;
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: CircleAvatar(
                            backgroundColor: AppTheme.seed.withValues(
                              alpha: 0.1,
                            ),
                            child: const Icon(
                              Icons.location_city_rounded,
                              color: AppTheme.seed,
                            ),
                          ),
                          title: Text(city.cityLabel),
                          subtitle: Text([city.region, city.countryName, city.zone].where((s) => s.isNotEmpty).join(' · ')),
                          trailing: selected
                              ? const Icon(
                                  Icons.check_circle,
                                  color: AppTheme.seed,
                                )
                              : const Icon(Icons.chevron_left_rounded),
                          onTap: () async {
                            await controller.selectLocation(city);
                            if (context.mounted) Navigator.of(context).pop();
                          },
                        );
                      },
                    ),
            ),
            const SizedBox(height: 8),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              leading: const Icon(Icons.edit_location_alt_outlined),
              title: const Text('إدخال إحداثيات يدوياً'),
              childrenPadding: const EdgeInsets.only(bottom: 8),
              children: [
                TextField(
                  controller: _cityController,
                  decoration: const InputDecoration(
                    labelText: 'اسم المدينة / الوصف',
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _latitudeController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                          signed: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'خط العرض',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _longitudeController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                          signed: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'خط الطول',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _countryController,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'رمز الدولة (اختياري، مثل LB)',
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () async {
                      final latitude = double.tryParse(
                        _latitudeController.text.trim(),
                      );
                      final longitude = double.tryParse(
                        _longitudeController.text.trim(),
                      );
                      if (latitude == null ||
                          longitude == null ||
                          latitude < -90 ||
                          latitude > 90 ||
                          longitude < -180 ||
                          longitude > 180) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'أدخل إحداثيات صالحة ضمن النطاق المسموح.',
                            ),
                          ),
                        );
                        return;
                      }
                      final city = _cityController.text.trim().isEmpty
                          ? 'موقع يدوي'
                          : _cityController.text.trim();
                      final countryCode = _countryController.text
                          .trim()
                          .toUpperCase();
                      final confirmed = await _confirm(
                        AppLocation(
                          latitude: latitude,
                          longitude: longitude,
                          cityLabel: city,
                          countryCode: countryCode,
                          countryName: '',
                          source: LocationSource.manualCoordinates,
                        ),
                      );
                      if (!context.mounted || confirmed == null) return;
                      await controller.selectLocation(confirmed);
                      if (context.mounted) Navigator.of(context).pop();
                    },
                    child: const Text('حفظ الإحداثيات'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
