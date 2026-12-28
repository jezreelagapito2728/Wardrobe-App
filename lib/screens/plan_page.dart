// ---------------- Plan page ----------------

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../services/local_db.dart';
import '../services/storage_service.dart';
import '../services/weather_service.dart';
import '../utils/constants.dart';
import '../widgets/app_drawer.dart';
import 'outfit_pages.dart';
import 'weather_scaffold.dart';

const String _addressKey = 'plan_manual_address';

/// The latest detected weather. The Plan app bar, its popup and the drawer all
/// read this, so they always show the same thing.
final ValueNotifier<({int code, double temperature})?> currentWeather =
    ValueNotifier(null);

bool _isNightNow() {
  final hour = DateTime.now().hour;
  return hour < 6 || hour >= 18;
}

/// Status text used everywhere the current weather is shown.
String weatherStatusLabel(int code) => _weatherLabel(code);

/// Matching icon; shows a moon for clear nights.
IconData weatherStatusIcon(int code) =>
    _isNightNow() && code <= 2 ? Icons.nights_stay_rounded : _weatherIcon(code);

class PlanPage extends StatefulWidget {
  const PlanPage({super.key});

  @override
  State<PlanPage> createState() => _PlanPageState();
}

class _PlanPageState extends State<PlanPage> {
  List<Map<String, dynamic>> _plans = [];
  bool _loading = true;
  String? _plansError;

  late DateTime _selected;
  late DateTime _visibleMonth;
  bool _monthView = true; // full month is shown first
  Map<String, String> _savedAddress = {}; // typed by the user

  WeatherData? _here; // detected (or chosen) location + current weather
  Map<String, _DayWeather> _forecast = {};
  bool _weatherLoading = true;
  String? _weatherError;
  String? _forecastError;
  int _weatherRequest = 0; // ignores answers from older requests
  bool _weatherReady = false; // the screen opens after the first detection
  int? _skyCode; // latest detected weather, used for the background

