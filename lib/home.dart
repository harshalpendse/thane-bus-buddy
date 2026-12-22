import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import 'api.dart';
import 'led.dart';
import 'models.dart';
import 'press.dart';
import 'reach.dart';
import 'screens.dart';
import 'sheet.dart';
import 'theme.dart';
import 'widgets.dart';

const _blue = Color(0xFF1D6FE0);
const _thane = LatLng(19.2183, 72.9781);

enum _Tab { map, routes, saved }

typedef Nearby = ({LatLng me, List<Stop> stops});

Future<Nearby> _loadNearby() async {
  if (!await Geolocator.isLocationServiceEnabled()) {
    throw Exception('Turn on Location, then try again.');
  }
  var permission = await Geolocator.checkPermission();
  if (permission == LocationPermission.denied) {
    permission = await Geolocator.requestPermission();
  }
  if (permission == LocationPermission.denied ||
      permission == LocationPermission.deniedForever) {
    throw Exception('Allow location for this app in Settings, or use search.');
  }
  final p = await Geolocator.getCurrentPosition(
    // Android's own LocationManager: no Google Play Services (F-Droid rule).
    locationSettings: AndroidSettings(
        forceLocationManager: true,
        accuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 20)),
  );
  final me = LatLng(p.latitude, p.longitude);
  lastKnown = me;

  // The API returns only 8 stops per point, so also ask about 300 m around.
  const around = [(0.003, 0.0), (-0.003, 0.0), (0.0, 0.003), (0.0, -0.003)];
  final replies = await Future.wait([
    Api.nearby(me.latitude, me.longitude),
    for (final (dLat, dLon) in around)
      Api.nearby(me.latitude + dLat, me.longitude + dLon)
          .catchError((_) => <String, dynamic>{}),
  ]);
  final stops = groupStops([for (final r in replies) ...objects(r['stops'])]);
  for (final s in stops) {
    s.metres = Geolocator.distanceBetween(
        me.latitude, me.longitude, s.point.latitude, s.point.longitude);
  }
  stops.sort((a, b) => a.metres.compareTo(b.metres));
  return (me: me, stops: stops.take(12).toList());
}

