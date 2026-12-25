# Thane Bus Buddy

Find your nearest Thane bus stop, see the next buses, and check routes on a map.

## Features

- Nearby stops with distance, walking time and the next bus.
- Arrivals for the next 90 minutes, marked live or scheduled, with delays and AC buses. Filter by bus number.
- Route view with each direction, stops, first and last bus, and live bus positions on the map.
- Search by stop name or bus number, and save the stops you use.
- Light, dark and system themes.
- Stops and routes are cached, so a saved copy shows if the network fails.
- No ads, no analytics and no Google Play Services.

## Data and APIs

- **Bus stops, departures, routes and live buses:** the unofficial reclaim.city Transit API
  (`https://api.reclaim.city/transit/v1/`).
- **Map tiles:** OpenStreetMap (`https://tile.openstreetmap.org`), © OpenStreetMap contributors.

**We do not own or run these backends. The app only uses their APIs.** Timings and routes
can be wrong, delayed or unavailable.

Thane Bus Buddy is an independent app. It is not affiliated with or endorsed by Thane
Municipal Transport (TMT), reclaim.city or OpenStreetMap.

## Privacy

Your location is sent to the reclaim.city API to find nearby stops. Loading the map requests
tiles for the area on screen from OpenStreetMap.

## License

GPL-3.0. See `LICENSE`.

## Build

On Windows, run `build.bat`. It creates `TmtNearby-flutter.apk`.
To install it on a phone with USB debugging on, run `run-on-phone.bat`.
