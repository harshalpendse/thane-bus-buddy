import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoActivityIndicator;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import 'press.dart';
import 'theme.dart';

/// Loading, error, pull-to-refresh and optional auto refresh for one request.
class Loader<T> extends StatefulWidget {
  const Loader(
      {super.key,
      required this.load,
      required this.builder,
      this.every,
      this.bannerTop = 0});

  final double bannerTop;

  final Future<T> Function() load;
  final Widget Function(BuildContext, T, Future<void> Function()) builder;
  final Duration? every;

  @override
  State<Loader<T>> createState() => _LoaderState<T>();
}

class _LoaderState<T> extends State<Loader<T>> {
  T? _data;
  String? _error;
  bool _busy = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _refresh();
    final every = widget.every;
    if (every != null) {
      _timer = Timer.periodic(every, (_) {
        // Skip while another screen is on top, to stay within the rate limit.
        // Also skip while the app is in the background.
        final state = WidgetsBinding.instance.lifecycleState;
        if (state != null && state != AppLifecycleState.resumed) return;
        if (ModalRoute.of(context)?.isCurrent ?? true) _refresh();
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (_busy) return;
    _busy = true;
    try {
      final data = await widget.load();
      if (mounted) {
        setState(() {
          _data = data;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = '$e'.replaceFirst('Exception: ', ''));
      }
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final error = _error;
    if (data == null) {
      if (error == null) {
        return const Center(child: CupertinoActivityIndicator(radius: 14));
      }
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.cloud_off, size: 48),
            const SizedBox(height: 12),
            Text(error, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton(onPressed: _refresh, child: const Text('Try again')),
          ]),
        ),
      );
    }
    return Column(children: [
      if (error != null)
        Padding(
          padding: EdgeInsets.only(top: widget.bannerTop),
          child: MaterialBanner(content: Text(error), actions: [
            TextButton(onPressed: _refresh, child: const Text('Retry')),
          ]),
        ),
      Expanded(child: widget.builder(context, data, _refresh)),
    ]);
  }
}

/// Softens the standard map colours so stops and panels stand out.
Widget _mutedTiles(BuildContext context, Widget tile, TileImage image) =>
    ColorFiltered(
      colorFilter: const ColorFilter.matrix(<double>[
        0.64, 0.32, 0.04, 0, 6, //
        0.11, 0.85, 0.04, 0, 6,
        0.11, 0.32, 0.57, 0, 6,
        0, 0, 0, 1, 0,
      ]),
      child: tile,
    );

class AppMap extends StatelessWidget {
  const AppMap(
      {super.key,
      required this.fit,
      this.markers = const [],
      this.line = const [],
      this.controller,
      this.padding = const EdgeInsets.all(36),
      this.attribution = true});

  final List<LatLng> fit;
  final List<Marker> markers;
  final List<LatLng> line;
  final MapController? controller;
  final EdgeInsets padding;
  final bool attribution;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return FlutterMap(
      mapController: controller,
      options: MapOptions(
        initialCenter: fit.first,
        initialZoom: 16,
        initialCameraFit: fit.length < 2
            ? null
            : CameraFit.coordinates(
                coordinates: fit,
                padding: padding,
                maxZoom: 17),
        interactionOptions: const InteractionOptions(
            flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
      ),
      children: [
        TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'io.github.harshalpendse.thanebusbuddy',
          tileBuilder: dark ? darkModeTileBuilder : _mutedTiles,
        ),
        if (line.length > 1)
          PolylineLayer(polylines: [
            Polyline(
                points: line,
                strokeWidth: 4,
                color: Theme.of(context).colorScheme.primary),
          ]),
        MarkerLayer(markers: markers),
        if (attribution)
          const SimpleAttributionWidget(
            source: Text('OpenStreetMap contributors')),
      ],
    );
  }
}

Marker pin(LatLng point, IconData icon, Color color,
        {double size = 34, VoidCallback? onTap}) =>
    Marker(
      point: point,
      width: size,
      height: size,
      child: GestureDetector(
        onTap: onTap,
        child: CircleAvatar(
          backgroundColor: color,
          child: Icon(icon, color: Colors.white, size: size * 0.6),
        ),
      ),
    );

/// Route number chip.
class RouteBadge extends StatelessWidget {
  const RouteBadge(this.route, {super.key});

  final String route;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
          color: colors.secondaryContainer,
          borderRadius: BorderRadius.circular(8)),
      child: Text(route, style: heading(14, colors.primary)),
    );
  }
}

/// A list row divided from the one above, as in the design.
class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.onTap});

  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Press(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 72),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
              border: Border(
                  top: BorderSide(
                      color: Theme.of(context).colorScheme.outlineVariant))),
          child: child,
        ),
      ),
    );
  }
}
