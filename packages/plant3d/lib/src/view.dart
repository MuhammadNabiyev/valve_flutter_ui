import 'dart:async';
import 'package:axin/axin.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:webview_windows/webview_windows.dart';
import 'engine.dart';

/// Planın 3D görünüşü. Plan redaktorda çəkilən eyni sənəddir: boruların yolu, ölçülər və canlı vəziyyət buradan gedir.
class Plant3dView extends StatefulWidget {
  const Plant3dView({super.key, required this.controller, required this.placeholder, this.onOpen, this.insets = EdgeInsets.zero});

  /// Sxemlə ortaq idarəedici: sənəd, seçim və canlı vəziyyət.
  final AxController controller;

  /// Səhnə hazır olana qədər görünən.
  final Widget placeholder;
  final void Function(AxNode node)? onOpen;

  /// Səhnənin üstündə duran düymələrin tutduğu yer: plan onların altında qalmır.
  final EdgeInsets insets;

  @override
  State<Plant3dView> createState() => Plant3dViewState();
}

class Plant3dViewState extends State<Plant3dView> {
  final _engine = Plant3dEngine.instance;
  late final StreamSubscription<Map<String, dynamic>> _sub;
  AxDocument? _sentDocument;
  Map<String, AxLive> _sentLive = const {};
  bool _sentUnknown = true;
  Set<String> _sentSelection = const {};
  (double, bool, EdgeInsets)? _sentSetup;
  Timer? _liveTimer;
  bool _attached = false;

  AxController get _ax => widget.controller;

  @override
  void initState() {
    super.initState();
    _sub = _engine.messages.listen(_receive);
    _engine.addListener(_engineChanged);
    _ax.addListener(_push);
    // Səhnənin vəziyyəti dəyişəndə bu ağac yenidən qurulur, ona görə kadr bitəndən sonra başlayır.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_engine.start());
      _engineChanged();
    });
  }

  @override
  void didUpdateWidget(Plant3dView old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_push);
      widget.controller.addListener(_push);
      _sentDocument = null;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _push() : null);
  }

  @override
  void dispose() {
    _liveTimer?.cancel();
    unawaited(_sub.cancel());
    _engine
      ..removeListener(_engineChanged)
      ..send({'type': 'pause', 'on': true});
    _ax.removeListener(_push);
    super.dispose();
  }

  void _engineChanged() {
    if (!mounted) return;
    if (_engine.status == Plant3dStatus.ready && !_attached) {
      _attached = true;
      _engine.send({'type': 'pause', 'on': false});
      _push();
    } else if (_engine.status != Plant3dStatus.ready) {
      _attached = false;
      _sentDocument = null;
      _sentSetup = null;
      _sentSelection = const {};
    }
    setState(() {});
  }

  void _push() {
    if (!mounted || !_attached) return;
    final media = MediaQuery.of(context);
    final setup = (media.textScaler.scale(100) / 100, media.disableAnimations, widget.insets);
    if (setup != _sentSetup) {
      _sentSetup = setup;
      _engine
        ..send({'type': 'init', 'textScale': setup.$1, 'reducedMotion': setup.$2, 'quality': 'auto', 'lang': 'az'})
        ..send({'type': 'insets', 'left': setup.$3.left, 'top': setup.$3.top, 'right': setup.$3.right, 'bottom': setup.$3.bottom});
    }
    final doc = _ax.document;
    if (!identical(doc, _sentDocument)) {
      _sentDocument = doc;
      _sentLive = const {};
      _sentUnknown = false;
      _engine.send({
        'type': 'design',
        'nodes': [for (final n in doc.nodes) n.toJson()],
        'edges': [for (final e in doc.edges) {...e.toJson(), 'path': [for (final p in AxRouter.route(doc, e)) [p.dx, p.dy]]}],
        'boundary': [for (final p in doc.boundary) [p.dx, p.dy]],
      });
      _liveTimer?.cancel();
      _liveTimer = null;
      _sendLive();
    } else {
      // Server saniyədə 10 dəfə yeniləyə bilər: səhnəyə bir paketdə gedir.
      _liveTimer ??= Timer(const Duration(milliseconds: 80), () {
        _liveTimer = null;
        if (mounted && _attached) _sendLive();
      });
    }
    if (!setEquals(_ax.selection, _sentSelection)) _select(_ax.selection, focus: false);
  }

  void _select(Set<String> ids, {required bool focus}) {
    _sentSelection = ids;
    _engine.send({'type': 'select', 'id': ids.length == 1 ? ids.first : null, 'ids': ids.toList(), 'focus': focus});
  }

  void _sendLive() {
    final live = _ax.live;
    if (live.isEmpty) {
      if (!_sentUnknown) _engine.send({'type': 'live', 'live': null, 'devices': null});
      _sentUnknown = true;
      _sentLive = const {};
      return;
    }
    final changed = {for (final e in live.entries) if (_sentLive[e.key] != e.value) e.key: e.value.toJson()};
    if (changed.isEmpty && !_sentUnknown) return;
    _sentUnknown = false;
    _sentLive = Map.of(live);
    _engine.send({'type': 'live', 'devices': changed, 'flows': AxFlow.solve(_ax.document, live)});
  }

  void _receive(Map<String, dynamic> m) {
    if (!mounted) return;
    switch (m['type']) {
      case 'select':
        final id = m['id'] as String?;
        _sentSelection = {?id};
        id == null ? _ax.clearSelection() : _ax.select([id]);
      case 'open':
        final n = _ax.document.node('${m['id']}');
        if (n != null) widget.onOpen?.call(n);
    }
  }

  void focus(String id) => _select({id}, focus: true);
  void zoomBy(double factor) => _engine.send({'type': 'zoom', 'by': factor});
  void fit() => _engine.send({'type': 'fit'});
  void look(String preset) => _engine.send({'type': 'view', 'preset': preset});

  @override
  Widget build(BuildContext context) {
    final ready = _engine.status == Plant3dStatus.ready;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (ready) Webview(_engine.controller!),
        IgnorePointer(
          ignoring: ready,
          child: AnimatedOpacity(opacity: ready ? 0 : 1, duration: const Duration(milliseconds: 260), child: ColoredBox(color: const Color(0xFF0E1213), child: widget.placeholder)),
        ),
      ],
    );
  }
}
