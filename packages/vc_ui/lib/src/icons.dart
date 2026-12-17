import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// One icon set for the whole product: Lucide, 1.5 px stroke.
abstract final class VcIcons {
  static const plants = LucideIcons.factory300;
  static const plan = LucideIcons.workflow300;
  static const solid = LucideIcons.box300;
  static const map = LucideIcons.map300;
  static const pin = LucideIcons.mapPin300;
  static const list = LucideIcons.list300;
  static const alarm = LucideIcons.bell300;
  static const history = LucideIcons.chartLine300;
  static const journal = LucideIcons.scrollText300;
  static const users = LucideIcons.users300;
  static const user = LucideIcons.user300;
  static const settings = LucideIcons.settings300;
  static const plc = LucideIcons.cpu300;
  static const signOut = LucideIcons.logOut300;

  static const add = LucideIcons.plus300;
  static const edit = LucideIcons.pencil300;
  static const delete = LucideIcons.trash2300;
  static const copy = LucideIcons.copy300;
  static const rotate = LucideIcons.rotateCw300;
  static const undo = LucideIcons.undo2300;
  static const redo = LucideIcons.redo2300;
  static const search = LucideIcons.search300;
  static const close = LucideIcons.x300;
  static const check = LucideIcons.check300;
  static const more = LucideIcons.ellipsis300;
  static const down = LucideIcons.chevronDown300;
  static const up = LucideIcons.chevronUp300;
  static const left = LucideIcons.chevronLeft300;
  static const right = LucideIcons.chevronRight300;
  static const back = LucideIcons.arrowLeft300;
  static const refresh = LucideIcons.refreshCw300;
  static const export = LucideIcons.download300;
  static const send = LucideIcons.upload300;
  static const save = LucideIcons.save300;
  static const eye = LucideIcons.eye300;
  static const eyeOff = LucideIcons.eyeOff300;
  static const key = LucideIcons.keyRound300;
  static const sidebar = LucideIcons.panelLeft300;
  static const network = LucideIcons.network300;

  static const fit = LucideIcons.maximize300;
  static const zoomIn = LucideIcons.zoomIn300;
  static const zoomOut = LucideIcons.zoomOut300;
  static const area = LucideIcons.squareDashedMousePointer300;
  static const polygon = LucideIcons.pentagon300;
  static const pointer = LucideIcons.mousePointer2300;
  static const rectangle = LucideIcons.rectangleHorizontal300;

  static const open = LucideIcons.lockOpen300;
  static const play = LucideIcons.play300;
  static const stop = LucideIcons.octagonX300;
  static const halt = LucideIcons.square300;
  static const reset = LucideIcons.rotateCcw300;
  static const target = LucideIcons.target300;
  static const hand = LucideIcons.hand300;
  static const lock = LucideIcons.lock300;
  static const warning = LucideIcons.triangleAlert300;
  static const fault = LucideIcons.octagonAlert300;
  static const offline = LucideIcons.unplug300;
  static const online = LucideIcons.plugZap300;
  static const info = LucideIcons.info300;
  static const code = LucideIcons.code300;
  static const layers = LucideIcons.layers300;

  static const windowMinimize = LucideIcons.minus300;
  static const windowMaximize = LucideIcons.square300;
  static const windowRestore = LucideIcons.copy300;
}

class VcIcon extends StatelessWidget {
  const VcIcon(this.icon, {super.key, this.size = 18, this.color});
  final IconData icon;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => Icon(icon, size: size, color: color);
}
