import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/widgets.dart';
import 'ax_live.dart';
import 'ax_model.dart';

enum AxMode { view, edit, boundary }

@immutable
class AxViewport {
  final double scale;
  final Offset offset;
  const AxViewport({this.scale = 1, this.offset = Offset.zero})
      : assert(scale > 0);
  Offset toScreen(Offset plan) => plan * scale + offset;
  Offset toPlan(Offset screen) => (screen - offset) / scale;
  AxViewport copyWith({double? scale, Offset? offset}) =>
      AxViewport(scale: scale ?? this.scale, offset: offset ?? this.offset);
  @override
  bool operator ==(Object other) =>
      other is AxViewport && scale == other.scale && offset == other.offset;
  @override
  int get hashCode => Object.hash(scale, offset);
}

class AxController extends ChangeNotifier {
  AxController(
      {AxDocument document = const AxDocument(), AxMode mode = AxMode.view})
      : _document = document.copyWith(),
        _saved = document.copyWith(),
        _mode = mode;
  AxDocument _document, _saved;
  AxMode _mode;
  final _selection = <String>{};
  final _live = <String, AxLive>{};
  final _undo = <AxDocument>[], _redo = <AxDocument>[];
  AxDocument? _gesture;
  AxDocument? _clipboard;
  AxViewport _viewport = const AxViewport();
  Size _viewSize = const Size(800, 600);
  Timer? _camera;
  final _random = math.Random();
  String Function()? idFactory;

  /// Live-only notifications. Neither selection nor document listeners fire.
  final ChangeNotifier liveChanges = ChangeNotifier();
  Map<String, AxLive> get live => Map.unmodifiable(_live);
  AxDocument get document => _document;
  AxMode get mode => _mode;
  set mode(AxMode value) {
    if (_mode == value) return;
    cancelGesture();
    _mode = value;
    notifyListeners();
  }

  Set<String> get selection => Set.unmodifiable(_selection);
  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;
  bool get isDirty => _document != _saved;
  AxViewport get viewport => _viewport;
  Size get viewSize => _viewSize;
  String newId() {
    final used = {
      ..._document.nodes.map((n) => n.id),
      ..._document.edges.map((e) => e.id)
    };
    for (var attempt = 0; attempt < 100; attempt++) {
      final id = idFactory?.call() ??
          List.generate(
              12,
              (_) => '0123456789abcdefghijklmnopqrstuvwxyz'[
                  _random.nextInt(36)]).join();
      if (!used.contains(id)) return id;
    }
    throw StateError('idFactory must return unique IDs');
  }

  void load(AxDocument doc) {
    _camera?.cancel();
    _document = doc.copyWith();
    _saved = _document;
    _undo.clear();
    _redo.clear();
    _selection.clear();
    _gesture = null;
    notifyListeners();
  }

  void select(Iterable<String> ids) {
    final known = {
      ..._document.nodes.map((n) => n.id),
      ..._document.edges.map((e) => e.id)
    };
    _selection
      ..clear()
      ..addAll(ids.where(known.contains));
    notifyListeners();
  }

  void clearSelection() => select(const []);
  void setLive(Map<String, AxLive> all) {
    _live
      ..clear()
      ..addAll(all);
    liveChanges.notifyListeners();
  }

  void patchLive(Map<String, AxLive> changed) {
    _live.addAll(changed);
    liveChanges.notifyListeners();
  }

  AxLive? liveOf(String id) => _live[id];
  void _apply(AxDocument next) {
    if (next == _document) return;
    _undo.add(_document);
    if (_undo.length > 200) _undo.removeAt(0);
    _redo.clear();
    _document = next.copyWith();
    _cleanSelection();
    notifyListeners();
  }

  void replaceDocument(AxDocument next) => _apply(next);
  void _cleanSelection() => _selection.removeWhere((id) =>
      !_document.nodes.any((n) => n.id == id) &&
      !_document.edges.any((e) => e.id == id));
  void addNode(AxNode n) {
    if (_document.node(n.id) != null) {
      throw ArgumentError('Duplicate node ${n.id}');
    }
    _apply(_document.copyWith(nodes: [..._document.nodes, n]));
  }

