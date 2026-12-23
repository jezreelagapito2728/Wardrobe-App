import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:visibility_detector/visibility_detector.dart';
import '../../utils/constants.dart';
import '../../widgets/modern_app_bar.dart';
import '../../widgets/app_drawer.dart';
import '../services/local_db.dart';
import '../services/storage_service.dart';
import '../services/weather_service.dart';
import '../services/wardrobe_ai_service.dart';
import '../widgets/weather_background.dart';

class WeatherPage extends StatefulWidget {
  const WeatherPage({super.key});

  @override
  State<WeatherPage> createState() => _WeatherPageState();
}

class _WeatherPageState extends State<WeatherPage>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  static const _refreshInterval = Duration(hours: 2);
  static const _minGap = Duration(seconds: 20);

  static const _shadows = [Shadow(blurRadius: 12, color: Color(0xAA000000))];

  WeatherData? weather;
  bool isLoading = true;
  String? error;

  Timer? _timer;
  bool _fetching = false;
  bool _reloadAfter = false;
  bool _wasVisible = false;
  DateTime? _lastFetch;

  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 800),
      vsync: this,
    );
    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeOut),
    );
    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.2),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeOutCubic),
    );

    _animationController.forward();

    WidgetsBinding.instance.addObserver(this);
    _loadWeather();
    _timer = Timer.periodic(_refreshInterval, (_) => _loadWeather());
  }

  @override
  void dispose() {
    _animationController.dispose();
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _wasVisible) {
      _loadWeather();
    }
  }

  void _onVisibilityChanged(VisibilityInfo info) {
    final visible = info.visibleFraction > 0.5;
    if (visible && !_wasVisible) {
      final last = _lastFetch;
      final stale = last == null || DateTime.now().difference(last) > _minGap;
      if (stale) _loadWeather();
    }
    _wasVisible = visible;
  }

  Future<void> _loadWeather({bool force = false}) async {
    if (!mounted) return;
    if (_fetching) {
      if (force) _reloadAfter = true;
      return;
    }
    _fetching = true;
    setState(() {
      isLoading = true;
      error = null;
    });

    try {
      final data = await WeatherService.fetchCurrentWeather();
      if (!mounted) return;
      setState(() {
        weather = data;
        isLoading = false;
      });
      _lastFetch = DateTime.now();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        error = e.toString().replaceFirst('Exception: ', '');
        isLoading = false;
      });
    } finally {
      _fetching = false;
      if (_reloadAfter && mounted) {
        _reloadAfter = false;
        _loadWeather();
      }
    }
  }

  Future<void> _openLocationSearch() async {
    final picked = await showModalBottomSheet<PlaceResult>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _LocationSearchSheet(),
    );
    if (picked == null || !mounted) return;

    await WeatherService.setManualLocation(picked);
    _loadWeather(force: true);
  }

  Future<void> _useGps() async {
    await WeatherService.clearManualLocation();
    _loadWeather(force: true);
  }

  @override
  Widget build(BuildContext context) {
    return VisibilityDetector(
      key: const Key('weather-page-visibility'),
      onVisibilityChanged: _onVisibilityChanged,
      child: Container(
        color: linen,
        child: SafeArea(
          bottom: false,
          child: Scaffold(
            extendBodyBehindAppBar: true,
            backgroundColor: Colors.transparent,
            appBar: ModernAppBar(
              title: 'Weather',
              backgroundColor: Colors.transparent,
              surfaceTintColor: Colors.transparent,
              toolbarHeight: kToolbarHeight,
              actions: [
                IconButton(
                  tooltip: 'Enter location',
                  icon: const Icon(Icons.edit_location_alt_rounded),
                  onPressed: _openLocationSearch,
                ),
                IconButton(
                  tooltip: 'Refresh',
                  icon: const Icon(Icons.refresh_rounded),
                  onPressed: isLoading ? null : _loadWeather,
                ),
              ],
            ),
            body: WeatherBackground(
              weatherCode: weather?.weatherCode ?? 0,
              isDay: weather?.isDay ?? true,
              child: SafeArea(
                child: RefreshIndicator(
                  onRefresh: _loadWeather,
                  color: forestInk,
                  backgroundColor: linen,
                  child: LayoutBuilder(
                    builder:
                        (context, cons) => SingleChildScrollView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              minHeight: cons.maxHeight,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.only(
                                top: kToolbarHeight,
                                left: 16,
                                right: 16,
                                bottom: 24,
                              ),
                              child: Center(child: _buildContent()),
                            ),
                          ),
                        ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildContent() {
    final w = weather;

    if (w == null) {
      if (isLoading) {
        return FadeTransition(
          opacity: _fadeAnimation,
          child: SlideTransition(
            position: _slideAnimation,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(color: forestInk),
                const SizedBox(height: 20),
                Text(
                  'Loading weather...',
                  style: TextStyle(
                    color: forestInk.withValues(alpha: 0.6),
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        );
      }
      return FadeTransition(
        opacity: _fadeAnimation,
        child: SlideTransition(
          position: _slideAnimation,
          child: _glass(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Error: $error',
                  style: TextStyle(color: forestInk, fontSize: 15),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    _ModernButton(
                      text: 'Retry',
                      onPressed: _loadWeather,
                      icon: Icon(Icons.refresh_rounded, size: 18),
                    ),
                    _ModernButton(
                      text: 'Enter location',
                      onPressed: _openLocationSearch,
                      icon: Icon(Icons.edit_location_alt_rounded, size: 18),
                      isOutlined: true,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    }

    final manual = w.source == LocationSource.manual;

    return FadeTransition(
      opacity: _fadeAnimation,
      child: SlideTransition(
        position: _slideAnimation,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Location title
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    Icons.location_on_rounded,
                    color: Colors.white,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 10),
                Flexible(
                  child: Text(
                    w.placeName,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 30,
                      fontWeight: FontWeight.w700,
                      shadows: _shadows,
                    ),
                  ),
                ),
              ],
            ),
            if (w.placeDetail.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  w.placeDetail,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    shadows: _shadows,
                  ),
                ),
              ),
            const SizedBox(height: 12),
            _sourceChip(w),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                _PillButton(
                  icon: Icons.edit_location_alt_rounded,
                  label: 'Change location',
                  onTap: _openLocationSearch,
                ),
                if (manual)
                  _PillButton(
                    icon: Icons.gps_fixed_rounded,
                    label: 'Use GPS',
                    onTap: _useGps,
                  ),
              ],
            ),

            // Temperature
            const SizedBox(height: 24),
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0.0, end: 1.0),
              duration: const Duration(milliseconds: 800),
              curve: Curves.elasticOut,
              builder: (context, scale, child) {
                return Transform.scale(scale: scale, child: child);
              },
              child: Icon(
                w.icon,
                size: 100,
                color: Colors.white,
                shadows: const [
                  Shadow(blurRadius: 24, color: Color(0x66000000)),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '${w.temperatureC.round()}°',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 96,
                fontWeight: FontWeight.w200,
                height: 1.05,
                shadows: _shadows,
              ),
            ),
            Text(
              w.description,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 26,
                fontWeight: FontWeight.w700,
                shadows: _shadows,
              ),
            ),

            // Weather details
            const SizedBox(height: 28),
            _glass(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _InfoTile(
                    icon: Icons.thermostat_rounded,
                    label: 'Feels like',
                    value: '${w.feelsLikeC.round()}°',
                  ),
                  _InfoTile(
                    icon: Icons.water_drop_rounded,
                    label: 'Humidity',
                    value: '${w.humidity}%',
                  ),
                  _InfoTile(
                    icon: Icons.air_rounded,
                    label: 'Wind',
                    value: '${w.windKmh.round()} km/h',
                  ),
                ],
              ),
            ),

            // Address
            const SizedBox(height: 20),
            _addressCard(w),

            // GPS warning
            if (w.locationNote != null) ...[
              const SizedBox(height: 20),
              _glass(
                tint: const Color(0xFF7A4B00),
                child: Column(
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.warning_amber_rounded,
                          color: Colors.amberAccent,
                          size: 24,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'GPS could not get your location, so this is only an '
                            'approximate spot.\n${w.locationNote}\n\n'
                            'Tap "Change location" to type your exact place.',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                              height: 1.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 8,
                      alignment: WrapAlignment.end,
                      children: [
                        TextButton.icon(
                          onPressed: isLoading ? null : _loadWeather,
                          icon: const Icon(Icons.gps_fixed_rounded, size: 18),
                          label: const Text('Try GPS again'),
                          style: TextButton.styleFrom(
                            foregroundColor: Colors.white,
                          ),
                        ),
                        _ModernButton(
                          text: 'Change location',
                          onPressed: _openLocationSearch,
                          icon: Icon(Icons.edit_location_alt_rounded, size: 18),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],

            // Footer
            const SizedBox(height: 22),
            Text(
              'Updated ${DateFormat('h:mm a').format(w.updatedAt)} · refreshes when you open this screen',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                shadows: _shadows,
              ),
            ),
            if (isLoading)
              const Padding(
                padding: EdgeInsets.only(top: 16),
                child: SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: Colors.white,
                  ),
                ),
              ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  "Couldn't refresh: $error",
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    shadows: _shadows,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _addressCard(WeatherData w) {
    final a = w.address;
    final showBarangay =
        a.barangay.isNotEmpty ||
        a.country.isEmpty ||
        a.country.toLowerCase() == 'philippines';

    final rows = <(String, String)>[
      ('Building / Unit No.', a.buildingUnit),
      ('Street Name', a.street),
      if (showBarangay) ('Barangay', a.barangay),
      ('Neighborhood / District', a.neighborhood),
      ('City / Municipality', a.city),
      ('State / Province', a.province),
      ('Postal Code', a.postalCode),
      ('Country', a.country),
    ];

    return _glass(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: forestInk.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.home_outlined, color: forestInk, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Current address',
                  style: TextStyle(
                    color: forestInk,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Copy address',
                icon: Icon(Icons.copy_rounded, color: forestInk, size: 20),
                onPressed: () {
                  final text = [
                    if (a.formatted.isNotEmpty) a.formatted,
                  ].join('\n');
                  Clipboard.setData(ClipboardData(text: text));
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Address copied'),
                      backgroundColor: forestInk,
                      behavior: SnackBarBehavior.floating,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
          if (w.source == LocationSource.ip)
            const Padding(
              padding: EdgeInsets.only(bottom: 8, top: 8),
              child: Text(
                'Only city-level details are available without GPS.',
                style: TextStyle(color: Colors.amberAccent, fontSize: 13),
              ),
            ),
          const SizedBox(height: 8),
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0)
              Divider(height: 1, color: softSage.withValues(alpha: 0.15)),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 5,
                    child: Text(
                      rows[i].$1,
                      style: TextStyle(
                        color: forestInk.withValues(alpha: 0.6),
                        fontSize: 14,
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 6,
                    child: Text(
                      rows[i].$2.isEmpty ? '—' : rows[i].$2,
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        color:
                            rows[i].$2.isEmpty
                                ? forestInk.withValues(alpha: 0.4)
                                : forestInk,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _sourceChip(WeatherData w) {
    IconData icon;
    String label;
    Color color;
    switch (w.source) {
      case LocationSource.gps:
        icon = Icons.gps_fixed_rounded;
        label = 'GPS · precise';
        color = const Color(0xFF2D6A4F);
        break;
      case LocationSource.manual:
        icon = Icons.edit_location_alt_rounded;
        label = 'Location you entered';
        color = const Color(0xFF40916C);
        break;
      case LocationSource.ip:
        icon = Icons.public_rounded;
        label = 'Approximate · from IP';
        color = const Color(0xFF52796F);
        break;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _glass({required Widget child, Color tint = Colors.black}) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: tint.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: Colors.white.withValues(alpha: 0.30)),
          ),
          child: child,
        ),
      ),
    );
  }
}

// ============ Modern Button ============

class _ModernButton extends StatelessWidget {
  final String text;
  final VoidCallback? onPressed;
  final bool isLoading;
  final bool isOutlined;
  final Widget? icon;
  final double height;

  const _ModernButton({
    required this.text,
    this.onPressed,
    this.isLoading = false,
    this.isOutlined = false,
    this.icon,
    this.height = 52,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      height: height,
      decoration:
          isOutlined
              ? null
              : BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                boxShadow:
                    onPressed != null
                        ? [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.2),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ]
                        : [],
              ),
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: isOutlined ? Colors.transparent : Colors.white,
          foregroundColor: isOutlined ? Colors.white : forestInk,
          elevation: 0,
          shadowColor: Colors.transparent,
          side:
              isOutlined
                  ? BorderSide(
                    color: Colors.white.withValues(alpha: 0.5),
                    width: 1.5,
                  )
                  : BorderSide.none,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 20),
        ),
        child: _buildLabel(),
      ),
    );
  }

  Widget _buildLabel() {
    if (isLoading) {
      return SizedBox(
        height: 22,
        width: 22,
        child: CircularProgressIndicator(
          strokeWidth: 2.5,
          color: isOutlined ? Colors.white : forestInk,
        ),
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[icon!, const SizedBox(width: 8)],
        Text(
          text,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.2,
            color: isOutlined ? Colors.white : forestInk,
          ),
        ),
      ],
    );
  }
}

// ============ Pill Button ============

class _PillButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _PillButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: const BorderRadius.all(Radius.circular(24)),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: Colors.white.withValues(alpha: 0.3)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18, color: Colors.white),
              const SizedBox(width: 8),
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============ Info Tile ============

class _InfoTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _InfoTile({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(icon, color: Colors.white, size: 24),
        ),
        const SizedBox(height: 8),
        Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.85),
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

// -----------------------------------------------------------------------------
// Bottom sheet: type a place, pick a result
// -----------------------------------------------------------------------------

class _LocationSearchSheet extends StatefulWidget {
  const _LocationSearchSheet();

  @override
  State<_LocationSearchSheet> createState() => _LocationSearchSheetState();
}

class _LocationSearchSheetState extends State<_LocationSearchSheet>
    with SingleTickerProviderStateMixin {
  final _controller = TextEditingController();
  List<PlaceResult> _results = [];
  bool _loading = false;
  bool _searched = false;
  String? _error;

  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 500),
      vsync: this,
    );
    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeOut),
    );
    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.3),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeOutCubic),
    );

    _animationController.forward();
  }

  @override
  void dispose() {
    _animationController.dispose();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final q = _controller.text.trim();
    if (q.length < 3) {
      setState(() => _error = 'Type at least 3 characters.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = await WeatherService.searchPlaces(q);
      if (!mounted) return;
      setState(() {
        _results = r;
        _searched = true;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.of(context).viewInsets.bottom;
    return FadeTransition(
      opacity: _fadeAnimation,
      child: SlideTransition(
        position: _slideAnimation,
        child: Padding(
          padding: EdgeInsets.only(bottom: inset),
          child: Container(
            height: MediaQuery.of(context).size.height * 0.75,
            decoration: BoxDecoration(
              color: linen,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(28),
              ),
              border: Border.all(color: softSage.withValues(alpha: 0.2)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Handle bar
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
                  padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
                  child: Text(
                    'Enter your location',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                      color: forestInk,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                  child: Text(
                    'Include the barangay, city and province for best results, '
                    'e.g. "Brgy. San Roque, Antipolo, Rizal".',
                    style: TextStyle(
                      fontSize: 14,
                      color: forestInk.withValues(alpha: 0.65),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: TextField(
                    controller: _controller,
                    autofocus: true,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => _search(),
                    decoration: InputDecoration(
                      hintText: 'Barangay, city, province',
                      prefixIcon: Icon(Icons.search_rounded, color: softSage),
                      suffixIcon: IconButton(
                        icon: Icon(
                          Icons.arrow_forward_rounded,
                          color: forestInk,
                        ),
                        onPressed: _loading ? null : _search,
                      ),
                      filled: true,
                      fillColor: linen,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide.none,
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide(
                          color: softSage.withValues(alpha: 0.3),
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide(color: forestInk, width: 2),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        vertical: 16,
                        horizontal: 20,
                      ),
                    ),
                  ),
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                    child: Text(
                      _error!,
                      style: TextStyle(
                        color: Colors.red.shade600,
                        fontSize: 14,
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                Expanded(
                  child:
                      _loading
                          ? Center(
                            child: CircularProgressIndicator(color: forestInk),
                          )
                          : (_searched && _results.isEmpty)
                          ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                children: [
                                  Icon(
                                    Icons.location_off_rounded,
                                    size: 48,
                                    color: softSage,
                                  ),
                                  const SizedBox(height: 16),
                                  Text(
                                    'No places found',
                                    style: TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w600,
                                      color: forestInk,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    'Try adding the city or province, or simplify the name.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 14,
                                      color: forestInk.withValues(alpha: 0.5),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                          : ListView.separated(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            itemCount: _results.length,
                            separatorBuilder:
                                (_, __) => Divider(
                                  height: 1,
                                  color: softSage.withValues(alpha: 0.1),
                                ),
                            itemBuilder: (context, i) {
                              final r = _results[i];
                              return Material(
                                color: Colors.transparent,
                                child: InkWell(
                                  onTap: () => Navigator.of(context).pop(r),
                                  borderRadius: BorderRadius.circular(16),
                                  child: Padding(
                                    padding: const EdgeInsets.all(16),
                                    child: Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.all(10),
                                          decoration: BoxDecoration(
                                            color: forestInk.withValues(
                                              alpha: 0.08,
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              12,
                                            ),
                                          ),
                                          child: Icon(
                                            Icons.place_outlined,
                                            color: forestInk,
                                            size: 22,
                                          ),
                                        ),
                                        const SizedBox(width: 14),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                r.title,
                                                style: TextStyle(
                                                  fontSize: 16,
                                                  fontWeight: FontWeight.w600,
                                                  color: forestInk,
                                                ),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                r.displayName,
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 13,
                                                  color: forestInk.withValues(
                                                    alpha: 0.5,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        Icon(
                                          Icons.chevron_right_rounded,
                                          color: forestInk.withValues(
                                            alpha: 0.3,
                                          ),
                                          size: 22,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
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

enum _EditMode { fill, eraser, restore }

class ManualBgRemoverPage extends StatefulWidget {
  final File imageFile;
  const ManualBgRemoverPage({super.key, required this.imageFile});

  @override
  State<ManualBgRemoverPage> createState() => _ManualBgRemoverPageState();
}

class _ManualBgRemoverPageState extends State<ManualBgRemoverPage>
    with SingleTickerProviderStateMixin {
  img.Image? _image;
  img.Image? _originalImage;
  Uint8List? _previewBytes;
  bool _isLoading = true;
  bool _isProcessing = false;

  double _tolerance = 20;
  double _eraserSize = 20;

  _EditMode _mode = _EditMode.fill;

  final List<Uint8List> _undoStack = [];
  Size _widgetSize = Size.zero;
  DateTime? _lastSnackbarTime;

  bool _strokeActive = false;

  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 600),
      vsync: this,
    );
    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeOut),
    );
    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.2),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeOutCubic),
    );
    _animationController.forward();

    _loadImage();
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  Future<void> _loadImage() async {
    final bytes = await widget.imageFile.readAsBytes();
    final original = await _decode(bytes);
    final decoded = await _decode(bytes);
    if (!mounted) return;
    setState(() {
      _originalImage = original;
      _image = decoded;
      _previewBytes = bytes;
      _isLoading = false;
    });
  }

  Future<img.Image> _decode(Uint8List bytes) async {
    img.Image? decoded = img.decodeImage(bytes);
    if (decoded == null) throw Exception('Could not decode image');
    if (decoded.numChannels < 4) decoded = decoded.convert(numChannels: 4);
    return decoded;
  }

  void _onImageTap(TapDownDetails details) {
    if (_mode != _EditMode.fill || _image == null || _isProcessing) return;
    final coords = _toImageCoords(details.localPosition);
    if (coords == null) return;
    _doFloodFill(coords.dx.round(), coords.dy.round());
  }

  Offset? _toImageCoords(Offset localPos) {
    if (_image == null || _widgetSize.width == 0 || _widgetSize.height == 0)
      return null;

    final imgW = _image!.width.toDouble();
    final imgH = _image!.height.toDouble();
    final fit = BoxFit.contain;
    final fitted = applyBoxFit(fit, Size(imgW, imgH), _widgetSize);
    final destRect = Alignment.center.inscribe(
      fitted.destination,
      Offset.zero & _widgetSize,
    );

    if (!destRect.contains(localPos)) return null;

    final dx = (localPos.dx - destRect.left) / destRect.width * imgW;
    final dy = (localPos.dy - destRect.top) / destRect.height * imgH;

    if (dx < 0 || dx >= imgW || dy < 0 || dy >= imgH) return null;
    return Offset(dx, dy);
  }

  void _doFloodFill(int imgX, int imgY) {
    if (_image == null || _isProcessing) return;
    final w = _image!.width;
    final h = _image!.height;
    if (imgX < 0 || imgX >= w || imgY < 0 || imgY >= h) return;

    final px = _image!.getPixel(imgX, imgY);
    if (px.a.toInt() == 0) {
      _showInfo('That area is already transparent.');
      return;
    }

    final snapshot = Uint8List.fromList(img.encodePng(_image!));
    _undoStack.add(snapshot);

    _preciseFloodFill(
      _image!,
      imgX,
      imgY,
      px.r.toInt(),
      px.g.toInt(),
      px.b.toInt(),
      _tolerance,
    );

    _cleanEdgeFringe(
      _image!,
      px.r.toInt(),
      px.g.toInt(),
      px.b.toInt(),
      _tolerance * 1.6,
    );

    final newBytes = Uint8List.fromList(img.encodePng(_image!));
    if (!mounted) return;
    setState(() {
      _previewBytes = newBytes;
      _isProcessing = false;
    });
  }

  void _preciseFloodFill(
    img.Image image,
    int startX,
    int startY,
    int bgR,
    int bgG,
    int bgB,
    double tolerance,
  ) {
    final w = image.width;
    final h = image.height;
    final visited = Uint8List(w * h);
    final stack = <int>[startY * w + startX];
    final deltaETolerance = tolerance * tolerance;

    while (stack.isNotEmpty) {
      final idx = stack.removeLast();
      if (visited[idx] == 1) continue;
      visited[idx] = 1;

      final x = idx % w;
      final y = idx ~/ w;

      final px = image.getPixel(x, y);
      if (px.a.toInt() == 0) continue;

      final r = px.r.toInt();
      final g = px.g.toInt();
      final b = px.b.toInt();

      final dr = (r - bgR).toDouble();
      final dg = (g - bgG).toDouble();
      final db = (b - bgB).toDouble();
      final distSq = dr * dr + dg * dg + db * db;

      if (distSq <= deltaETolerance) {
        image.setPixelRgba(x, y, 0, 0, 0, 0);
        if (x > 0) stack.add(idx - 1);
        if (x < w - 1) stack.add(idx + 1);
        if (y > 0) stack.add(idx - w);
        if (y < h - 1) stack.add(idx + w);
      }
    }
  }

  void _cleanEdgeFringe(
    img.Image image,
    int bgR,
    int bgG,
    int bgB,
    double tolerance,
  ) {
    final w = image.width;
    final h = image.height;
    final toRemove = <int>[];
    final deltaETolerance = tolerance * tolerance;

    for (int y = 0; y < h; y++) {
      for (int x = 0; x < w; x++) {
        final px = image.getPixel(x, y);
        if (px.a.toInt() == 0) continue;

        bool hasTransparentNeighbour = false;
        if (x > 0 && image.getPixel(x - 1, y).a.toInt() == 0)
          hasTransparentNeighbour = true;
        if (!hasTransparentNeighbour &&
            x < w - 1 &&
            image.getPixel(x + 1, y).a.toInt() == 0)
          hasTransparentNeighbour = true;
        if (!hasTransparentNeighbour &&
            y > 0 &&
            image.getPixel(x, y - 1).a.toInt() == 0)
          hasTransparentNeighbour = true;
        if (!hasTransparentNeighbour &&
            y < h - 1 &&
            image.getPixel(x, y + 1).a.toInt() == 0)
          hasTransparentNeighbour = true;
        if (!hasTransparentNeighbour &&
            x > 0 &&
            y > 0 &&
            image.getPixel(x - 1, y - 1).a.toInt() == 0)
          hasTransparentNeighbour = true;
        if (!hasTransparentNeighbour &&
            x < w - 1 &&
            y > 0 &&
            image.getPixel(x + 1, y - 1).a.toInt() == 0)
          hasTransparentNeighbour = true;
        if (!hasTransparentNeighbour &&
            x > 0 &&
            y < h - 1 &&
            image.getPixel(x - 1, y + 1).a.toInt() == 0)
          hasTransparentNeighbour = true;
        if (!hasTransparentNeighbour &&
            x < w - 1 &&
            y < h - 1 &&
            image.getPixel(x + 1, y + 1).a.toInt() == 0)
          hasTransparentNeighbour = true;

        if (!hasTransparentNeighbour) continue;

        final r = px.r.toInt();
        final g = px.g.toInt();
        final b = px.b.toInt();
        final dr = (r - bgR).toDouble();
        final dg = (g - bgG).toDouble();
        final db = (b - bgB).toDouble();
        final distSq = dr * dr + dg * dg + db * db;

        if (distSq <= deltaETolerance) {
          toRemove.add(y * w + x);
        }
      }
    }

    for (final idx in toRemove) {
      final x = idx % w;
      final y = idx ~/ w;
      image.setPixelRgba(x, y, 0, 0, 0, 0);
    }
  }

  void _onBrushStart(DragStartDetails details) {
    if (_mode == _EditMode.fill || _image == null) return;
    if (!_strokeActive) {
      final snapshot = Uint8List.fromList(img.encodePng(_image!));
      _undoStack.add(snapshot);
      _strokeActive = true;
    }
    _applyBrushAt(details.localPosition);
  }

  void _onBrushUpdate(DragUpdateDetails details) {
    if (_mode == _EditMode.fill || _image == null) return;
    _applyBrushAt(details.localPosition);
    _schedulePreviewUpdate();
  }

  int _pendingUpdates = 0;
  void _schedulePreviewUpdate() {
    _pendingUpdates++;
    if (_pendingUpdates > 3) return;
    Future.microtask(() {
      if (!mounted || _image == null) return;
      final bytes = Uint8List.fromList(img.encodePng(_image!));
      if (mounted) setState(() => _previewBytes = bytes);
      _pendingUpdates = 0;
    });
  }

  void _onBrushEnd(DragEndDetails details) {
    if (!mounted || _image == null) return;
    _strokeActive = false;
    _pendingUpdates = 0;
    final newBytes = Uint8List.fromList(img.encodePng(_image!));
    setState(() => _previewBytes = newBytes);
  }

  void _applyBrushAt(Offset localPos) {
    final coords = _toImageCoords(localPos);
    if (coords == null || _image == null) return;
    final restoreOriginal = _mode == _EditMode.restore;
    if (restoreOriginal && _originalImage == null) return;
    final cx = coords.dx.round();
    final cy = coords.dy.round();
    final r = _eraserSize.round();
    for (int dy = -r; dy <= r; dy++) {
      for (int dx = -r; dx <= r; dx++) {
        if (dx * dx + dy * dy <= r * r) {
          final px = cx + dx;
          final py = cy + dy;
          if (px >= 0 && py >= 0 && px < _image!.width && py < _image!.height) {
            if (restoreOriginal) {
              final originalPixel = _originalImage!.getPixel(px, py);
              _image!.setPixelRgba(
                px,
                py,
                originalPixel.r.toInt(),
                originalPixel.g.toInt(),
                originalPixel.b.toInt(),
                originalPixel.a.toInt(),
              );
            } else {
              _image!.setPixelRgba(px, py, 0, 0, 0, 0);
            }
          }
        }
      }
    }
  }

  Future<void> _undo() async {
    if (_undoStack.isEmpty) return;
    setState(() => _isProcessing = true);
    final previous = _undoStack.removeLast();
    final decoded = await _decode(previous);
    if (!mounted) return;
    setState(() {
      _image = decoded;
      _previewBytes = previous;
      _isProcessing = false;
    });
  }

  Future<void> _reset() async {
    setState(() => _isProcessing = true);
    _undoStack.clear();
    final bytes = await widget.imageFile.readAsBytes();
    final decoded = await _decode(bytes);
    if (!mounted) return;
    setState(() {
      _image = decoded;
      _previewBytes = bytes;
      _isProcessing = false;
    });
  }

  Future<void> _done() async {
    if (_image == null) return;
    setState(() => _isProcessing = true);
    final dir = await getApplicationDocumentsDirectory();
    final fileName = 'manual_bg_${DateTime.now().millisecondsSinceEpoch}.png';
    final outPath = p.join(dir.path, fileName);
    await File(
      outPath,
    ).writeAsBytes(Uint8List.fromList(img.encodePng(_image!)));
    if (!mounted) return;
    Navigator.pop(context, File(outPath));
  }

  void _showInfo(String msg) {
    final now = DateTime.now();
    if (_lastSnackbarTime != null &&
        now.difference(_lastSnackbarTime!).inMilliseconds < 2000) {
      return;
    }
    _lastSnackbarTime = now;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.info_outline, color: Colors.white, size: 20),
              const SizedBox(width: 10),
              Expanded(child: Text(msg, style: const TextStyle(fontSize: 14))),
            ],
          ),
          backgroundColor: const Color(0xFF2D6A4F),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          duration: const Duration(seconds: 2),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: linen,
      drawer: const AppDrawer(),
      body: SafeArea(
        child: FadeTransition(
          opacity: _fadeAnimation,
          child: SlideTransition(
            position: _slideAnimation,
            child: Column(
              children: [
                // Custom App Bar
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  decoration: BoxDecoration(
                    color: linen,
                    border: Border(
                      bottom: BorderSide(
                        color: softSage.withValues(alpha: 0.2),
                        width: 1,
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        icon: Icon(Icons.arrow_back_rounded, color: forestInk),
                        onPressed: () => Navigator.pop(context),
                      ),
                      Expanded(
                        child: Text(
                          'Background Remover',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            color: forestInk,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                      // Actions
                      _AnimatedIconButton(
                        icon: Icons.undo_rounded,
                        onPressed:
                            _undoStack.isEmpty || _isProcessing ? null : _undo,
                        isEnabled: _undoStack.isNotEmpty && !_isProcessing,
                      ),
                      _AnimatedIconButton(
                        icon: Icons.refresh_rounded,
                        onPressed: _isProcessing ? null : _reset,
                        isEnabled: !_isProcessing,
                      ),
                      _AnimatedIconButton(
                        icon: Icons.check_rounded,
                        onPressed:
                            _isProcessing || _image == null ? null : _done,
                        isEnabled: _image != null && !_isProcessing,
                        isPrimary: true,
                      ),
                    ],
                  ),
                ),

                // Loading state
                if (_isLoading)
                  Expanded(
                    child: Center(
                      child: CircularProgressIndicator(color: forestInk),
                    ),
                  )
                else
                  Expanded(
                    child: Column(
                      children: [
                        // Mode selector
                        FadeTransition(
                          opacity: _fadeAnimation,
                          child: SlideTransition(
                            position: _slideAnimation,
                            child: Container(
                              color: linen,
                              padding: const EdgeInsets.fromLTRB(
                                16,
                                12,
                                16,
                                12,
                              ),
                              decoration: BoxDecoration(
                                border: Border(
                                  bottom: BorderSide(
                                    color: softSage.withValues(alpha: 0.2),
                                    width: 1,
                                  ),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: _buildModeButton(_EditMode.fill),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: _buildModeButton(_EditMode.eraser),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: _buildModeButton(_EditMode.restore),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),

                        // Instruction banner
                        FadeTransition(
                          opacity: _fadeAnimation,
                          child: SlideTransition(
                            position: _slideAnimation,
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                                vertical: 12,
                              ),
                              decoration: BoxDecoration(
                                color: forestInk.withValues(alpha: 0.06),
                                border: Border(
                                  bottom: BorderSide(
                                    color: softSage.withValues(alpha: 0.2),
                                    width: 1,
                                  ),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    _mode == _EditMode.fill
                                        ? Icons.colorize_rounded
                                        : _mode == _EditMode.eraser
                                        ? Icons.auto_fix_high_rounded
                                        : Icons.brush_rounded,
                                    color: forestInk,
                                    size: 20,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      _mode == _EditMode.fill
                                          ? 'Tap on a colour to remove it precisely. Use low tolerance for clean edges.'
                                          : _mode == _EditMode.eraser
                                          ? 'Swipe over areas you want to erase. Adjust size below.'
                                          : 'Paint over erased areas to restore the original photo.',
                                      style: TextStyle(
                                        color: forestInk.withValues(alpha: 0.7),
                                        fontSize: 13,
                                        height: 1.4,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),

                        // Image canvas
                        Expanded(
                          child: Stack(
                            children: [
                              Positioned.fill(
                                child: CustomPaint(
                                  painter: _CheckerboardPainter(),
                                ),
                              ),
                              Positioned.fill(
                                child: LayoutBuilder(
                                  builder: (context, constraints) {
                                    _widgetSize = Size(
                                      constraints.maxWidth,
                                      constraints.maxHeight,
                                    );
                                    return GestureDetector(
                                      onTapDown:
                                          _mode == _EditMode.fill
                                              ? _onImageTap
                                              : null,
                                      onPanStart:
                                          _mode == _EditMode.fill
                                              ? null
                                              : _onBrushStart,
                                      onPanUpdate:
                                          _mode == _EditMode.fill
                                              ? null
                                              : _onBrushUpdate,
                                      onPanEnd:
                                          _mode == _EditMode.fill
                                              ? null
                                              : _onBrushEnd,
                                      child:
                                          _previewBytes != null
                                              ? Image.memory(
                                                _previewBytes!,
                                                fit: BoxFit.contain,
                                                gaplessPlayback: true,
                                              )
                                              : const SizedBox(),
                                    );
                                  },
                                ),
                              ),
                              if (_isProcessing)
                                Positioned.fill(
                                  child: Container(
                                    color: forestInk.withValues(alpha: 0.5),
                                    child: Center(
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          CircularProgressIndicator(
                                            color: forestInk,
                                          ),
                                          const SizedBox(height: 16),
                                          Text(
                                            'Processing…',
                                            style: TextStyle(
                                              color: linen,
                                              fontSize: 16,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),

                        // Bottom controls
                        FadeTransition(
                          opacity: _fadeAnimation,
                          child: SlideTransition(
                            position: _slideAnimation,
                            child: Container(
                              padding: const EdgeInsets.fromLTRB(
                                20,
                                16,
                                20,
                                24,
                              ),
                              decoration: BoxDecoration(
                                color: linen,
                                border: Border(
                                  top: BorderSide(
                                    color: softSage.withValues(alpha: 0.2),
                                    width: 1,
                                  ),
                                ),
                              ),
                              child:
                                  _mode == _EditMode.fill
                                      ? _buildToleranceSlider()
                                      : _buildEraserSizeSlider(),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildModeButton(_EditMode mode) {
    final isActive = _mode == mode;
    final label = switch (mode) {
      _EditMode.fill => 'Remove',
      _EditMode.eraser => 'Erase',
      _EditMode.restore => 'Restore',
    };
    final icon = switch (mode) {
      _EditMode.fill => Icons.colorize_rounded,
      _EditMode.eraser => Icons.auto_fix_high_rounded,
      _EditMode.restore => Icons.brush_rounded,
    };

    return GestureDetector(
      onTap: () => setState(() => _mode = mode),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: isActive ? forestInk : linen,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isActive ? forestInk : softSage.withValues(alpha: 0.3),
            width: 2,
          ),
          boxShadow:
              isActive
                  ? [
                    BoxShadow(
                      color: forestInk.withValues(alpha: 0.3),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ]
                  : [],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: isActive ? linen : forestInk, size: 20),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                color: isActive ? linen : forestInk,
                fontWeight: FontWeight.w600,
                fontSize: 14,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildToleranceSlider() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Colour Tolerance',
              style: TextStyle(
                color: forestInk.withValues(alpha: 0.7),
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
            _buildBadge(_tolerance.round().toString()),
          ],
        ),
        const SizedBox(height: 8),
        _buildSlider(
          value: _tolerance,
          min: 5,
          max: 80,
          leftLabel: 'Precise',
          rightLabel: 'Wide',
          onChanged: (v) => setState(() => _tolerance = v),
        ),
        const SizedBox(height: 8),
        Text(
          'Keep low (5–20) for clean edges. Raise only if colour is patchy.',
          style: TextStyle(
            color: forestInk.withValues(alpha: 0.5),
            fontSize: 11,
          ),
        ),
      ],
    );
  }

  Widget _buildEraserSizeSlider() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              _mode == _EditMode.restore ? 'Brush Size' : 'Eraser Size',
              style: TextStyle(
                color: forestInk.withValues(alpha: 0.7),
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
            _buildBadge('${_eraserSize.round()}px'),
          ],
        ),
        const SizedBox(height: 8),
        _buildSlider(
          value: _eraserSize,
          min: 5,
          max: 80,
          leftLabel: 'Small',
          rightLabel: 'Large',
          onChanged: (v) => setState(() => _eraserSize = v),
        ),
        const SizedBox(height: 8),
        Text(
          _mode == _EditMode.restore
              ? 'Paint over areas to restore pixels from the original photo.'
              : 'Swipe over areas to erase. Each stroke can be undone.',
          style: TextStyle(
            color: forestInk.withValues(alpha: 0.5),
            fontSize: 11,
          ),
        ),
      ],
    );
  }

  Widget _buildBadge(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: forestInk,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: linen,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _buildSlider({
    required double value,
    required double min,
    required double max,
    required String leftLabel,
    required String rightLabel,
    required ValueChanged<double> onChanged,
  }) {
    return Row(
      children: [
        Text(
          leftLabel,
          style: TextStyle(
            color: forestInk.withValues(alpha: 0.55),
            fontSize: 11,
          ),
        ),
        Expanded(
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: forestInk,
              inactiveTrackColor: softSage.withValues(alpha: 0.3),
              thumbColor: forestInk,
              overlayColor: forestInk.withValues(alpha: 0.2),
              trackHeight: 4,
            ),
            child: Slider(
              value: value,
              min: min,
              max: max,
              onChanged: _isProcessing ? null : onChanged,
            ),
          ),
        ),
        Text(
          rightLabel,
          style: TextStyle(
            color: forestInk.withValues(alpha: 0.4),
            fontSize: 11,
          ),
        ),
      ],
    );
  }
}

class _AnimatedIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onPressed;
  final bool isEnabled;
  final bool isPrimary;

  const _AnimatedIconButton({
    required this.icon,
    this.onPressed,
    this.isEnabled = true,
    this.isPrimary = false,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: isEnabled ? onPressed : null,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color:
                  isPrimary
                      ? (isEnabled
                          ? forestInk
                          : forestInk.withValues(alpha: 0.4))
                      : (isEnabled
                          ? forestInk.withValues(alpha: 0.08)
                          : softSage.withValues(alpha: 0.1)),
              borderRadius: BorderRadius.circular(12),
              border:
                  isPrimary
                      ? null
                      : Border.all(
                        color:
                            isEnabled
                                ? softSage.withValues(alpha: 0.3)
                                : softSage.withValues(alpha: 0.15),
                        width: 1,
                      ),
            ),
            child: Icon(
              icon,
              color:
                  isPrimary
                      ? linen
                      : (isEnabled
                          ? forestInk
                          : forestInk.withValues(alpha: 0.4)),
              size: 22,
            ),
          ),
        ),
      ),
    );
  }
}

class _CheckerboardPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    const tileSize = 12.0;
    final paintLight = Paint()..color = softSage.withValues(alpha: 0.15);
    final paintDark = Paint()..color = softSage.withValues(alpha: 0.25);
    for (double y = 0; y < size.height; y += tileSize) {
      for (double x = 0; x < size.width; x += tileSize) {
        final isEven =
            ((x / tileSize).floor() + (y / tileSize).floor()) % 2 == 0;
        canvas.drawRect(
          Rect.fromLTWH(x, y, tileSize, tileSize),
          isEven ? paintLight : paintDark,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatMessage {
  final String text;
  final bool isUser;
  final bool isError;

  const _ChatMessage({
    required this.text,
    required this.isUser,
    this.isError = false,
  });
}

class _ChatScreenState extends State<ChatScreen> with TickerProviderStateMixin {
  final List<_ChatMessage> _messages = [];
  final TextEditingController _controller = TextEditingController();
  final TextEditingController _occasionController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  late TabController _tabController;
  bool _isLoading = false;
  bool _isRecommending = false;
  bool _hasRequestedRecommendation = false;
  String? _recommendationMessage;
  String? _recommendationError;
  List<Map<String, dynamic>> _recommendedItems = [];

  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 600),
      vsync: this,
    );
    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeOut),
    );
    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.2),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeOutCubic),
    );
    _animationController.forward();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _animationController.dispose();
    _controller.dispose();
    _occasionController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _sendMessage() async {
    final String text = _controller.text.trim();
    if (text.isEmpty || _isLoading) return;

    setState(() {
      _messages.add(_ChatMessage(text: text, isUser: true));
      _controller.clear();
      _isLoading = true;
    });
    _scrollToBottom();

    try {
      final items = await DBHelper.instance.getItems();
      final itemDetails = items
          .take(40)
          .map((item) {
            final name = item['brand']?.toString().trim();
            final category = item['mainCategory']?.toString().trim();
            final subcategory = item['category']?.toString().trim();
            final colors = item['colors']?.toString().trim();
            return [
              if (name != null && name.isNotEmpty) name,
              if (category != null && category.isNotEmpty) category,
              if (subcategory != null && subcategory.isNotEmpty) subcategory,
              if (colors != null && colors.isNotEmpty) 'colors: $colors',
            ].join(' - ');
          })
          .where((line) => line.isNotEmpty)
          .join('; ');
      final wardrobeSummary =
          items.isEmpty
              ? 'The user has no saved wardrobe items yet.'
              : 'The user has ${items.length} saved item(s). '
                  '${itemDetails.isEmpty ? 'No names or categories are available.' : 'Items: $itemDetails'}'
                  '${items.length > 40 ? '; only the first 40 are listed' : ''}.';
      final conversation =
          _messages
              .where((message) => !message.isError)
              .map(
                (message) => {
                  'role': message.isUser ? 'user' : 'assistant',
                  'content': message.text,
                },
              )
              .toList();
      final recentConversation =
          conversation.length > 12
              ? conversation.sublist(conversation.length - 12)
              : conversation;
      final reply = await WardrobeAiService.reply(
        conversation: recentConversation,
        wardrobeSummary: wardrobeSummary,
      );

      if (!mounted) return;
      setState(() {
        _messages.add(_ChatMessage(text: reply, isUser: false));
        _isLoading = false;
      });
    } catch (e) {
      _showError('Could not get an AI response: $e');
    }
    _scrollToBottom();
  }

  Future<void> _generateRecommendation() async {
    if (_isRecommending) return;
    setState(() {
      _isRecommending = true;
      _hasRequestedRecommendation = true;
      _recommendationError = null;
      _recommendationMessage = null;
      _recommendedItems = [];
    });

    try {
      final items = await DBHelper.instance.getItems();
      final photographedItems = items.where(StorageService.hasPhoto).toList();
      if (photographedItems.isEmpty) {
        throw StateError(
          'Add photos to your wardrobe before asking for an outfit recommendation.',
        );
      }

      final recommendation = await WardrobeAiService.recommendOutfit(
        items: photographedItems,
        occasion: _occasionController.text,
      );
      final itemsById = <int, Map<String, dynamic>>{};
      for (final item in photographedItems) {
        final id = int.tryParse(item['id']?.toString() ?? '');
        if (id != null) itemsById[id] = item;
      }
      final recommendedItems =
          recommendation.itemIds
              .map((id) => itemsById[id])
              .whereType<Map<String, dynamic>>()
              .toList();
      if (recommendedItems.isEmpty) {
        throw const FormatException(
          'The AI did not select any of your saved wardrobe photos.',
        );
      }

      if (!mounted) return;
      setState(() {
        _recommendationMessage = recommendation.message;
        _recommendedItems = recommendedItems;
        _isRecommending = false;
      });
    } catch (error, stackTrace) {
      debugPrint('Could not generate an outfit recommendation: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (!mounted) return;
      setState(() {
        _recommendationError =
            error is StateError
                ? error.message.toString()
                : error is FormatException
                ? error.message
                : 'Could not get a recommendation. Check your connection and try again.';
        _isRecommending = false;
      });
    }
  }

  void _showError(String msg) {
    if (!mounted) return;
    setState(() {
      _messages.add(_ChatMessage(text: msg, isUser: false, isError: true));
      _isLoading = false;
    });
    _scrollToBottom();
  }

  Widget _buildRecommendationTab() {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Get an outfit from your wardrobe',
            style: TextStyle(
              color: colors.onSurface,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'AI uses item details to choose an outfit. Your photos stay on this device.',
            style: TextStyle(color: colors.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _occasionController,
            maxLength: 100,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              hintText: 'Occasion or style (optional)',
              counterText: '',
            ),
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: _isRecommending ? null : _generateRecommendation,
            icon:
                _isRecommending
                    ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                    : const Icon(Icons.auto_awesome_rounded),
            label: Text(
              _isRecommending
                  ? 'Choosing your outfit...'
                  : 'Recommend an outfit',
            ),
          ),
          const SizedBox(height: 16),
          Expanded(child: _buildRecommendationResult()),
        ],
      ),
    );
  }

  Widget _buildRecommendationResult() {
    final colors = Theme.of(context).colorScheme;
    if (_isRecommending) {
      return Center(child: CircularProgressIndicator(color: colors.primary));
    }

    if (_recommendationError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Text(
            _recommendationError!,
            textAlign: TextAlign.center,
            style: TextStyle(color: colors.error),
          ),
        ),
      );
    }

    if (!_hasRequestedRecommendation || _recommendationMessage == null) {
      return Center(
        child: Text(
          'Ask for an outfit to see matching photos from your wardrobe.',
          textAlign: TextAlign.center,
          style: TextStyle(color: colors.onSurfaceVariant),
        ),
      );
    }

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: SelectableText(
                _recommendationMessage!,
                style: TextStyle(
                  color: colors.onSurface,
                  fontSize: 16,
                  height: 1.4,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Your outfit',
            style: TextStyle(
              color: colors.onSurface,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 200,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _recommendedItems.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder:
                  (context, index) =>
                      _buildRecommendedItemCard(_recommendedItems[index]),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecommendedItemCard(Map<String, dynamic> item) {
    final colors = Theme.of(context).colorScheme;
    final imagePath = item['imagePath']?.toString() ?? '';
    final imageProvider = StorageService.imageProviderForPath(imagePath);
    final title = item['category']?.toString().trim();
    final subtitle = item['brand']?.toString().trim();

    return SizedBox(
      width: 160,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child:
                  imageProvider == null
                      ? Icon(
                        Icons.checkroom_rounded,
                        size: 44,
                        color: colors.onSurfaceVariant,
                      )
                      : Image(
                        image: imageProvider,
                        fit: BoxFit.cover,
                        errorBuilder:
                            (_, _, _) => Center(
                              child: Icon(
                                Icons.broken_image_outlined,
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                      ),
            ),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title == null || title.isEmpty ? 'Wardrobe item' : title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: colors.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (subtitle != null && subtitle.isNotEmpty)
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: colors.onSurfaceVariant),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBubble(_ChatMessage message, int index) {
    final bool isUser = message.isUser;
    final bool isError = message.isError;
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    final Color bubbleColor = isUser ? Colors.black : Colors.white;
    final Color textColor = isUser ? Colors.white : Colors.black;

    return AnimatedBuilder(
      animation: _animationController,
      builder: (context, child) {
        final delay = (index * 50).clamp(0, 200).toDouble();
        final progress =
            (_animationController.value * 600 - delay).clamp(0.0, 600.0) /
            600.0;
        final opacity = progress.clamp(0.0, 1.0);
        final offset = Offset(0, 20 * (1 - progress.clamp(0.0, 1.0)));

        return Opacity(
          opacity: opacity,
          child: Transform.translate(
            offset: offset,
            child: Align(
              alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.of(context).size.width * 0.78,
                ),
                child: Container(
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: bubbleColor,
                    borderRadius: BorderRadius.only(
                      topLeft: const Radius.circular(18),
                      topRight: const Radius.circular(18),
                      bottomLeft: Radius.circular(isUser ? 18 : 4),
                      bottomRight: Radius.circular(isUser ? 4 : 18),
                    ),
                    border: Border.all(
                      color:
                          isDarkMode && isUser
                              ? Colors.white
                              : Colors.black.withValues(alpha: 0.12),
                      width: isError ? 2 : 1,
                    ),
                  ),
                  child: SelectableText(
                    message.text,
                    style: TextStyle(
                      color: textColor,
                      fontSize: 16,
                      height: 1.35,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildTypingBubble() {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: softSage.withValues(alpha: 0.15),
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(18),
            topRight: Radius.circular(18),
            bottomLeft: Radius.circular(4),
            bottomRight: Radius.circular(18),
          ),
          border: Border.all(color: softSage.withValues(alpha: 0.2)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _TypingDot(delay: 0),
            const SizedBox(width: 4),
            _TypingDot(delay: 150),
            const SizedBox(width: 4),
            _TypingDot(delay: 300),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    final textColor = Theme.of(context).colorScheme.onSurface;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: FadeTransition(
          opacity: _fadeAnimation,
          child: SlideTransition(
            position: _slideAnimation,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: forestInk.withValues(alpha: 0.06),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.checkroom_outlined,
                    size: 56,
                    color: forestInk.withValues(alpha: 0.5),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Ask me for outfit ideas!',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                    color: forestInk,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Your wardrobe details and messages are sent to Groq AI for replies. Photos are not sent.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 15, color: textColor),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Send button built without a FloatingActionButton, so it has no Hero
  /// and can't clash with other screens' FABs during navigation.
  Widget _buildSendButton() {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        boxShadow:
            _isLoading
                ? []
                : [
                  BoxShadow(
                    color: forestInk.withValues(alpha: 0.3),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
      ),
      child: Material(
        color:
            _isLoading
                ? Colors.grey
                : isDarkMode
                ? Colors.white
                : Colors.black,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: _isLoading ? null : _sendMessage,
          child: SizedBox(
            width: 56,
            height: 56,
            child: Icon(
              Icons.send_rounded,
              color: isDarkMode ? Colors.black : Colors.white,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final int itemCount = _messages.length + (_isLoading ? 1 : 0);
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    final colors = Theme.of(context).colorScheme;
    final textColor = isDarkMode ? Colors.white : Colors.black;
    final inputColor = isDarkMode ? Colors.black : Colors.white;

    return Scaffold(
      backgroundColor: linen,
      drawer: const AppDrawer(),
      appBar: ModernAppBar(
        title: 'Porma',
        centerTitle: false,
        backgroundColor: linen,
        elevation: 0,
        leading: IconButton(
          tooltip: 'Back',
          onPressed: () => Navigator.maybePop(context),
          icon: Icon(Icons.arrow_back_rounded, color: forestInk),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
              child: Material(
                color: weatherSurface,
                borderRadius: BorderRadius.circular(18),
                child: TabBar(
                  controller: _tabController,
                  dividerColor: Colors.transparent,
                  indicatorSize: TabBarIndicatorSize.tab,
                  indicatorPadding: const EdgeInsets.all(4),
                  indicator: BoxDecoration(
                    color: colors.primary.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  labelColor: colors.onSurface,
                  unselectedLabelColor: colors.onSurfaceVariant,
                  labelStyle: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                  tabs: const [
                    Tab(
                      icon: Icon(Icons.chat_bubble_outline_rounded, size: 18),
                      text: 'Chat with AI',
                    ),
                    Tab(
                      icon: Icon(Icons.checkroom_rounded, size: 18),
                      text: 'AI Dress Recommendations',
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  Column(
                    children: [
                      Expanded(
                        child:
                            itemCount == 0
                                ? _buildEmptyState()
                                : ListView.builder(
                                  controller: _scrollController,
                                  padding: const EdgeInsets.all(16),
                                  itemCount: itemCount,
                                  itemBuilder: (context, index) {
                                    if (index == _messages.length) {
                                      return _buildTypingBubble();
                                    }
                                    return _buildBubble(
                                      _messages[index],
                                      index,
                                    );
                                  },
                                ),
                      ),
                      Container(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                        decoration: BoxDecoration(
                          color: linen,
                          border: Border(
                            top: BorderSide(
                              color: softSage.withValues(alpha: 0.2),
                              width: 1,
                            ),
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Container(
                                decoration: BoxDecoration(
                                  color: inputColor,
                                  borderRadius: BorderRadius.circular(24),
                                  border: Border.all(
                                    color: softSage.withValues(alpha: 0.3),
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: forestInk.withValues(alpha: 0.04),
                                      blurRadius: 8,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                                child: TextField(
                                  controller: _controller,
                                  minLines: 1,
                                  maxLines: 4,
                                  textInputAction: TextInputAction.send,
                                  textCapitalization:
                                      TextCapitalization.sentences,
                                  style: TextStyle(
                                    color: textColor,
                                    fontSize: 16,
                                  ),
                                  decoration: InputDecoration(
                                    hintText:
                                        'Ask about your saved wardrobe...',
                                    hintStyle: TextStyle(color: textColor),
                                    filled: true,
                                    fillColor: Colors.transparent,
                                    border: InputBorder.none,
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 20,
                                      vertical: 12,
                                    ),
                                  ),
                                  onSubmitted: (_) => _sendMessage(),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            _buildSendButton(),
                          ],
                        ),
                      ),
                    ],
                  ),
                  _buildRecommendationTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TypingDot extends StatefulWidget {
  final int delay;

  const _TypingDot({required this.delay});

  @override
  State<_TypingDot> createState() => _TypingDotState();
}

class _TypingDotState extends State<_TypingDot>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 1200),
      vsync: this,
    )..repeat(reverse: true);

    Future.delayed(Duration(milliseconds: widget.delay), () {
      if (mounted) _controller.forward();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Transform.scale(
          scale: 0.5 + 0.5 * _controller.value,
          child: Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: forestInk.withValues(alpha: 0.6),
              shape: BoxShape.circle,
            ),
          ),
        );
      },
    );
  }
}