/// One screen: the map, a sheet of stops over it and three tabs under it.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _map = MapController();
  final _sheet = GlobalKey<StopSheetState>();
  final _search = TextEditingController();

  Nearby? _near;
  String? _error;
  bool _loading = false;

  _Tab _tab = _Tab.map;
  List<Stop> _saved = const [];
  bool _searching = false;
  String _query = '';
  List<Stop>? _found;
  String? _searchError;
  Timer? _typing;

  @override
  void initState() {
    super.initState();
    _locate();
  }

  @override
  void dispose() {
    _typing?.cancel();
    _search.dispose();
    _map.dispose();
    super.dispose();
  }

  Future<void> _locate() async {
    if (_loading) return;
    _loading = true;
    try {
      final near = await _loadNearby();
      if (!mounted) return;
      setState(() {
        _near = near;
        _error = null;
      });
      final points = [near.me, for (final s in near.stops.take(5)) s.point];
      if (points.length > 1) {
        _map.fitCamera(CameraFit.coordinates(
            coordinates: points,
            padding: const EdgeInsets.fromLTRB(50, 90, 50, 220),
            maxZoom: 17));
      } else {
        _map.move(near.me, 16);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = '$e'.replaceFirst('Exception: ', ''));
      }
    } finally {
      _loading = false;
    }
  }

  Future<void> _reloadSaved() async {
    final saved = await Saved.all();
    if (mounted) setState(() => _saved = saved);
  }

  void _go(_Tab tab) {
    HapticFeedback.selectionClick();
    _stopSearch();
    setState(() => _tab = tab);
    if (tab == _Tab.saved) _reloadSaved();
    _sheet.currentState?.snapTo(tab == _Tab.map ? Detent.peek : Detent.full);
  }

  void _startSearch() {
    setState(() => _searching = true);
    _sheet.currentState?.snapTo(Detent.full);
  }

  void _stopSearch() {
    _typing?.cancel();
    _search.clear();
    FocusScope.of(context).unfocus();
    setState(() {
      _searching = false;
      _query = '';
      _found = null;
      _searchError = null;
    });
  }

  void _typed(String text) {
    _typing?.cancel();
    final query = text.trim();
    setState(() {
      _query = query;
      _found = null;
      _searchError = null;
    });
    if (query.length < 2) return;
    // Wait for a pause, to stay within the API's rate limit.
    _typing = Timer(const Duration(milliseconds: 450), () async {
      try {
        final found =
            groupStops(objects((await Api.search(query))['places']));
        if (mounted && query == _query) setState(() => _found = found);
      } catch (e) {
        if (mounted && query == _query) {
          setState(
              () => _searchError = '$e'.replaceFirst('Exception: ', ''));
        }
      }
    });
  }

  Future<void> _open(Stop stop) async {
    await Navigator.push(context,
        MaterialPageRoute(builder: (_) => StopScreen(stop: stop)));
    if (_tab == _Tab.saved) _reloadSaved();
  }

  @override
  Widget build(BuildContext context) {
    final near = _near;
    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: Stack(children: [
        Positioned.fill(
          child: AppMap(
            controller: _map,
            attribution: false,
            fit: const [_thane],
            markers: [
              if (near != null) ...[
                for (final (i, s) in near.stops.indexed)
                  _stopMarker(context, s, label: i < 6),
                _meMarker(near.me),
              ],
            ],
          ),
        ),
        Positioned(
          top: MediaQuery.paddingOf(context).top + 8,
          right: gutter,
          child: Text('© OpenStreetMap contributors',
              style: TextStyle(
                  fontSize: 10,
                  color: Theme.of(context).colorScheme.onSurface)),
        ),
        Positioned.fill(
          child: StopSheet(
            key: _sheet,
            header: _header(context),
            body: (full) => _body(context, full),
            above: RoundButton(
              icon: Icons.location_searching_rounded,
              tooltip: 'Center on my location',
              onPressed: () {
                final me = _near?.me;
                if (me != null) _map.move(me, 16);
                _locate();
              },
            ),
          ),
        ),
      ]),
      bottomNavigationBar: _NavBar(tab: _tab, onTab: _go),
    );
  }

  Widget _header(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    if (_searching) {
      return Row(children: [
        Expanded(
          child: SizedBox(
            height: 44,
            child: TextField(
              controller: _search,
              autofocus: true,
              textInputAction: TextInputAction.search,
              onChanged: _typed,
              style: TextStyle(fontSize: 16, color: colors.onSurface),
              decoration: InputDecoration(
                hintText: 'Stop or bus number',
                filled: true,
                fillColor: colors.surfaceContainerHighest,
                contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                border: const OutlineInputBorder(
                    borderSide: BorderSide.none,
                    borderRadius: BorderRadius.all(Radius.circular(12))),
              ),
            ),
          ),
        ),
        TextButton(
          // No side padding of its own, so it ends on the gutter.
          style: TextButton.styleFrom(
              padding: const EdgeInsets.only(left: 12),
              minimumSize: const Size(0, 44),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap),
          onPressed: () {
            _stopSearch();
            _sheet.currentState?.snapTo(Detent.peek);
          },
          child: const Text('Cancel',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
        ),
      ]);
    }
    return Row(children: [
      Expanded(
        child: Text(
            switch (_tab) {
              _Tab.map => 'Nearby stops',
              _Tab.routes => 'Routes',
              _Tab.saved => 'Saved stops',
            },
            style: heading(20, colors.onSurface)),
      ),
      ValueListenableBuilder(
        valueListenable: themeMode,
        builder: (context, mode, _) => _HeaderButton(
          tooltip: 'Theme: ${mode.name}',
          icon: switch (mode) {
            ThemeMode.system => Icons.brightness_auto_outlined,
            ThemeMode.light => Icons.light_mode_outlined,
            ThemeMode.dark => Icons.dark_mode_outlined,
          },
          onTap: nextThemeMode,
        ),
      ),
      const SizedBox(width: 12),
      _HeaderButton(
          tooltip: 'Search stop or bus number',
          icon: Icons.search_rounded,
          onTap: _startSearch),
    ]);
  }

  Widget _body(BuildContext context, bool full) {
    final colors = Theme.of(context).colorScheme;
    final rows = <Widget>[];
    Widget note(String text) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 20),
          child: Text(text,
              style: TextStyle(color: colors.onSurfaceVariant)),
        );
    Widget stop(Stop s) =>
        StopRow(s, key: ValueKey(Saved.keyOf(s)), onTap: () => _open(s));

    if (_searching) {
      final number =
          _query.length <= 10 && _query.contains(RegExp(r'\d'));
      if (number) {
        rows.add(RouteRow(_query.toUpperCase(),
            key: ValueKey('r${_query.toUpperCase()}')));
      }
      if (_query.length < 2) {
        rows.add(note('Type a stop name or a bus number.'));
      } else if (_searchError != null) {
        rows.add(note(_searchError!));
      } else if (_found == null) {
        rows.add(note('Searching…'));
      } else if (_found!.isEmpty) {
        rows.add(note('No stops found.'));
      } else {
        rows.addAll(_found!.map(stop));
      }
    } else if (_tab == _Tab.saved) {
      if (_saved.isEmpty) {
        rows.add(note('Open a stop and tap the star to keep it here.'));
      }
      rows.addAll(_saved.map(stop));
    } else {
      final near = _near;
      if (near == null) {
        rows.add(note(_error ?? 'Finding stops near you…'));
        if (_error != null) {
          rows.add(Align(
            alignment: Alignment.centerLeft,
            child: FilledButton(
                onPressed: _locate, child: const Text('Try again')),
          ));
        }
      } else if (_tab == _Tab.routes) {
        final routes = {for (final s in near.stops) ...s.routes}.toList()
          ..sort();
        rows.addAll([for (final r in routes) RouteRow(r, key: ValueKey('r$r'))]);
      } else {
        if (_error != null) rows.add(note(_error!));
        if (near.stops.isEmpty) rows.add(note('No stops found near you.'));
        rows.addAll(near.stops.map(stop));
      }
    }

    // A new list fades up 10 px.
    return TweenAnimationBuilder<double>(
      key: ValueKey('${_tab.name}$_searching'),
      tween: Tween(begin: 0, end: 1),
      duration: motion(context, 350),
      curve: ease,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
            offset: Offset(0, 10 * (1 - t)), child: child),
      ),
      child: RefreshIndicator(
        onRefresh: _locate,
        child: ListView.builder(
          // Until the sheet is full, a drag on the list moves the sheet.
          physics: full
              ? const AlwaysScrollableScrollPhysics()
              : const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(context).bottom + 16),
          itemCount: rows.length,
          itemBuilder: (context, i) => rows[i],
        ),
      ),
    );
  }

  Marker _meMarker(LatLng me) => Marker(
        point: me,
        width: 68,
        height: 68,
        child: DecoratedBox(
          decoration: BoxDecoration(
              shape: BoxShape.circle, color: _blue.withValues(alpha: 0.16)),
          child: Center(
            child: Container(
              width: 21,
              height: 21,
              decoration: BoxDecoration(
                  color: _blue,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 3)),
            ),
          ),
        ),
      );

  Marker _stopMarker(BuildContext context, Stop s, {required bool label}) {
    final colors = Theme.of(context).colorScheme;
    return Marker(
      point: s.point,
      width: 120,
      height: 66,
      child: GestureDetector(
        onTap: () => _open(s),
        child: Stack(alignment: Alignment.center, children: [
          Container(
            width: 29,
            height: 29,
            decoration: BoxDecoration(
                color: const Color(0xFF10201A),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 3)),
            child: const Icon(Icons.directions_bus_outlined,
                size: 15, color: Colors.white),
          ),
          if (label)
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: Text(s.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: colors.onSurface,
                      shadows: [
                        Shadow(color: colors.surface, blurRadius: 4),
                        Shadow(color: colors.surface, blurRadius: 4),
                      ])),
            ),
        ]),
      ),
    );
  }
}

