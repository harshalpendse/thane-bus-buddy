import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import 'api.dart';
import 'led.dart';
import 'models.dart';
import 'press.dart';
import 'reach.dart';
import 'theme.dart';
import 'widgets.dart';

void openStop(BuildContext context, Stop stop) => Navigator.push(
    context, MaterialPageRoute(builder: (_) => StopScreen(stop: stop)));

class StopScreen extends StatefulWidget {
  const StopScreen({super.key, required this.stop});

  final Stop stop;

  @override
  State<StopScreen> createState() => _StopScreenState();
}

class _StopScreenState extends State<StopScreen> {
  bool _saved = false;
  String? _only;

  @override
  void initState() {
    super.initState();
    Saved.contains(widget.stop).then((v) {
      if (mounted) setState(() => _saved = v);
    });
  }

  @override
  Widget build(BuildContext context) {
    final stop = widget.stop;
    return Scaffold(
      appBar: AppBar(
          automaticallyImplyLeading: false, title: Text(stop.name)),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(gutter, 0, gutter, 12),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: SizedBox(
              height: 170,
              child: AppMap(fit: [
                stop.point
              ], markers: [
                pin(stop.point, Icons.directions_bus_outlined,
                    const Color(0xFF10201A)),
              ]),
            ),
          ),
        ),
        Expanded(
          child: Loader<List<Bus>>(
            load: () => nextBuses(stop),
            every: const Duration(seconds: 30),
            builder: _list,
          ),
        ),
        ReachBar(
          action: RoundButton(
            tooltip: _saved ? 'Remove from saved' : 'Save stop',
            icon: _saved ? Icons.star_rounded : Icons.star_border_rounded,
            onPressed: () async {
              final added = await Saved.toggle(stop);
              if (mounted) setState(() => _saved = added);
            },
          ),
        ),
      ]),
    );
  }

  Widget _list(
      BuildContext context, List<Bus> all, Future<void> Function() refresh) {
    final routes = all.map((b) => b.route).toSet().toList()..sort();
    final only = routes.contains(_only) ? _only : null;
    final buses = [
      for (final b in all)
        if (only == null || b.route == only) b
    ];
    return RefreshIndicator(
      onRefresh: refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          if (routes.length > 1)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: gutter, vertical: 4),
              child: Row(children: [
                for (final r in routes)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: FilterChip(
                      label: Text(r),
                      selected: r == only,
                      onSelected: (on) => setState(() => _only = on ? r : null),
                    ),
                  ),
              ]),
            ),
          if (buses.isEmpty)
            const ListTile(title: Text('No buses in the next 90 minutes.')),
          for (final b in buses) _tile(context, b),
        ],
      ),
    );
  }

  Widget _tile(BuildContext context, Bus b) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final green = theme.brightness == Brightness.dark
        ? Colors.greenAccent
        : Colors.green.shade700;
    final status = b.live ? green : colors.onSurfaceVariant;
    final detail = [
      b.live ? 'Live' : 'Scheduled',
      b.at,
      if (b.delay > 0) '${b.delay} min late',
      if (b.ac) 'AC',
    ].join(' • ');
    return Panel(
      onTap: () => Navigator.push(context,
          MaterialPageRoute(builder: (_) => RouteScreen(route: b.route, near: widget.stop.point))),
      child: Row(children: [
        SizedBox(
            width: 56,
            child: Align(
                alignment: Alignment.centerLeft, child: RouteBadge(b.route))),
        const SizedBox(width: 8),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(b.towards,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall),
            const SizedBox(height: 4),
            Row(children: [
              Icon(b.live ? Icons.sensors : Icons.schedule,
                  size: 14, color: status),
              const SizedBox(width: 4),
              Expanded(
                  child: Text(detail,
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: status))),
            ]),
          ]),
        ),
        const SizedBox(width: 8),
        ArrivalTime(b.minutes),
      ]),
    );
  }
}