  void updateNode(AxNode n) => _apply(_document.copyWith(
      nodes: [for (final old in _document.nodes) old.id == n.id ? n : old]));
  void addEdge(AxEdge e) {
    if (_document.edges.any((old) => old.id == e.id)) {
      throw ArgumentError('Duplicate edge ${e.id}');
    }
    if (_document.node(e.fromId)?.port(e.fromPort) == null ||
        _document.node(e.toId)?.port(e.toPort) == null) {
      throw ArgumentError('Invalid edge ports');
    }
    _apply(_document.copyWith(edges: [..._document.edges, e]));
  }

  void updateEdge(AxEdge e) => _apply(_document.copyWith(
      edges: [for (final old in _document.edges) old.id == e.id ? e : old]));
  void removeSelection() => _apply(_document.copyWith(
      nodes: _document.nodes.where((n) => !_selection.contains(n.id)).toList(),
      edges: _document.edges
          .where((e) =>
              !_selection.contains(e.id) &&
              !_selection.contains(e.fromId) &&
              !_selection.contains(e.toId))
          .toList()));
  void duplicateSelection() {
    copySelection();
    pasteSelection();
  }

  void copySelection() {
    final nodes =
        _document.nodes.where((n) => _selection.contains(n.id)).toList();
    final ids = nodes.map((n) => n.id).toSet();
    _clipboard = AxDocument(
        nodes: nodes,
        edges: _document.edges
            .where((e) => ids.contains(e.fromId) && ids.contains(e.toId))
            .toList());
  }

  void pasteSelection() {
    final clip = _clipboard;
    if (clip == null || clip.nodes.isEmpty) return;
    final ids = <String, String>{};
    final additions = <AxNode>[];
    // Add each to the working document before asking a custom factory again.
    final original = _document;
    for (final n in clip.nodes) {
      final id = newId();
      ids[n.id] = id;
      additions
          .add(n.copyWith(id: id, position: n.position + const Offset(20, 20)));
      _document =
          _document.copyWith(nodes: [..._document.nodes, additions.last]);
    }
    final edges = <AxEdge>[];
    for (final e in clip.edges) {
      final edge = e.copyWith(
          id: newId(),
          fromId: ids[e.fromId],
          toId: ids[e.toId],
          waypoints: e.waypoints.map((p) => p + const Offset(20, 20)).toList());
      edges.add(edge);
      _document = _document.copyWith(edges: [..._document.edges, edge]);
    }
    _document = original;
    _apply(original.copyWith(
        nodes: [...original.nodes, ...additions],
        edges: [...original.edges, ...edges]));
    select(ids.values);
    _clipboard = AxDocument(nodes: additions, edges: edges);
  }

  void rotateSelection() => _apply(_document.copyWith(nodes: [
        for (final n in _document.nodes)
          _selection.contains(n.id) ? n.copyWith(turns: n.turns + 1) : n
      ]));
  void nudgeSelection(Offset delta) => _apply(movedDocument(_document, delta));
  AxDocument movedDocument(AxDocument base, Offset delta) =>
      base.copyWith(nodes: [
        for (final n in base.nodes)
          _selection.contains(n.id)
              ? n.copyWith(position: n.position + delta)
              : n
      ], edges: [
        for (final e in base.edges)
          _selection.contains(e.fromId) && _selection.contains(e.toId)
              ? e.copyWith(
                  waypoints: e.waypoints.map((p) => p + delta).toList())
              : e
      ]);
  void setBoundary(List<Offset> polygon) =>
      _apply(_document.copyWith(boundary: polygon));

  /// Gesture previews are repaintable but become exactly one undo entry.
  void beginGesture() {
    _gesture ??= _document;
  }

  void preview(AxDocument next) {
    beginGesture();
    _document = next.copyWith();
    notifyListeners();
  }

