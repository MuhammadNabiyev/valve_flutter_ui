part of 'ax_diagram.dart';

mixin _AxInteraction {
  AxController get controller;
  AxViewport get camera;
  bool get external;
  AxScene get scene;
  _RepaintSignal get overlay;
  void tapNode(AxNode node, bool doubleTap);
  void tapEmpty(Offset plan);
  void hoverNode(AxNode? node);
  void focus();
  AxNode? hovered;
  (AxNode, AxPort)? connection, targetPort;
  Offset? pointer, startScreen, startPlan;
  AxViewport? startCamera, panZoomStart;
  Offset panZoomPoint = Offset.zero;
  AxNode? pressedNode;
  (AxPipeGeometry, int)? pressedEdge;
  AxDocument? dragBase;
  bool dragging = false, panning = false, marqueeDrag = false, space = false;
  Rect? marquee;
  List<(Offset, Offset)> guides = [];
  List<Offset> boundary = [];
  int? boundaryIndex;
  bool boundaryClose = false;
  String? lastTapId;
  DateTime? lastTapTime;
  final Map<int, Offset> touches = {};
  double pinchDistance = 0;
  Offset pinchCenter = Offset.zero;
  AxViewport? pinchCamera;
  bool get multi =>
      HardwareKeyboard.instance.isShiftPressed ||
      HardwareKeyboard.instance.isControlPressed ||
      HardwareKeyboard.instance.isMetaPressed;
  Offset snap(Offset p) =>
      Offset((p.dx / 20).round() * 20, (p.dy / 20).round() * 20);
  void hover(PointerHoverEvent e) {
    pointer = camera.toPlan(e.localPosition);
    final n = scene.nodeAt(pointer!);
    if (n?.id != hovered?.id) {
      hovered = n;
      hoverNode(n);
    }
    overlay.emit();
  }

  void down(PointerDownEvent e) {
    focus();
    touches[e.pointer] = e.localPosition;
    if (touches.length == 2 && !external) {
      controller.cancelGesture();
      final points = touches.values.toList();
      pinchDistance = (points[0] - points[1]).distance;
      pinchCenter = (points[0] + points[1]) / 2;
      pinchCamera = camera;
      return;
    }
    startScreen = e.localPosition;
    startPlan = camera.toPlan(e.localPosition);
    pointer = startPlan;
    startCamera = camera;
    dragging = false;
    dragBase = controller.document;
    panning = !external && ((e.buttons & kMiddleMouseButton) != 0 || space);
    if (panning) return;
    if (controller.mode == AxMode.boundary) {
      _boundaryDown(startPlan!);
      return;
    }
    connection = controller.mode == AxMode.edit
        ? scene.portAt(startPlan!, camera.scale)
        : null;
    if (connection != null) {
      targetPort = null;
      overlay.emit();
      return;
    }
    pressedNode = scene.nodeAt(startPlan!);
    pressedEdge =
        pressedNode == null ? scene.edgeAt(startPlan!, camera.scale) : null;
    final id = pressedNode?.id ?? pressedEdge?.$1.edge.id;
    if (id != null) {
      if (multi) {
        controller.select(controller.selection.contains(id)
            ? controller.selection.where((v) => v != id).toList()
            : [...controller.selection, id]);
      } else if (!controller.selection.contains(id)) {
        controller.select([id]);
      }
    } else {
      marqueeDrag = controller.mode == AxMode.edit &&
          HardwareKeyboard.instance.isShiftPressed;
      if (!multi) controller.clearSelection();
      panning = !external && !marqueeDrag;
    }
    overlay.emit();
  }

  void move(PointerMoveEvent e) {
    touches[e.pointer] = e.localPosition;
    if (touches.length >= 2 && pinchCamera != null && !external) {
      final points = touches.values.take(2).toList(), initial = pinchCamera!;
      final scale = (initial.scale *
              (points[0] - points[1]).distance /
              math.max(1, pinchDistance))
          .clamp(.08, 8.0);
      controller.setViewport(AxViewport(
          scale: scale,
          offset: (points[0] + points[1]) / 2 -
              initial.toPlan(pinchCenter) * scale));
      return;
    }
    if (startScreen == null) return;
    pointer = camera.toPlan(e.localPosition);
    if ((e.localPosition - startScreen!).distance > 3) dragging = true;
    if (controller.mode == AxMode.boundary && !panning) {
      if (dragging) boundaryClose = false;
      if (boundaryIndex != null && dragging) {
        boundary[boundaryIndex!] = snap(pointer!);
      }
      overlay.emit();
      return;
    }
    if (connection != null) {
      targetPort = scene.portAt(pointer!, camera.scale);
      overlay.emit();
      return;
    }
    if (panning && !external) {
      controller.setViewport(startCamera!.copyWith(
          offset: startCamera!.offset + e.localPosition - startScreen!));
      return;
    }
    if (marqueeDrag) {
      marquee = Rect.fromPoints(startPlan!, pointer!);
      overlay.emit();
      return;
    }
    if (controller.mode != AxMode.edit || !dragging) return;
    if (pressedNode != null && controller.selection.contains(pressedNode!.id)) {
      var delta = snap(pressedNode!.position + pointer! - startPlan!) -
          pressedNode!.position;
      guides = [];
      final moved = pressedNode!.position + delta;
      for (final n in dragBase!.nodes.where((n) =>
          !controller.selection.contains(n.id) && n.kind != AxKind.zone)) {
        if ((moved.dx - n.position.dx).abs() < 6 / camera.scale) {
          delta = Offset(n.position.dx - pressedNode!.position.dx, delta.dy);
          guides.add((
            Offset(n.position.dx, math.min(n.position.dy, moved.dy) - 30),
            Offset(n.position.dx, math.max(n.position.dy, moved.dy) + 30)
          ));
        }
        if ((moved.dy - n.position.dy).abs() < 6 / camera.scale) {
          delta = Offset(delta.dx, n.position.dy - pressedNode!.position.dy);
          guides.add((
            Offset(math.min(n.position.dx, moved.dx) - 30, n.position.dy),
            Offset(math.max(n.position.dx, moved.dx) + 30, n.position.dy)
          ));
        }
      }
      controller.preview(controller.movedDocument(dragBase!, delta));
    } else if (pressedEdge != null) {
      _reroute();
    }
    overlay.emit();
  }

  void _reroute() {
    final (pipe, i) = pressedEdge!;
    final points = pipe.points.toList();
    if (points.length < 2) return;
    final a = points[i - 1], b = points[i], horizontal = a.dy == b.dy;
    final shift = snap(pointer! - startPlan!);
    final delta = horizontal ? Offset(0, shift.dy) : Offset(shift.dx, 0);
    final moved = <Offset>[
      ...points.take(i - 1),
      a + delta,
      b + delta,
      ...points.skip(i + 1)
    ];
    if (i == 1) moved.insert(0, points.first);
    if (i == points.length - 1) moved.add(points.last);
    final edge =
        pipe.edge.copyWith(waypoints: moved.sublist(1, moved.length - 1));
    controller.preview(dragBase!.copyWith(edges: [
      for (final old in dragBase!.edges) old.id == edge.id ? edge : old
    ]));
  }

  void up(PointerUpEvent e) {
    touches.remove(e.pointer);
    if (pinchCamera != null) {
      if (touches.isEmpty) {
        pinchCamera = null;
        _reset();
      }
      return;
    }
    if (startPlan == null) return;
    final p = camera.toPlan(e.localPosition);
    if (connection != null) {
      _connect(p);
    } else if (controller.mode == AxMode.boundary) {
      if (boundaryClose && !dragging) _commitBoundary();
    } else if (marquee != null) {
      controller.select({
        ...controller.selection,
        ...controller.document.nodes
            .where((n) => marquee!.overlaps(n.bounds))
            .map((n) => n.id)
      });
    } else if (!dragging) {
      if (pressedNode != null) {
        final now = DateTime.now(),
            doubleTap = lastTapId == pressedNode!.id &&
                lastTapTime != null &&
                now.difference(lastTapTime!).inMilliseconds < 350;
        tapNode(pressedNode!, doubleTap);
        lastTapId = pressedNode!.id;
        lastTapTime = now;
      } else if (pressedEdge == null) {
        tapEmpty(p);
      }
    }
    controller.endGesture();
    _reset();
  }

  void _connect(Offset p) {
    final (from, fp) = connection!;
    final target = scene.portAt(p, camera.scale);
    if (target != null && !(target.$1.id == from.id && target.$2.id == fp.id)) {
      controller.addEdge(AxEdge(
          id: controller.newId(),
          fromId: from.id,
          fromPort: fp.id,
          toId: target.$1.id,
          toPort: target.$2.id));
      return;
    }
    final hit = scene.edgeAt(p, camera.scale);
    if (hit == null) return;
    final (pipe, i) = hit;
    final a = pipe.points[i - 1], b = pipe.points[i], horizontal = a.dy == b.dy;
    final at = horizontal
        ? Offset(p.dx.clamp(math.min(a.dx, b.dx), math.max(a.dx, b.dx)), a.dy)
        : Offset(a.dx, p.dy.clamp(math.min(a.dy, b.dy), math.max(a.dy, b.dy)));
    final junction =
        AxNode(id: controller.newId(), kind: AxKind.junction, position: at);
    final before = horizontal
        ? b.dx > a.dx
            ? 'l'
            : 'r'
        : b.dy > a.dy
            ? 't'
            : 'b';
    final after = horizontal
        ? before == 'l'
            ? 'r'
            : 'l'
        : before == 't'
            ? 'b'
            : 't';
    final edge1 = pipe.edge.copyWith(
        toId: junction.id,
        toPort: before,
        waypoints: [...pipe.points.take(i).skip(1)]);
    final edge2 = pipe.edge.copyWith(
        id: controller.newId(),
        fromId: junction.id,
        fromPort: after,
        waypoints: [...pipe.points.skip(i).take(pipe.points.length - i - 1)]);
    final branch = AxEdge(
        id: controller.newId(),
        fromId: from.id,
        fromPort: fp.id,
        toId: junction.id,
        toPort: horizontal
            ? (from.position.dy < at.dy ? 't' : 'b')
            : (from.position.dx < at.dx ? 'l' : 'r'),
        medium: pipe.edge.medium);
    controller.replaceDocument(controller.document.copyWith(nodes: [
      ...controller.document.nodes,
      junction
    ], edges: [
      for (final e in controller.document.edges)
        if (e.id != pipe.edge.id) e,
      edge1,
      edge2,
      branch
    ]));
    controller.select([junction.id]);
  }

  void _boundaryDown(Offset p) {
    final tolerance = 10 / camera.scale;
    if (boundary.length >= 3 &&
        (boundary.first - p).distance < tolerance &&
        boundaryIndex != 0) {
      boundaryIndex = 0;
      boundaryClose = true;
      return;
    }
    for (var i = 0; i < boundary.length; i++) {
      if ((boundary[i] - p).distance < tolerance) {
        boundaryIndex = i;
        overlay.emit();
        return;
      }
    }
    if (boundary.length > 2) {
      for (var i = 0; i < boundary.length; i++) {
        final mid = (boundary[i] + boundary[(i + 1) % boundary.length]) / 2;
        if ((mid - p).distance < tolerance) {
          boundary.insert(i + 1, mid);
          boundaryIndex = i + 1;
          overlay.emit();
          return;
        }
      }
    }
    boundary.add(snap(p));
    boundaryIndex = boundary.length - 1;
    overlay.emit();
  }

  void _commitBoundary() {
    if (boundary.length >= 3) {
      controller.setBoundary(boundary);
      controller.mode = AxMode.edit;
    }
  }

  void _reset() {
    startScreen = null;
    startPlan = null;
    pressedNode = null;
    pressedEdge = null;
    dragBase = null;
    connection = null;
    targetPort = null;
    dragging = false;
    panning = false;
    marqueeDrag = false;
    marquee = null;
    boundaryClose = false;
    guides = [];
    overlay.emit();
  }

  void cancel() {
    controller.cancelGesture();
    touches.clear();
    pinchCamera = null;
    _reset();
  }

  KeyEventResult keyEvent(FocusNode node, KeyEvent event) {
    if (event.logicalKey == LogicalKeyboardKey.space) {
      space = event is! KeyUpEvent;
      return KeyEventResult.handled;
    }
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey,
        ctrl = HardwareKeyboard.instance.isControlPressed ||
            HardwareKeyboard.instance.isMetaPressed,
        shift = HardwareKeyboard.instance.isShiftPressed;
    if (key == LogicalKeyboardKey.escape) {
      cancel();
      if (controller.mode == AxMode.boundary) {
        boundary = controller.document.boundary.toList();
        boundaryIndex = null;
        overlay.emit();
      } else {
        controller.clearSelection();
      }
      return KeyEventResult.handled;
    }
    if (controller.mode == AxMode.boundary) {
      if (key == LogicalKeyboardKey.enter) {
        _commitBoundary();
        return KeyEventResult.handled;
      }
      if ((key == LogicalKeyboardKey.delete ||
              key == LogicalKeyboardKey.backspace) &&
          boundaryIndex != null) {
        boundary.removeAt(boundaryIndex!);
        boundaryIndex = null;
        overlay.emit();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    if (controller.mode != AxMode.edit) return KeyEventResult.ignored;
    if (key == LogicalKeyboardKey.delete ||
        key == LogicalKeyboardKey.backspace) {
      controller.removeSelection();
    } else if (ctrl && key == LogicalKeyboardKey.keyZ) {
      if (shift) {
        controller.redo();
      } else {
        controller.undo();
      }
    } else if (ctrl && key == LogicalKeyboardKey.keyY) {
      controller.redo();
    } else if (ctrl && key == LogicalKeyboardKey.keyD) {
      controller.duplicateSelection();
    } else if (ctrl && key == LogicalKeyboardKey.keyA) {
      controller.select([
        ...controller.document.nodes.map((n) => n.id),
        ...controller.document.edges.map((e) => e.id)
      ]);
    } else if (ctrl && key == LogicalKeyboardKey.keyC) {
      controller.copySelection();
    } else if (ctrl && key == LogicalKeyboardKey.keyV) {
      controller.pasteSelection();
    } else if (key == LogicalKeyboardKey.keyR) {
      controller.rotateSelection();
    } else {
      final step = shift ? 5.0 : 20.0;
      final delta = {
        LogicalKeyboardKey.arrowLeft: Offset(-step, 0),
        LogicalKeyboardKey.arrowRight: Offset(step, 0),
        LogicalKeyboardKey.arrowUp: Offset(0, -step),
        LogicalKeyboardKey.arrowDown: Offset(0, step)
      }[key];
      if (delta == null) return KeyEventResult.ignored;
      controller.nudgeSelection(delta);
    }
    return KeyEventResult.handled;
  }
}
