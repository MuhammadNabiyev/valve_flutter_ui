/// Which S7-1500 modules the configured addresses need, and what is wired to every channel.
library;

import 'dart:math';

import 'field_model.dart';

enum ModuleKind { di, dq, ai, aq }

class Channel {
  /// 'I2.3', 'Q0.1', 'IW256', 'QW256'
  final String address;

  /// byte * 8 + bit for digital, byte offset for analog.
  final int raw;

  /// Empty when nothing is wired here.
  final String tag;
  final String signal;
  final FieldDevice? device;
  const Channel(this.address, this.raw, [this.tag = '', this.signal = '', this.device]);
  bool get used => signal.isNotEmpty;
}

class RackModule {
  final ModuleKind kind;
  final int slot;
  final String name;
  final String orderNumber;
  final List<Channel> channels;
  const RackModule(this.kind, this.slot, this.name, this.orderNumber, this.channels);
}

String digitalAddress(String area, int a) => a == kNotWired ? '-' : '$area${a >> 3}.${a & 7}';
String analogAddress(String area, int a) => a == kNotWired ? '-' : '${area}W$a';

List<RackModule> buildRack(FieldModel field, int eStopAddr) {
  final di = <int, Channel>{}, dq = <int, Channel>{}, ai = <int, Channel>{}, aq = <int, Channel>{};
  void d(Map<int, Channel> m, String area, int a, String signal, FieldDevice? dev, [String? tag]) {
    if (a != kNotWired) m[a] = Channel(digitalAddress(area, a), a, tag ?? dev!.tag, signal, dev);
  }

  void an(Map<int, Channel> m, String area, int a, String signal, FieldDevice dev) {
    if (a != kNotWired) m[a] = Channel(analogAddress(area, a), a, dev.tag, signal, dev);
  }

  d(di, 'I', eStopAddr, 'Qəza stopu normaldır', null, 'QƏZA STOPU');
  for (final v in field.valves) {
    d(di, 'I', v.cfg['DiOpen']!, 'tam açıq', v);
    d(di, 'I', v.cfg['DiClosed']!, 'tam bağlı', v);
    d(di, 'I', v.cfg['DiHealthy']!, 'mühərrik saz', v);
    d(di, 'I', v.cfg['DiRemote']!, 'uzaqdan rejim', v);
    d(dq, 'Q', v.cfg['DoOpen']!, 'aç', v);
    d(dq, 'Q', v.cfg['DoClose']!, 'bağla', v);
    an(ai, 'I', v.cfg['AiPosition']!, 'mövqe', v);
  }
  for (final p in field.pumps) {
    d(di, 'I', p.cfg['DiRunning']!, 'işləyir', p);
    d(di, 'I', p.cfg['DiHealthy']!, 'mühərrik saz', p);
    d(di, 'I', p.cfg['DiRemote']!, 'uzaqdan rejim', p);
    d(dq, 'Q', p.cfg['DoRun']!, 'işə sal', p);
    an(aq, 'Q', p.cfg['AqSpeed']!, 'sürət tapşırığı', p);
    an(ai, 'I', p.cfg['AiSpeed']!, 'sürət', p);
  }
  for (final s in field.sensors) {
    an(ai, 'I', s.cfg['AiValue']!, 'ölçü', s);
  }

  final out = <RackModule>[];
  var slot = 2;
  void digital(ModuleKind k, Map<int, Channel> m, String area, String name, String order) {
    final blocks = m.isEmpty ? 1 : m.keys.reduce(max) ~/ 32 + 1;
    for (var b = 0; b < blocks; b++) {
      out.add(RackModule(k, slot++, name, order, [
        for (var c = b * 32; c < b * 32 + 32; c++) m[c] ?? Channel(digitalAddress(area, c), c),
      ]));
    }
  }

  void analog(ModuleKind k, Map<int, Channel> m, String area, String name, String order, int size) {
    if (m.isEmpty) return;
    final bytes = size * 2;
    final first = 256, last = m.keys.reduce(max);
    for (var b = first; b <= last; b += bytes) {
      out.add(RackModule(k, slot++, name, order, [
        for (var c = b; c < b + bytes; c += 2) m[c] ?? Channel(analogAddress(area, c), c),
      ]));
    }
  }

  digital(ModuleKind.di, di, 'I', 'DI 32x24VDC', '6ES7 521-1BL00');
  digital(ModuleKind.dq, dq, 'Q', 'DQ 32x24VDC/0.5A', '6ES7 522-1BL01');
  analog(ModuleKind.ai, ai, 'I', 'AI 8xU/I', '6ES7 531-7NF10', 8);
  analog(ModuleKind.aq, aq, 'Q', 'AQ 4xU/I', '6ES7 532-5HD00', 4);
  return out;
}
