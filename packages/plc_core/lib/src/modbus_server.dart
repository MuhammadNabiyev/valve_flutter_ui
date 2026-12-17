/// Modbus TCP server over the PLC's holding registers (FC03, FC06, FC16).
library;

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

class ModbusEvent {
  final DateTime at;
  final String client;

  /// 'read', 'write', 'connect', 'disconnect', 'error'
  final String kind;
  final int function;
  final int address;
  final List<int> values;
  final int count;
  ModbusEvent(this.client, this.kind, {this.function = 0, this.address = 0, this.count = 0, this.values = const []})
      : at = DateTime.now();
}

class ModbusServer {
  final int size;
  final int Function(int address) read;
  final void Function(int address, int value) write;
  final void Function(ModbusEvent e) onEvent;

  ServerSocket? _server;
  final Set<Socket> _clients = {};
  int requests = 0;

  ModbusServer({required this.size, required this.read, required this.write, required this.onEvent});

  int get clientCount => _clients.length;
  bool get isListening => _server != null;
  int get port => _server?.port ?? 0;

  Future<void> start(int port, {Object? address}) async {
    final s = await ServerSocket.bind(address ?? InternetAddress.anyIPv4, port);
    _server = s;
    s.listen(_accept, onError: (_) {});
  }

  Future<void> stop() async {
    final s = _server;
    _server = null;
    for (final c in _clients.toList()) {
      c.destroy();
    }
    _clients.clear();
    await s?.close();
  }

  void _accept(Socket c) {
    c.setOption(SocketOption.tcpNoDelay, true);
    final name = '${c.remoteAddress.address}:${c.remotePort}';
    _clients.add(c);
    onEvent(ModbusEvent(name, 'connect'));
    var buffer = Uint8List(0);
    void gone() {
      if (_clients.remove(c)) onEvent(ModbusEvent(name, 'disconnect'));
      c.destroy();
    }

    c.listen((chunk) {
      buffer = buffer.isEmpty ? chunk : Uint8List.fromList([...buffer, ...chunk]);
      while (buffer.length >= 8) {
        final h = ByteData.sublistView(buffer);
        final length = h.getUint16(4);
        // A frame that is not Modbus cannot be resynchronised, so the connection is dropped.
        if (h.getUint16(2) != 0 || length < 2 || length > 254) return gone();
        if (buffer.length < 6 + length) return;
        final pdu = Uint8List.sublistView(buffer, 7, 6 + length);
        final reply = _handle(name, pdu);
        final out = Uint8List(7 + reply.length);
        ByteData.sublistView(out)
          ..setUint16(0, h.getUint16(0))
          ..setUint16(4, reply.length + 1)
          ..setUint8(6, buffer[6]);
        out.setAll(7, reply);
        buffer = Uint8List.fromList(Uint8List.sublistView(buffer, 6 + length));
        try {
          c.add(out);
        } catch (_) {
          return gone();
        }
      }
    }, onDone: gone, onError: (_) => gone(), cancelOnError: true);
  }

  Uint8List _error(String client, int fn, int code, int address) {
    onEvent(ModbusEvent(client, 'error', function: fn, address: address, count: code));
    return Uint8List.fromList([fn | 0x80, code]);
  }

  Uint8List _handle(String client, Uint8List pdu) {
    requests++;
    final fn = pdu[0];
    final d = ByteData.sublistView(pdu);
    switch (fn) {
      case 3 when pdu.length >= 5:
        final a = d.getUint16(1), n = d.getUint16(3);
        if (n < 1 || n > 125) return _error(client, fn, 3, a);
        if (a + n > size) return _error(client, fn, 2, a);
        final out = Uint8List(2 + n * 2);
        final b = ByteData.sublistView(out);
        out[0] = fn;
        out[1] = n * 2;
        for (var i = 0; i < n; i++) {
          b.setUint16(2 + i * 2, read(a + i) & 0xFFFF);
        }
        onEvent(ModbusEvent(client, 'read', function: fn, address: a, count: n));
        return out;
      case 6 when pdu.length >= 5:
        final a = d.getUint16(1), v = d.getUint16(3);
        if (a >= size) return _error(client, fn, 2, a);
        write(a, v);
        onEvent(ModbusEvent(client, 'write', function: fn, address: a, count: 1, values: [v]));
        return Uint8List.fromList(Uint8List.sublistView(pdu, 0, 5));
      case 16 when pdu.length >= 6:
        final a = d.getUint16(1), n = d.getUint16(3);
        if (n < 1 || n > 123 || pdu.length < 6 + n * 2) return _error(client, fn, 3, a);
        if (a + n > size) return _error(client, fn, 2, a);
        final values = [for (var i = 0; i < n; i++) d.getUint16(6 + i * 2)];
        // Written in one go between two scans, so the program never sees half a command.
        for (var i = 0; i < n; i++) {
          write(a + i, values[i]);
        }
        onEvent(ModbusEvent(client, 'write', function: fn, address: a, count: n, values: values));
        return Uint8List.fromList(Uint8List.sublistView(pdu, 0, 5));
      default:
        return _error(client, fn, 1, 0);
    }
  }
}