  void endGesture() {
    final start = _gesture;
    _gesture = null;
    if (start != null && start != _document) {
      _undo.add(start);
      _redo.clear();
      notifyListeners();
    }
  }

  void cancelGesture() {
    final start = _gesture;
    _gesture = null;
    if (start != null) {
      _document = start;
      notifyListeners();
    }
  }

  void undo() {
    cancelGesture();
    if (!canUndo) return;
    _redo.add(_document);
    _document = _undo.removeLast();
    _cleanSelection();
    notifyListeners();
  }

  void redo() {
    cancelGesture();
    if (!canRedo) return;
    _undo.add(_document);
    _document = _redo.removeLast();
    _cleanSelection();
    notifyListeners();
  }

  void markSaved() {
    _saved = _document;
    notifyListeners();
  }

  /// The camera last produced by [fit]. While it is still in place the plan follows the window size.
  AxViewport? _fitted;
  EdgeInsets _fitPadding = EdgeInsets.zero;

  /// Returns true when the camera was refitted to the new size.
  bool attachSize(Size size) {
    if (size == _viewSize) return false;
    _viewSize = size;
    if (_fitted == null || _viewport != _fitted) return false;
    _viewport = _fitted = _fitTo(_fitPadding);
    return true;
  }

  void setViewport(AxViewport v) {
    _camera?.cancel();
    if (!v.scale.isFinite ||
        v.scale <= 0 ||
        !v.offset.dx.isFinite ||
        !v.offset.dy.isFinite) {
      return;
    }
    _viewport = v;
    notifyListeners();
  }

  void _moveCamera(AxViewport target, bool animate) {
    _camera?.cancel();
    if (!animate) {
      setViewport(target);
      return;
    }
    final start = _viewport, watch = Stopwatch()..start();
    _camera = Timer.periodic(const Duration(milliseconds: 16), (timer) {
      final t = (watch.elapsedMilliseconds / 160).clamp(0.0, 1.0),
          ease = 1 - math.pow(1 - t, 3).toDouble();
      _viewport = AxViewport(
          scale: start.scale + (target.scale - start.scale) * ease,
          offset: Offset.lerp(start.offset, target.offset, ease)!);
      notifyListeners();
      if (t >= 1) {
        _viewport = target;
        timer.cancel();
      }
    });
  }

  void fit(
      {EdgeInsets padding = const EdgeInsets.fromLTRB(40, 64, 40, 40),
      bool animate = true}) {
    _camera?.cancel();
    _fitPadding = padding;
    final target = _fitted = _fitTo(padding);
    _moveCamera(target, animate);
  }

  AxViewport _fitTo(EdgeInsets padding) {
    final b = _document.contentBounds.inflate(8);
    final s = math
        .min(
            (_viewSize.width - padding.horizontal).clamp(1, double.infinity) /
                math.max(1, b.width),
            (_viewSize.height - padding.vertical).clamp(1, double.infinity) /
                math.max(1, b.height))
        .clamp(.08, 4.0);
    final center = Offset(
        padding.left + (_viewSize.width - padding.horizontal) / 2,
        padding.top + (_viewSize.height - padding.vertical) / 2);
    return AxViewport(scale: s, offset: center - b.center * s);
  }

  void zoomBy(double factor, {Offset? focal}) {
    if (!factor.isFinite || factor <= 0) return;
    final f = focal ?? _viewSize.center(Offset.zero),
        plan = _viewport.toPlan(f),
        s = (_viewport.scale * factor).clamp(.08, 8.0);
    setViewport(AxViewport(scale: s, offset: f - plan * s));
  }

  void focusOn(String id, {double? scale}) {
    final n = _document.node(id);
    if (n == null) return;
    final s = (scale ?? _viewport.scale).clamp(.08, 8.0);
    _moveCamera(
        AxViewport(
            scale: s, offset: _viewSize.center(Offset.zero) - n.position * s),
        true);
  }

  @override
  void dispose() {
    _camera?.cancel();
    liveChanges.dispose();
    super.dispose();
  }
}