class _HeaderButton extends StatelessWidget {
  const _HeaderButton(
      {required this.tooltip, required this.icon, required this.onTap});

  final String tooltip;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: Press(
        onTap: onTap,
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
              color: colors.surfaceContainerHighest, shape: BoxShape.circle),
          child: Icon(icon, size: 20, color: colors.onSurface),
        ),
      ),
    );
  }
}

/// Three tabs with a highlight that slides between them.
class _NavBar extends StatelessWidget {
  const _NavBar({required this.tab, required this.onTab});

  final _Tab tab;
  final ValueChanged<_Tab> onTab;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    const items = [
      (_Tab.map, Icons.map_outlined, 'Map'),
      (_Tab.routes, Icons.route_outlined, 'Routes'),
      (_Tab.saved, Icons.bookmark_border_rounded, 'Saved'),
    ];
    return DecoratedBox(
      decoration: BoxDecoration(
          color: colors.surface,
          border: Border(top: BorderSide(color: colors.outlineVariant))),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(gutter, 8, gutter, 8),
          child: SizedBox(
            height: 56,
            child: Stack(fit: StackFit.expand, children: [
              AnimatedAlign(
                duration: motion(context, 400),
                curve: ease,
                alignment: Alignment(tab.index - 1.0, 0),
                child: FractionallySizedBox(
                  widthFactor: 1 / 3,
                  heightFactor: 1,
                  child: DecoratedBox(
                      decoration: BoxDecoration(
                          color: colors.secondaryContainer,
                          borderRadius: BorderRadius.circular(18))),
                ),
              ),
              Row(children: [
                for (final (value, icon, text) in items)
                  Expanded(
                    child: Press(
                      onTap: () => onTab(value),
                      child: Semantics(
                        selected: value == tab,
                        child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(icon,
                                  size: 22,
                                  color: value == tab
                                      ? colors.primary
                                      : colors.onSurfaceVariant),
                              const SizedBox(height: 4),
                              Text(text,
                                  style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: value == tab
                                          ? colors.primary
                                          : colors.onSurfaceVariant)),
                            ]),
                      ),
                    ),
                  ),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}

/// The 72 px row every list in the design uses.
class _Line extends StatelessWidget {
  const _Line(
      {required this.title,
      required this.sub,
      required this.onTap,
      this.trailing});

  final String title;
  final String sub;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Press(
      onTap: onTap,
      child: Container(
        // Grows with large system text.
        constraints: const BoxConstraints(minHeight: 72),
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
            border: Border(top: BorderSide(color: colors.outlineVariant))),
        child: Row(children: [
          Expanded(
            child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: colors.onSurface)),
                  const SizedBox(height: 6),
                  Text(sub,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 12, color: colors.onSurfaceVariant)),
                ]),
          ),
          if (trailing != null) ...[const SizedBox(width: 16), trailing!],
        ]),
      ),
    );
  }
}

