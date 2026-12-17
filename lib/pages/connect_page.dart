import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:vc_ui/vc_ui.dart';
import '../core/api.dart';
import '../core/session.dart';
import 'entry_frame.dart';

/// İlk açılış: zavodun serveri. Şəbəkədə özü axtarır, tapmasa ünvan əl ilə yazılır.
class ConnectPage extends StatefulWidget {
  const ConnectPage({super.key});
  @override
  State<ConnectPage> createState() => _ConnectPageState();
}

class _ConnectPageState extends State<ConnectPage> {
  late final _url = TextEditingController(text: context.read<Session>().server.replaceFirst('http://', ''));
  final _found = <ServerInfo>[];
  StreamSubscription<ServerInfo>? _sub;
  Timer? _again;
  bool _searching = false;
  String? _busyUrl, _error;

  @override
  void initState() {
    super.initState();
    _search();
  }

  void _search() {
    _again?.cancel();
    _sub?.cancel();
    setState(() {
      _searching = true;
      _found.clear();
    });
    _sub = discoverServers().listen(
      (s) => setState(() => _found.add(s)),
      onDone: () {
        if (!mounted) return;
        setState(() => _searching = false);
        // Server operatorun kompüterindən sonra açıla bilər: tapılana qədər arada yenidən baxılır.
        if (_found.isEmpty) _again = Timer(const Duration(seconds: 4), _search);
      },
      onError: (_) => mounted ? setState(() => _searching = false) : null,
    );
  }

  @override
  void dispose() {
    _again?.cancel();
    _sub?.cancel();
    _url.dispose();
    super.dispose();
  }

  Future<void> _connect(String url) async {
    setState(() {
      _busyUrl = url;
      _error = null;
    });
    try {
      await context.read<Session>().connect(url);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busyUrl = null);
    }
  }

  @override
  Widget build(BuildContext context) => EntryFrame(
        title: 'Serveri seçin',
        intro: 'Bütün məlumat zavodun öz serverində qalır. Bu kompüter ona yerli şəbəkə ilə qoşulur.',
        children: [
          Row(
            children: [
              Expanded(child: Text('Şəbəkədə tapılan', style: VcType.small)),
              if (_searching)
                Row(children: [
                  const SizedBox.square(dimension: 12, child: CircularProgressIndicator(strokeWidth: 1.5)),
                  const SizedBox(width: 8),
                  Text('Axtarılır', style: VcType.meta),
                ])
              else
                VcButton('Yenidən axtar', icon: VcIcons.refresh, kind: VcButtonKind.quiet, height: 28, onPressed: _search),
            ],
          ),
          const SizedBox(height: 6),
          Container(
            constraints: const BoxConstraints(minHeight: 56),
            decoration: BoxDecoration(border: Border.all(color: Vc.hairline), borderRadius: Vc.radiusPanel),
            clipBehavior: Clip.antiAlias,
            child: _found.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(_searching ? 'Server cavabı gözlənilir…' : 'Server tapılmadı. Ünvanı aşağıda yazın.', style: VcType.small.on(Vc.text3)),
                  )
                : Column(
                    children: [
                      for (final (i, s) in _found.indexed)
                        VcRow(
                          height: 56,
                          rule: i < _found.length - 1,
                          onTap: _busyUrl == null ? () => _connect(s.url) : null,
                          child: Row(
                            children: [
                              const Icon(VcIcons.network, size: 18, color: Vc.open),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [Text(Uri.parse(s.url).host, style: VcType.label), Text('Versiya ${s.version}', style: VcType.meta)],
                                ),
                              ),
                              if (_busyUrl == s.url) const SizedBox.square(dimension: 14, child: CircularProgressIndicator(strokeWidth: 1.6)) else const Icon(VcIcons.right, size: 16, color: Vc.text3),
                            ],
                          ),
                        ),
                    ],
                  ),
          ),
          const SizedBox(height: 24),
          VcField(
            label: 'Və ya ünvanı yazın',
            controller: _url,
            mono: true,
            hint: '192.168.1.20:4000',
            error: _error,
            onSubmitted: _connect,
          ),
          const SizedBox(height: 16),
          VcButton.primary('Qoşul', expand: true, height: 38, busy: _busyUrl != null && _busyUrl == _url.text, onPressed: () => _connect(_url.text)),
        ],
      );
}