  @override
  void initState() {
    super.initState();
    _selected = _planDateOnly(DateTime.now());
    _visibleMonth = DateTime(_selected.year, _selected.month);
    _load();
    _loadSavedAddress();
    _loadWeather();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _plansError = null;
    });
    try {
      final plans = await DBHelper.instance.getPlans();
      if (!mounted) return;
      setState(() {
        _plans = plans;
        _loading = false;
      });
    } catch (error, stackTrace) {
      debugPrint('Could not load planned outfits: $error\n$stackTrace');
      if (!mounted) return;
      setState(() {
        _plansError =
            'Could not load your plans. Check local storage and retry.';
        _loading = false;
      });
    }
  }

  Future<void> _loadWeather() async {
    final request = ++_weatherRequest;
    setState(() {
      _weatherLoading = true;
      _weatherError = null;
      _forecastError = null;
      _here = null;
      _forecast = {};
    });

    try {
      // Saved manual location, else device GPS, else approximate (internet) location
      final here = await WeatherService.fetchCurrentWeather().timeout(
        const Duration(seconds: 45),
        onTimeout:
            () => throw Exception('Weather detection took too long. Try again.'),
      );
      if (!mounted || request != _weatherRequest) return;
      setState(() {
        _here = here;
        _skyCode = here.weatherCode;
      });
      shareWeather(here);
      Map<String, _DayWeather> forecast = {};
      try {
        forecast = await _fetchForecast(here.latitude, here.longitude);
      } catch (error) {
        if (!mounted || request != _weatherRequest) return;
        setState(
          () =>
              _forecastError = error.toString().replaceFirst('Exception: ', ''),
        );
      }
      if (!mounted || request != _weatherRequest) return;
      setState(() {
        _forecast = forecast;
        _weatherLoading = false;
        _weatherReady = true;
      });
    } catch (e) {
      if (!mounted || request != _weatherRequest) return;
      setState(() {
        _weatherError = e.toString().replaceFirst('Exception: ', '');
        _weatherLoading = false;
      });
    }
  }

  Future<void> _loadSavedAddress() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_addressKey);
    if (raw == null) return;
    try {
      final map = Map<String, String>.from(jsonDecode(raw) as Map);
      if (mounted) setState(() => _savedAddress = map);
    } catch (error) {
      debugPrint('Could not read the saved address: $error');
    }
  }

  Future<void> _chooseLocation() async {
    final picked = await showModalBottomSheet<_PickedLocation>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _PlanLocationSheet(initial: _currentAddress()),
    );
    if (picked == null || !mounted) return;

    setState(() {
      _weatherLoading = true;
      _savedAddress = picked.address;
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_addressKey, jsonEncode(picked.address));
    await WeatherService.setManualLocation(picked.place);
    if (mounted) await _loadWeather();
  }

  /// The address to show in the form: what you typed before if you are still
  /// using it, otherwise the detected location.
  Map<String, String> _currentAddress() {
    final here = _here;
    if (here == null) return _savedAddress;
    if (here.source == LocationSource.manual && _savedAddress.isNotEmpty) {
      return _savedAddress;
    }

    final a = here.address;
    final zip = a.postalCode.trim();
    final detected = {
      'unit': a.buildingUnit,
      'street': a.street,
      'village': a.neighborhood,
      'barangay': a.barangay,
      'city': a.city,
      'province': a.province,
      'zip': RegExp(r'^\d{4}$').hasMatch(zip) ? zip : '',
      'country': a.country,
    };
    detected.removeWhere((_, value) => value.trim().isEmpty);
    return detected;
  }

  Future<void> _useDeviceLocation() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_addressKey);
    await WeatherService.clearManualLocation();
    if (!mounted) return;
    setState(() => _savedAddress = {});
    await _loadWeather();
  }

  Set<String> get _plannedDates =>
      _plans.map((p) => p['date']?.toString() ?? '').toSet();

  List<Map<String, dynamic>> get _plansForSelected {
    final iso = _planIso(_selected);
    return _plans.where((p) => p['date']?.toString() == iso).toList();
  }

  void _select(DateTime d) {
    setState(() {
      _selected = _planDateOnly(d);
      _visibleMonth = DateTime(d.year, d.month);
    });
  }

  void _shiftWeek(int dir) => _select(
    DateTime(_selected.year, _selected.month, _selected.day + 7 * dir),
  );

  void _shiftMonth(int dir) => setState(
    () =>
        _visibleMonth = DateTime(_visibleMonth.year, _visibleMonth.month + dir),
  );

  // ---------- Plan an outfit for the selected day ----------

  Future<void> _planOutfit() async {
    final outfits = await DBHelper.instance.getAllOutfits();
    if (!mounted) return;

    final picked = await _showOutfitChooser(outfits);
    if (picked == null || !mounted) return;

    if (picked['__create'] == true) {
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const CreateOutfitPage()),
      );
      return; // come back and tap "Plan outfit" again to pick it
    }

    final note = await _askNote();
    if (note == null || !mounted) return;

    await DBHelper.instance.addPlan({
      'date': _planIso(_selected),
      'outfitId': picked['id'],
      'outfitName': picked['name']?.toString() ?? 'Unnamed Outfit',
      'note': note.trim(),
    });
    await _load();
  }

  Future<Map<String, dynamic>?> _showOutfitChooser(
    List<Map<String, dynamic>> outfits,
  ) {
    String query = '';
    return showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (ctx) => StatefulBuilder(
            builder: (ctx, setSheet) {
              final filtered =
                  outfits
                      .where(
                        (o) => (o['name']?.toString() ?? '')
                            .toLowerCase()
                            .contains(query.toLowerCase()),
                      )
                      .toList();
              return Padding(
                padding: EdgeInsets.only(
                  bottom: MediaQuery.of(ctx).viewInsets.bottom,
                ),
                child: Container(
                  height: MediaQuery.of(ctx).size.height * 0.8,
                  decoration: BoxDecoration(
                    color: linen,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(28),
                    ),
                  ),
                  child: Column(
                    children: [
                      Container(
                        margin: const EdgeInsets.only(top: 12),
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: softSage.withValues(alpha: 0.4),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 20, 20, 4),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            'Plan for ${formatPlanDate(_planIso(_selected))}',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: forestInk,
                            ),
                          ),
                        ),
                      ),
                      ListTile(
                        leading: Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: forestInk,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.add_rounded,
                            color: linen,
                            size: 22,
                          ),
                        ),
                        title: Text(
                          'Create a new outfit',
                          style: TextStyle(
                            color: forestInk,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        onTap: () => Navigator.pop(ctx, {'__create': true}),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                        child: TextField(
                          onChanged: (v) => setSheet(() => query = v),
                          decoration: InputDecoration(
                            hintText: 'Search',
                            prefixIcon: Icon(
                              Icons.search_rounded,
                              color: forestInk.withValues(alpha: 0.5),
                            ),
                            filled: true,
                            fillColor: forestInk.withValues(alpha: 0.05),
                            contentPadding: const EdgeInsets.symmetric(
                              vertical: 12,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child:
                            filtered.isEmpty
                                ? Center(
                                  child: Text(
                                    'No outfits',
                                    style: TextStyle(
                                      color: forestInk.withValues(alpha: 0.5),
                                    ),
                                  ),
                                )
                                : ListView.builder(
                                  padding: const EdgeInsets.only(bottom: 24),
                                  itemCount: filtered.length,
                                  itemBuilder: (_, i) {
                                    final o = filtered[i];
                                    return ListTile(
                                      leading: _PlanOutfitThumb(outfit: o),
                                      title: Text(
                                        o['name']?.toString() ??
                                            'Unnamed Outfit',
                                        style: TextStyle(
                                          color: forestInk,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      onTap: () => Navigator.pop(ctx, o),
                                    );
                                  },
                                ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
    );
  }

  Future<String?> _askNote() async {
    var note = '';
    final result = await showDialog<String>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            backgroundColor: linen,
            title: Text(
              'Add a note (optional)',
              style: TextStyle(color: forestInk),
            ),
            content: TextField(
              onChanged: (value) => note = value,
              maxLines: 2,
              decoration: const InputDecoration(
                hintText: 'e.g. Dinner with friends',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(
                  'Cancel',
                  style: TextStyle(color: forestInk.withValues(alpha: 0.6)),
                ),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, note),
                child: Text(
                  'Save',
                  style: TextStyle(
                    color: forestInk,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
    );
    return result;
  }

  Future<void> _delete(Map<String, dynamic> plan) async {
    await DBHelper.instance.deletePlan(plan['id'] as int);
    await _load();
  }

  // ---------- UI ----------

  @override
  Widget build(BuildContext context) {
    final ready = _weatherReady && !_loading;

    return Scaffold(
      drawer: const AppDrawer(current: 2),
      floatingActionButton:
          ready && _plansError == null
              ? FloatingActionButton.extended(
                onPressed: _planOutfit,
                backgroundColor: linen,
                foregroundColor: forestInk,
                icon: const Icon(Icons.add_rounded),
                label: const Text('Plan outfit'),
              )
              : null,
      body: WeatherGradient(
        builder:
            (context, textColor) => SafeArea(
              child: Column(
                children: [
                  _buildTopBar(ready),
                  Expanded(
                    child:
                        ready
                            ? _buildContent(textColor)
                            : _buildGate(textColor),
                  ),
                ],
              ),
            ),
      ),
    );
  }

  /// Shown until the weather is detected.
  Widget _buildGate(Color textColor) {
    final failed = !_weatherLoading && !_weatherReady;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (failed) ...[
              Icon(Icons.cloud_off_rounded, size: 56, color: textColor),
              const SizedBox(height: 16),
              Text(
                _weatherError ?? "Couldn't detect the weather.",
                textAlign: TextAlign.center,
                style: TextStyle(color: textColor),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _loadWeather,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Try again'),
              ),
              TextButton(
                onPressed: _chooseLocation,
                style: TextButton.styleFrom(foregroundColor: textColor),
                child: const Text('Choose location'),
              ),
            ] else ...[
              CircularProgressIndicator(color: textColor),
              const SizedBox(height: 20),
              Text(
                'Detecting your weather…',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: textColor,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildContent(Color textColor) {
    if (_plansError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: _card(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _plansError!,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: forestInk),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _load,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Try again'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final plansToday = _plansForSelected;
    return ListView(
      padding: const EdgeInsets.fromLTRB(10, 4, 10, 120),
      children: [
        _card(
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 12),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut,
            alignment: Alignment.topCenter,
            child: _monthView ? _buildMonthGrid() : _buildWeekStrip(),
          ),
        ),
        const SizedBox(height: 24),
        Text(
          formatPlanDate(_planIso(_selected)),
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: textColor,
          ),
        ),
        const SizedBox(height: 12),
        if (plansToday.isEmpty)
          _buildEmptyDay()
        else
          ...plansToday.map(
            (p) => PlanTile(plan: p, onDelete: () => _delete(p)),
          ),
      ],
    );
  }

  Widget _card({
    required Widget child,
    EdgeInsets padding = const EdgeInsets.all(16),
  }) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: linen.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _buildTopBar(bool ready) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Row(
        children: [
          const WeatherMenuButton(),
          const SizedBox(width: 8),
          Expanded(
            child: WeatherBarBox(
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Center(
                  heightFactor: 1,
                  child: ready ? _buildWeatherStatus() : _buildTitle(),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          if (ready)
            WeatherBarBox(
              child: IconButton(
              tooltip: _monthView ? 'Week view' : 'Month calendar',
              onPressed:
                  () => setState(() {
                    _monthView = !_monthView;
                    _visibleMonth = DateTime(_selected.year, _selected.month);
                  }),
              icon: Icon(
                _monthView
                    ? Icons.view_week_rounded
                    : Icons.calendar_month_rounded,
                color: forestInk,
              ),
            ),
            )
          else
            const SizedBox(width: 52),
        ],
      ),
    );
  }

  Widget _buildTitle() {
    return Text(
      'Plan',
      textAlign: TextAlign.center,
      style: TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.w800,
        color: forestInk,
      ),
    );
  }

  /// Current weather in the middle of the app bar. Tap for details.
  Widget _buildWeatherStatus() {
    final here = _here;
    final String? place = here?.placeName;

    return Tooltip(
      message: 'Weather and location',
      child: Material(
        color: forestInk.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
        onTap: _showWeatherDetails,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (_weatherLoading)
                    SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: forestInk,
                      ),
                    )
                  else
                    Icon(
                      here == null
                          ? Icons.cloud_off_rounded
                          : weatherStatusIcon(here.weatherCode),
                      size: 22,
                      color:
                          here == null
                              ? forestInk
                              : _weatherColor(here.weatherCode),
                    ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      _weatherLoading
                          ? 'Updating…'
                          : here == null
                          ? 'Weather unavailable'
                          : '${here.temperatureC.round()}°C · '
                              '${weatherStatusLabel(here.weatherCode)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: forestInk,
                      ),
                    ),
                  ),
                ],
              ),
              if (place != null && place.isNotEmpty)
                Text(
                  place,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: forestInk.withValues(alpha: 0.65),
                  ),
                ),
            ],
          ),
        ),
        ),
      ),
    );
  }

  /// Popup with the selected day's weather and the current location.
  void _showWeatherDetails() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: weatherSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder:
          (sheetContext) => SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const SizedBox(width: 48), // balances the close button
                      Expanded(
                        child: Text(
                          'Current weather',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: forestInk,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Close',
                        onPressed: () => Navigator.pop(sheetContext),
                        icon: Icon(Icons.close_rounded, color: forestInk),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  _buildWeatherCard(),
                  const SizedBox(height: 12),
                  if (_planIso(_selected) != _planIso(DateTime.now())) ...[
                    _buildForecastCard(),
                    const SizedBox(height: 12),
                  ],
                  _buildLocationCard(() => Navigator.pop(sheetContext)),
                  const SizedBox(height: 12),
                  _card(child: const WeatherColorGuide()),
                ],
              ),
            ),
          ),
    );
  }

  Widget _calendarHeader(DateTime month, void Function(int) onShift) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        IconButton(
          onPressed: () => onShift(-1),
          icon: Icon(Icons.chevron_left_rounded, color: forestInk),
        ),
        Text(
          '${_planMonths[month.month - 1]} ${month.year}',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: forestInk,
          ),
        ),
        IconButton(
          onPressed: () => onShift(1),
          icon: Icon(Icons.chevron_right_rounded, color: forestInk),
        ),
      ],
    );
  }

  Widget _weekdayLetters() {
    const letters = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return Row(
      children: [
        for (final letter in letters)
          Expanded(
            child: Center(
              child: Text(
                letter,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: forestInk.withValues(alpha: 0.55),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildWeekStrip() {
    final start = DateTime(
      _selected.year,
      _selected.month,
      _selected.day - (_selected.weekday - 1),
    );
    final planned = _plannedDates;

    return GestureDetector(
      onHorizontalDragEnd: (d) {
        final v = d.primaryVelocity ?? 0;
        if (v < -200) _shiftWeek(1);
        if (v > 200) _shiftWeek(-1);
      },
      child: Column(
        children: [
          _calendarHeader(_selected, _shiftWeek),
          _weekdayLetters(),
          const SizedBox(height: 8),
          Row(
            children: List.generate(7, (i) {
              final day = DateTime(start.year, start.month, start.day + i);
              return Expanded(
                child: _PlanDayCell(
                  day: day,
                  selected: _planIso(day) == _planIso(_selected),
                  isToday: _planIso(day) == _planIso(DateTime.now()),
                  planned: planned.contains(_planIso(day)),
                  onTap: () => _select(day),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }

  Widget _buildMonthGrid() {
    final first = DateTime(_visibleMonth.year, _visibleMonth.month, 1);
    final daysInMonth =
        DateTime(_visibleMonth.year, _visibleMonth.month + 1, 0).day;
    final lead = first.weekday - 1;
    final planned = _plannedDates;

    final cells = <Widget>[
      for (var i = 0; i < lead; i++) const SizedBox(),
      for (var d = 1; d <= daysInMonth; d++)
        Builder(
          builder: (_) {
            final day = DateTime(_visibleMonth.year, _visibleMonth.month, d);
            return _PlanDayCell(
              day: day,
              selected: _planIso(day) == _planIso(_selected),
              isToday: _planIso(day) == _planIso(DateTime.now()),
              planned: planned.contains(_planIso(day)),
              onTap: () => _select(day),
            );
          },
        ),
    ];

    return Column(
      children: [
        _calendarHeader(_visibleMonth, _shiftMonth),
        _weekdayLetters(),
        const SizedBox(height: 6),
        GestureDetector(
          onHorizontalDragEnd: (d) {
            final v = d.primaryVelocity ?? 0;
            if (v < -200) _shiftMonth(1);
            if (v > 200) _shiftMonth(-1);
          },
          child: GridView(
            shrinkWrap: true,
            padding: EdgeInsets.zero,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              mainAxisExtent: 70,
            ),
            children: cells,
          ),
        ),
      ],
    );
  }

  Widget _buildLocationCard(VoidCallback close) {
    final here = _here;
    final source = here?.source;
    final title = switch (source) {
      LocationSource.gps => 'Your current location',
      LocationSource.manual => 'Location you chose',
      LocationSource.ip => 'Approximate location only',
      null =>
        _weatherLoading
            ? 'Detecting your location…'
            : "Couldn't detect your location",
    };

    var lines = <String>[];
    if (source == LocationSource.manual && _savedAddress.isNotEmpty) {
      lines = _formatAddress(_savedAddress);
    } else if (here != null) {
      lines = _addressLines(here.address);
      final String? name = here.placeName;
      if (lines.isEmpty && name != null && name.isNotEmpty) lines = [name];
    }

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.location_on_rounded, color: forestInk),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: forestInk,
                  ),
                ),
              ),
            ],
          ),
          if (lines.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              lines.join('\n'),
              style: TextStyle(color: forestInk, height: 1.45),
            ),
          ],
          if (source == LocationSource.ip) ...[
            const SizedBox(height: 6),
            Text(
              '${here!.locationNote ?? ''} This comes from your internet connection and may '
                      'be the wrong city. Choose your location for accurate weather.'
                  .trim(),
              style: TextStyle(
                fontSize: 13,
                color: forestInk.withValues(alpha: 0.6),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              FilledButton.icon(
                onPressed: () {
                  close();
                  _chooseLocation();
                },
                style: FilledButton.styleFrom(
                  backgroundColor: forestInk,
                  foregroundColor: linen,
                ),
                icon: const Icon(Icons.edit_location_alt_rounded, size: 18),
                label: const Text('Choose location'),
              ),
              if (!_weatherLoading)
                TextButton.icon(
                  onPressed: () {
                    close();
                    if (source == LocationSource.manual) {
                      _useDeviceLocation();
                    } else {
                      _loadWeather();
                    }
                  },
                  style: TextButton.styleFrom(foregroundColor: forestInk),
                  icon: const Icon(Icons.my_location_rounded, size: 18),
                  label: Text(
                    source == LocationSource.manual
                        ? 'Use my location'
                        : 'Detect again',
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildWeatherCard() {
    final here = _here;
    final day = _forecast[_planIso(DateTime.now())];

    String? message;
    if (_weatherLoading) {
      message = 'Detecting weather…';
    } else if (here == null || _weatherError != null) {
      message =
          _weatherError ??
          "Couldn't load the weather. Use Detect again below.";
    }
    if (message != null || here == null) {
      return _card(
        child: Text(
          message ?? '',
          textAlign: TextAlign.center,
          style: TextStyle(color: forestInk),
        ),
      );
    }

    // The same live reading as the app bar and drawer.
    final code = here.weatherCode;
    final temp = here.temperatureC;
    final feels = here.feelsLikeC;
    final tipDay = _DayWeather(
      code: code,
      max: temp,
      min: day?.min ?? temp,
      feelsMax: feels,
      rain: day?.rain ?? 0,
    );

    return _card(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(
            weatherStatusIcon(code),
            size: 64,
            color: _weatherColor(code),
          ),
          const SizedBox(height: 8),
          Text(
            '${temp.round()}°C',
            style: TextStyle(
              fontSize: 52,
              fontWeight: FontWeight.w800,
              height: 1.1,
              color: forestInk,
            ),
          ),
          Text(
            weatherStatusLabel(code),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: forestInk,
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              _buildStat('Feels like', '${feels.round()}°'),
              _buildStat('Humidity', '${here.humidity}%'),
              if (day != null) _buildStat('Rain today', '${day.rain}%'),
            ],
          ),
          const Divider(height: 28),
          Text(
            _outfitTip(tipDay),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              height: 1.4,
              color: forestInk.withValues(alpha: 0.8),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStat(String label, String value) {
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: forestInk,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              color: forestInk.withValues(alpha: 0.6),
            ),
          ),
        ],
      ),
    );
  }

  /// Forecast for another date picked on the calendar.
  Widget _buildForecastCard() {
    final day = _forecast[_planIso(_selected)];

    return _card(
      child: Column(
        children: [
          Text(
            'Forecast for ${formatPlanDate(_planIso(_selected))}',
            textAlign: TextAlign.center,
            style: TextStyle(fontWeight: FontWeight.w800, color: forestInk),
          ),
          const SizedBox(height: 6),
          Text(
            day == null
                ? _forecastError ?? 'No forecast for this date.'
                : '${weatherStatusLabel(day.code)} · '
                    'H ${day.max.round()}° / L ${day.min.round()}° · '
                    'Rain ${day.rain}%',
            textAlign: TextAlign.center,
            style: TextStyle(color: forestInk),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyDay() {
    return _card(
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
      child: Column(
        children: [
          Icon(Icons.event_available_rounded, size: 48, color: softSage),
          const SizedBox(height: 12),
          Text(
            'Nothing planned for this day',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: forestInk,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Tap "Plan outfit" to pick one',
            style: TextStyle(color: forestInk.withValues(alpha: 0.5)),
          ),
        ],
      ),
    );
  }
}

// ---------------- Choose location sheet ----------------

/// The place used for weather, plus the full address the user typed.
class _PickedLocation {
  final PlaceResult place;
  final Map<String, String> address;

  const _PickedLocation(this.place, this.address);
}

/// key, label, hint
const List<(String, String, String)> _addressFields = [
  ('unit', 'Unit, room, or house number', 'Door, apartment, lot, or block'),
  ('building', 'Building or tower (if applicable)', 'Condo, office, floor, wing'),
  ('street', 'Street name', 'Road, avenue, or alley'),
  ('village', 'Subdivision, village, or purok/sitio', 'Gated community or zone'),
  ('barangay', 'Barangay *', 'e.g. San Isidro'),
  ('city', 'City or municipality *', 'e.g. Antipolo'),
  ('province', 'Province or region *', 'e.g. Rizal or Metro Manila (NCR)'),
  ('zip', 'Postal / ZIP code', '4 digits'),
  ('country', 'Country *', 'Philippines'),
];

const Set<String> _requiredFields = {'barangay', 'city', 'province', 'country'};

class _PlanLocationSheet extends StatefulWidget {
  final Map<String, String> initial;

  const _PlanLocationSheet({required this.initial});

  @override
  State<_PlanLocationSheet> createState() => _PlanLocationSheetState();
}

class _PlanLocationSheetState extends State<_PlanLocationSheet> {
  final _formKey = GlobalKey<FormState>();
  late final Map<String, TextEditingController> _controllers = {
    for (final field in _addressFields)
      field.$1: TextEditingController(
        text:
            widget.initial[field.$1] ??
            (field.$1 == 'country' ? 'Philippines' : ''),
      ),
  };
  List<PlaceResult> _results = [];
  bool _searching = false;
  String? _message;

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Map<String, String> get _address => {
    for (final entry in _controllers.entries)
      entry.key: entry.value.text.trim(),
  };

  String? _validate(String key, String? value) {
    final text = value?.trim() ?? '';
    if (_requiredFields.contains(key) && text.isEmpty) return 'Required';
    if (key == 'zip' && text.isNotEmpty && !RegExp(r'^\d{4}$').hasMatch(text)) {
      return 'Enter a 4-digit ZIP code';
    }
    return null;
  }

  /// Searches from the most exact area to the whole city.
  /// House and street details are never sent to the search.
  Future<void> _search() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) {
      setState(() => _message = 'Please check the fields marked in red.');
      return;
    }

    final a = _address;
    final queries = [
      '${a['barangay']}, ${a['city']}, ${a['province']}',
      '${a['barangay']}, ${a['city']}',
      '${a['city']}, ${a['province']}',
      a['city']!,
    ];

    setState(() {
      _searching = true;
      _results = [];
      _message = null;
    });

    try {
      var results = <PlaceResult>[];
      var matched = 0;
      for (var i = 0; i < queries.length && results.isEmpty; i++) {
        if (queries[i].length < 3) continue;
        results = await WeatherService.searchPlaces(queries[i]);
        if (!mounted) return;
        matched = i;
      }
      setState(() {
        _results = results;
        _searching = false;
        _message =
            results.isEmpty
                ? 'No places found. Check the city and province spelling.'
                : matched >= 2
                ? 'Barangay not found. Choose the matching city below.'
                : 'Tap the matching place to save your address.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _searching = false;
        _message = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Material(
        color: linen,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.88,
          child: Form(
            key: _formKey,
            // A scroll view (not a ListView) keeps every field validated.
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Choose your location',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: forestInk,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Check the details below and fill in any that are missing. '
                    'Fields with * are required.',
                    style: TextStyle(color: forestInk.withValues(alpha: 0.6)),
                  ),
                  const SizedBox(height: 16),
                  for (final field in _addressFields)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: TextFormField(
                        controller: _controllers[field.$1],
                        keyboardType:
                            field.$1 == 'zip'
                                ? TextInputType.number
                                : TextInputType.streetAddress,
                        textCapitalization: TextCapitalization.words,
                        textInputAction: TextInputAction.next,
                        validator: (value) => _validate(field.$1, value),
                        onChanged: (_) {
                          // Old matches no longer fit an edited address.
                          if (_results.isNotEmpty) {
                            setState(() {
                              _results = [];
                              _message = null;
                            });
                          }
                        },
                        decoration: InputDecoration(
                          labelText: field.$2,
                          hintText: field.$3,
                          filled: true,
                          fillColor: weatherSurface,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ),
                  FilledButton.icon(
                    onPressed: _searching ? null : _search,
                    style: FilledButton.styleFrom(
                      backgroundColor: forestInk,
                      foregroundColor: linen,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                    ),
                    icon: const Icon(Icons.search_rounded),
                    label: Text(_searching ? 'Searching…' : 'Find location'),
                  ),
                  if (_message != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        _message!,
                        style: TextStyle(color: forestInk),
                      ),
                    ),
                  for (final place in _results)
                    ListTile(
                      leading: Icon(Icons.place_outlined, color: forestInk),
                      title: Text(place.title),
                      subtitle: Text(place.displayName, maxLines: 2),
                      onTap:
                          () => Navigator.pop(
                            context,
                            _PickedLocation(place, _address),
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

class _PlanDayCell extends StatelessWidget {
  final DateTime day;
  final bool selected;
  final bool isToday;
  final bool planned;
  final VoidCallback onTap;

  const _PlanDayCell({
    required this.day,
    required this.selected,
    required this.isToday,
    required this.planned,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            height: 54,
            margin: const EdgeInsets.symmetric(horizontal: 3),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? forestInk : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
              border:
                  isToday && !selected
                      ? Border.all(color: forestInk, width: 1.5)
                      : null,
            ),
            child: Text(
              '${day.day}',
              style: TextStyle(
                fontSize: 16,
                fontWeight:
                    selected || isToday ? FontWeight.w800 : FontWeight.w500,
                color: selected ? linen : forestInk,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color:
                  planned ? successGreen : softSage.withValues(alpha: 0.35),
            ),
          ),
        ],
      ),
    );
  }
}

class _PlanOutfitThumb extends StatelessWidget {
  final Map<String, dynamic> outfit;

  const _PlanOutfitThumb({required this.outfit});

  @override
  Widget build(BuildContext context) {
    String? path;
    for (final key in [
      'topPath',
      'bottomPath',
      'shoesPath',
      'accessoriesPath',
    ]) {
      final v = outfit[key]?.toString() ?? '';
      if (v.isNotEmpty) {
        path = v;
        break;
      }
    }

    final fallback = Icon(
      Icons.checkroom_rounded,
      color: forestInk.withValues(alpha: 0.5),
    );
    final imageProvider =
        path == null ? null : StorageService.imageProviderForPath(path);
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        color: forestInk.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
      ),
      clipBehavior: Clip.antiAlias,
      child:
          imageProvider == null
              ? fallback
              : Image(
                image: imageProvider,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => fallback,
              ),
    );
  }
}

/// One planned outfit (also used on the profile screen).
class PlanTile extends StatelessWidget {
  final Map<String, dynamic> plan;
  final VoidCallback? onDelete;

  const PlanTile({super.key, required this.plan, this.onDelete});

  @override
  Widget build(BuildContext context) {
    final note = plan['note']?.toString() ?? '';
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Color.alphaBlend(
          successGreen.withValues(alpha: 0.08),
          linen,
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: successGreen.withValues(alpha: 0.2),
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: successGreen,
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(
              Icons.event_available_rounded,
              color: Colors.white,
              size: 24,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  plan['outfitName']?.toString() ?? 'Outfit',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: forestInk,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  formatPlanDate(plan['date']?.toString() ?? ''),
                  style: TextStyle(
                    fontSize: 13,
                    color: forestInk.withValues(alpha: 0.6),
                  ),
                ),
                if (note.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    note,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      color: forestInk.withValues(alpha: 0.5),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (onDelete != null)
            IconButton(
              onPressed: onDelete,
              icon: Icon(
                Icons.delete_outline_rounded,
                color: forestInk.withValues(alpha: 0.5),
              ),
            ),
        ],
      ),
    );
  }
}

// ---------------- Helpers ----------------

class _DayWeather {
  final int code;
  final double max;
  final double min;
  final double feelsMax;
  final int rain;

  const _DayWeather({
    required this.code,
    required this.max,
    required this.min,
    required this.feelsMax,
    required this.rain,
  });
}

/// 16-day forecast from Open-Meteo, keyed by yyyy-MM-dd.
Future<Map<String, _DayWeather>> _fetchForecast(
  double latitude,
  double longitude,
) async {
  final uri = Uri.https('api.open-meteo.com', '/v1/forecast', {
    'latitude': '$latitude',
    'longitude': '$longitude',
    'daily':
        'weather_code,temperature_2m_max,temperature_2m_min,'
        'apparent_temperature_max,precipitation_probability_max',
    'timezone': 'auto',
    'forecast_days': '16',
  });
  final response = await http.get(uri).timeout(const Duration(seconds: 15));
  if (response.statusCode != 200) {
    throw Exception('Could not load the forecast. Try again later.');
  }

  final daily =
      (jsonDecode(response.body) as Map<String, dynamic>)['daily']
          as Map<String, dynamic>;
  final dates = daily['time'] as List;
  num at(String key, int i) => ((daily[key] as List)[i] as num?) ?? 0;

  return {
    for (var i = 0; i < dates.length; i++)
      dates[i] as String: _DayWeather(
        code: at('weather_code', i).toInt(),
        max: at('temperature_2m_max', i).toDouble(),
        min: at('temperature_2m_min', i).toDouble(),
        feelsMax: at('apparent_temperature_max', i).toDouble(),
        rain: at('precipitation_probability_max', i).toInt(),
      ),
  };
}

IconData _weatherIcon(int code) {
  if (code <= 2) return Icons.wb_sunny_rounded;
  if (code == 3) return Icons.wb_cloudy_rounded;
  if (code == 45 || code == 48) return Icons.foggy;
  if (code >= 95) return Icons.thunderstorm_rounded;
  if ((code >= 71 && code <= 77) || code == 85 || code == 86) {
    return Icons.ac_unit_rounded;
  }
  return Icons.water_drop_rounded;
}

Color _weatherColor(int code) {
  if (code <= 2) return const Color(0xFFE09100);
  if (code >= 95) return const Color(0xFF5B4B9A);
  if (code >= 51) return const Color(0xFF2F6F9F);
  return const Color(0xFF6B7C85);
}

String _weatherLabel(int code) {
  if (code <= 1) return 'Clear';
  if (code == 2) return 'Partly cloudy';
  if (code == 3) return 'Overcast';
  if (code == 45 || code == 48) return 'Foggy';
  if (code >= 51 && code <= 57) return 'Drizzle';
  if (code >= 61 && code <= 67) return 'Rain';
  if ((code >= 71 && code <= 77) || code == 85 || code == 86) return 'Snow';
  if (code >= 80 && code <= 82) return 'Showers';
  if (code >= 95) return 'Thunderstorm';
  return 'Cloudy';
}

String _outfitTip(_DayWeather w) {
  final rainy =
      w.rain >= 50 ||
      (w.code >= 51 && w.code <= 67) ||
      (w.code >= 80 && w.code <= 82) ||
      w.code >= 95;
  if (rainy)
    return 'Rain is likely: bring an umbrella and wear water-resistant shoes.';
  if (w.feelsMax >= 32)
    return 'Very hot: pick light, breathable pieces and open footwear.';
  if (w.feelsMax >= 26)
    return 'Warm: a tee and light bottoms will keep you comfortable.';
  if (w.feelsMax >= 18) return 'Mild: a light layer is a good idea.';
  return 'Cool: add a jacket or hoodie.';
}

List<String> _formatAddress(Map<String, String> a) {
  String join(List<String> keys) => keys
      .map((key) => a[key] ?? '')
      .where((value) => value.isNotEmpty)
      .join(', ');

  return [
    join(['unit', 'building']),
    join(['street', 'village']),
    join(['barangay', 'city']),
    join(['province', 'zip']),
    join(['country']),
  ].where((line) => line.isNotEmpty).toList();
}

/// Address in Philippine order: unit and street, barangay,
/// city and ZIP, then province (skipped for Metro Manila) and country.
List<String> _addressLines(AddressInfo a) {
  final isPh = a.country.toLowerCase().contains('philippines');
  final isMetroManila =
      isPh &&
      RegExp(
        r'metro manila|national capital',
        caseSensitive: false,
      ).hasMatch(a.province);

  var barangay = a.barangay;
  if (isPh &&
      barangay.isNotEmpty &&
      !RegExp(r'^(barangay|brgy)', caseSensitive: false).hasMatch(barangay)) {
    barangay = 'Brgy. $barangay';
  }

  return [
    [a.buildingUnit, a.street].where((e) => e.isNotEmpty).join(', '),
    barangay.isNotEmpty ? barangay : a.neighborhood,
    [a.city, a.postalCode].where((e) => e.isNotEmpty).join(' '),
    [
      isMetroManila ? 'Metro Manila' : a.province,
      isPh ? 'PHILIPPINES' : a.country,
    ].where((e) => e.isNotEmpty).join(', '),
  ].where((line) => line.isNotEmpty).toList();
}

DateTime _planDateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

String _planIso(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

const List<String> _planMonths = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];