/// A stop with the time of its next bus, refreshed once a minute.
class StopRow extends StatefulWidget {
  const StopRow(this.stop, {super.key, required this.onTap});

  final Stop stop;
  final VoidCallback onTap;

  @override
  State<StopRow> createState() => _StopRowState();
}

class _StopRowState extends State<StopRow> {
  Bus? _bus;
  bool _asked = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(minutes: 1), (_) {
      final state = WidgetsBinding.instance.lifecycleState;
      if (state != null && state != AppLifecycleState.resumed) return;
      if (ModalRoute.of(context)?.isCurrent ?? true) _load();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      // Two requests at most, to stay well inside the rate limit.
      final buses = await nextBuses(widget.stop, maxRequests: 2);
      if (mounted) {
        setState(() {
          _bus = buses.isEmpty ? null : buses.first;
          _asked = true;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _bus = null;
          _asked = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.stop.metres.round();
    final routes = widget.stop.routes.toList()..sort();
    final distance = m >= 1000 ? '${(m / 1000).toStringAsFixed(1)} km' : '$m m';
    final bus = _bus;
    return _Line(
      title: widget.stop.name,
      sub: [
        if (m > 0) distance,
        if (m > 0) '${(m / 75).ceil()} min walk',
        if (routes.isNotEmpty) 'Buses ${routes.join(', ')}',
      ].join(' · '),
      onTap: widget.onTap,
      trailing: ArrivalTime(bus?.minutes,
          caption: bus != null
              ? 'Bus ${bus.route}'
              : (_asked ? 'No data' : ' ')),
    );
  }
}

/// A bus number with the two ends of its route.
class RouteRow extends StatefulWidget {
  const RouteRow(this.route, {super.key});

  final String route;

  @override
  State<RouteRow> createState() => _RouteRowState();
}

class _RouteRowState extends State<RouteRow> {
  String _ends = ' ';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await Api.route(widget.route);
      final ends = [
        for (final d
            in localDirections(objects(data['directions']), lastKnown))
          '${d['towards']}'
      ];
      if (mounted && ends.isNotEmpty) {
        setState(() => _ends = ends.length == 1
            ? 'To ${ends.first}'
            : '${ends[1]} – ${ends[0]}');
      }
    } catch (_) {
      // The row still opens the route.
    }
  }

  @override
  Widget build(BuildContext context) => _Line(
        title: 'Bus ${widget.route}',
        sub: _ends,
        onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) => RouteScreen(route: widget.route))),
      );
}
