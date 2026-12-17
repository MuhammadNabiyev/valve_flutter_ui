import 'package:vector_tile_renderer/vector_tile_renderer.dart';

/// Tünd xəritə üslubu (Shortbread 1.0 sxemi). Yollar və binalar planı udmasın deyə sakitdir.
final Theme plantMapTheme = ThemeReader().read({
  'version': 8,
  'name': 'ValveControl graphite',
  'sources': {
    'map': {'type': 'vector', 'maxzoom': 14},
  },
  'layers': [
    {
      'id': 'background',
      'type': 'background',
      'paint': {'background-color': '#12181a'},
    },
    _fill('ocean', 'ocean', '#0f2229'),
    _fill('land-green', 'land', '#152019', kinds: ['forest', 'wood', 'national_park', 'nature_reserve', 'scrub', 'heath', 'park', 'garden', 'grass', 'orchard', 'vineyard', 'cemetery']),
    _fill('land-farm', 'land', '#161c19', kinds: ['farmland', 'farmyard', 'meadow', 'allotments']),
    _fill('land-built', 'land', '#171d1f', kinds: ['residential', 'commercial', 'retail', 'garages', 'landfill', 'sand', 'bare_rock']),
    _fill('land-industry', 'land', '#1c2324', kinds: ['industrial', 'railway', 'quarry', 'brownfield']),
    _fill('sites', 'sites', '#1c2324', minzoom: 12),
    _fill('water', 'water_polygons', '#12303a'),
    _line('rivers', 'water_lines', '#17414e', [[6, .4], [12, 1.2], [18, 4]]),
    _fill('street-areas', 'street_polygons', '#232b2d', minzoom: 13),
    {
      'id': 'buildings',
      'type': 'fill',
      'source': 'map',
      'source-layer': 'buildings',
      'minzoom': 14,
      'paint': {'fill-color': '#20292b', 'fill-outline-color': '#303b3e'},
    },
    _line('paths', 'streets', '#2b3537', [[14, .6], [18, 2], [21, 4]], kinds: ['footway', 'path', 'steps', 'cycleway', 'track', 'bridleway'], minzoom: 15),
    _line('rail', 'streets', '#465457', [[10, .5], [15, 1.4], [19, 3]], kinds: ['rail', 'narrow_gauge', 'light_rail', 'subway', 'tram'], minzoom: 10),
    _line('service', 'streets', '#2d383b', [[13, .7], [16, 3], [20, 12]], kinds: ['service', 'pedestrian', 'living_street', 'busway'], minzoom: 13),
    _line('local', 'streets', '#313d40', [[12, .7], [15, 3.5], [18, 11], [21, 34]], kinds: ['residential', 'unclassified'], minzoom: 12),
    _line('middle', 'streets', '#394649', [[10, .7], [14, 3.2], [18, 14], [21, 42]], kinds: ['tertiary', 'secondary'], minzoom: 9),
    _line('main', 'streets', '#465457', [[6, .6], [10, 1.6], [14, 4.5], [18, 18], [21, 52]], kinds: ['primary', 'trunk', 'motorway']),
    _line('borders', 'boundaries', '#56666a', [[3, .6], [10, 1.6]], dash: [4, 3]),
    _label('street-names', 'street_labels', '#8f9c9d', [[13, 11], [18, 13]], minzoom: 14, line: true),
    _label('river-names', 'water_lines_labels', '#5c93a3', [[12, 11], [18, 13]], minzoom: 13, line: true),
    _label('water-names', 'water_polygons_labels', '#5c93a3', [[12, 12], [18, 14]], minzoom: 12),
    _label('building-names', 'buildings', '#94a2a3', [[16, 11], [20, 12]], minzoom: 17),
    _label('suburbs', 'place_labels', '#94a2a3', [[12, 11], [16, 13]], kinds: ['suburb', 'quarter', 'neighbourhood'], minzoom: 12),
    _label('villages', 'place_labels', '#a9b5b5', [[10, 11], [15, 14]], kinds: ['village', 'hamlet'], minzoom: 11),
    _label('towns', 'place_labels', '#c3cccb', [[8, 12], [14, 17]], kinds: ['town'], minzoom: 8),
    _label('cities', 'place_labels', '#dfe5e2', [[4, 12], [12, 21]], kinds: ['city', 'capital', 'state_capital']),
  ],
});

Map<String, Object?> _layer(String id, String type, String layer, {List<String>? kinds, int? minzoom}) => {
      'id': id,
      'type': type,
      'source': 'map',
      'source-layer': layer,
      'minzoom': ?minzoom,
      if (kinds != null) 'filter': ['in', 'kind', ...kinds],
    };

Map<String, Object?> _fill(String id, String layer, String color, {List<String>? kinds, int? minzoom}) => {
      ..._layer(id, 'fill', layer, kinds: kinds, minzoom: minzoom),
      'paint': {'fill-color': color},
    };

Map<String, Object?> _line(String id, String layer, String color, List<List<num>> width, {List<String>? kinds, int? minzoom, List<num>? dash}) => {
      ..._layer(id, 'line', layer, kinds: kinds, minzoom: minzoom),
      'layout': {'line-cap': 'round', 'line-join': 'round'},
      'paint': {
        'line-color': color,
        'line-width': {'base': 1.4, 'stops': width},
        'line-dasharray': ?dash,
      },
    };

Map<String, Object?> _label(String id, String layer, String color, List<List<num>> size, {List<String>? kinds, int? minzoom, bool line = false}) => {
      ..._layer(id, 'symbol', layer, kinds: kinds, minzoom: minzoom),
      'layout': {
        'text-field': '{name}',
        'text-font': ['packages/axin/Archivo'],
        'text-size': {'stops': size},
        'text-max-width': 8,
        if (line) 'symbol-placement': 'line',
      },
      'paint': {'text-color': color, 'text-halo-color': '#12181a', 'text-halo-width': 1.4},
    };