typedef RouteData = ({
  List<Map<String, dynamic>> directions,
  List<Map<String, dynamic>> buses
});

class RouteScreen extends StatefulWidget {
  const RouteScreen({super.key, required this.route, this.near});

  final String route;

  /// Which operator's route is meant, when two share a number.
  final LatLng? near;

  @override
  State<RouteScreen> createState() => _RouteScreenState();
}

class _RouteScreenState extends State<RouteScreen> {
  int _direction = 0;

  Future<RouteData> _load() async {
    final data = await Api.route(widget.route);
    var buses = <Map<String, dynamic>>[];
    try {
      buses = objects((await liveBuses(widget.route))['buses']);
    } catch (_) {
      // The route is still useful without live positions.
    }
    final directions = localDirections(
        objects(data['directions']), widget.near ?? lastKnown);
    // Live positions include the other operator's buses; drop those.
    const distance = Distance();
    final path = [
      for (final d in directions)
        for (final s in objects(d['stops']))
          if (pointOf(s) case final LatLng p) p
    ];
    buses = [
      for (final b in buses)
        if (pointOf(b) case final LatLng p)
          if (path.any((s) => distance(s, p) < 2000)) b
    ];
    return (directions: directions, buses: buses);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          automaticallyImplyLeading: false,
          title: Text('Route ${widget.route}')),
      body: Column(children: [
        Expanded(
          child: Loader<RouteData>(
            load: _load,
            every: const Duration(seconds: 20),
            builder: _body,
          ),
        ),
        const ReachBar(),
      ]),
    );
  }

  Widget _body(
      BuildContext context, RouteData data, Future<void> Function() refresh) {
    if (data.directions.isEmpty) {
      return const Center(child: Text('No route details found.'));
    }
    final index = _direction < data.directions.length ? _direction : 0;
    final direction = data.directions[index];
    final raw = objects(direction['stops']);
    final line = [for (final s in raw) pointOf(s)].whereType<LatLng>().toList();
    final colors = Theme.of(context).colorScheme;
    // Map, direction chips, times and stops all share one left and right edge.
    return ListView(children: [
      if (line.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(gutter, 0, gutter, 12),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: SizedBox(
              height: 220,
              child: AppMap(
                key: ValueKey(index),
                fit: line,
                line: line,
                markers: [
                  for (final p in line)
                    Marker(
                      point: p,
                      width: 9,
                      height: 9,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                            border:
                                Border.all(color: colors.primary, width: 2)),
                      ),
                    ),
                  for (final b in data.buses)
                    if (pointOf(b) case final LatLng p)
                      pin(p, Icons.directions_bus, const Color(0xFF10201A)),
                ],
              ),
            ),
          ),
        ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: gutter),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 8, children: [
            for (var i = 0; i < data.directions.length; i++)
              ChoiceChip(
                label: Text('To ${data.directions[i]['towards']}'),
                selected: i == index,
                onSelected: (_) => setState(() => _direction = i),
              ),
          ]),
          const SizedBox(height: 8),
          Text(
              'First ${direction['first']} · Last ${direction['last']} · '
              '${data.buses.length} live',
              style:
                  TextStyle(fontSize: 12, color: colors.onSurfaceVariant)),
          const SizedBox(height: 12),
          for (final s in raw)
            Press(
              onTap: () {
                final stops = groupStops([s]);
                if (stops.isNotEmpty) openStop(context, stops.first);
              },
              child: Container(
                constraints: const BoxConstraints(minHeight: 48),
                decoration: BoxDecoration(
                    border: Border(
                        top: BorderSide(color: colors.outlineVariant))),
                child: Row(children: [
                  Icon(Icons.circle, size: 10, color: colors.primary),
                  const SizedBox(width: 16),
                  Expanded(child: Text('${s['name']}')),
                  const SizedBox(width: 12),
                  Text('+${s['min_from_start']} min',
                      style: TextStyle(color: colors.onSurfaceVariant)),
                ]),
              ),
            ),
        ]),
      ),
    ]);
  }
}
