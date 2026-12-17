import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:vc_ui/vc_ui.dart';
import '../core/api.dart';
import '../core/format.dart';
import '../core/hub.dart';
import '../core/models.dart';

/// Kim, nə vaxt, nə edib. Yalnız admin görür, heç kim silə bilmir.
class EventsPage extends StatefulWidget {
  const EventsPage({super.key});
  @override
  State<EventsPage> createState() => _EventsPageState();
}

class _EventsPageState extends State<EventsPage> {
  static const _kinds = {'': 'Hamısı', 'command': 'Əmrlər', 'plant': 'Plan', 'plc': 'PLC', 'user': 'İstifadəçilər', 'auth': 'Giriş'};
  final _scroll = ScrollController();
  String _kind = '', _q = '';
  List<Event>? _events;
  bool _more = true, _loading = false;
  ApiException? _error;
  Timer? _debounce;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 400 && _more && !_loading) _load();
    });
    _load(fresh: true);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load({bool fresh = false}) async {
    final n = ++_request;
    _loading = true;
    try {
      final j = await context.read<Hub>().api.get('/events', {'category': _kind, 'q': _q, if (!fresh && _events != null && _events!.isNotEmpty) 'before': _events!.last.id});
      if (!mounted || n != _request) return;
      final got = [for (final e in j['events'] as List) Event.fromJson(e as Json)];
      setState(() {
        _events = fresh ? got : [...?_events, ...got];
        _more = got.length == 100;
        _error = null;
      });
    } on ApiException catch (e) {
      if (mounted && n == _request) setState(() => _error = e);
    } finally {
      if (n == _request) _loading = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final hub = context.watch<Hub>();
    final events = _events;
    return Column(
      children: [
        VcToolbar(children: [
          Text('Jurnal', style: VcType.section),
          const SizedBox(width: 20),
          Flexible(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: VcSegmented<String>(
                value: _kind,
                onChanged: (v) {
                  setState(() {
                    _kind = v;
                    _events = null;
                  });
                  _load(fresh: true);
                },
                segments: [for (final k in _kinds.entries) VcSegment(k.key, k.value)],
              ),
            ),
          ),
          const SizedBox(width: 16),
          SizedBox(
            width: 220,
            child: VcField(
              hint: 'Ad və ya mətn axtar',
              icon: VcIcons.search,
              onChanged: (v) {
                _debounce?.cancel();
                _debounce = Timer(const Duration(milliseconds: 300), () {
                  _q = v.trim();
                  _load(fresh: true);
                });
              },
            ),
          ),
          const SizedBox(width: 8),
          VcIconButton(VcIcons.refresh, tooltip: 'Yenilə', onPressed: () => _load(fresh: true)),
        ]),
        Expanded(
          child: _error != null && events == null
              ? VcEmpty(title: 'Jurnal yüklənmədi', text: _error!.message, action: VcButton('Yenidən cəhd et', icon: VcIcons.refresh, onPressed: () => _load(fresh: true)))
              : events == null
                  ? const VcSkeleton(rows: 14)
                  : events.isEmpty
                      ? VcEmpty(title: 'Heç nə tapılmadı', text: _q.isEmpty ? 'Bu bölmədə hələ qeyd yoxdur.' : '"$_q" üzrə qeyd yoxdur.')
                      : VcTable<Event>(
                          controller: _scroll,
                          rows: events,
                          rowKey: (e) => e.id,
                          columns: [
                            VcColumn('Vaxt', width: 170, (e) => Text(Fmt.stamp(e.at, seconds: true))),
                            VcColumn('Kim', width: 150, (e) => Text(e.username == 'system' ? 'Server' : e.username, style: VcType.label)),
                            VcColumn('Nə edib', flex: 1, (e) => Tooltip(message: e.description, child: Text(e.description, maxLines: 1, overflow: TextOverflow.ellipsis))),
                            VcColumn('Zavod', width: 220, (e) => Text(e.plantId == null ? '—' : hub.plant(e.plantId!)?.name ?? 'Silinib', maxLines: 1, overflow: TextOverflow.ellipsis)),
                            VcColumn('Kompüter', width: 130, (e) => Text(e.ip ?? '—', style: VcType.mono.on(Vc.text3))),
                          ],
                        ),
        ),
      ],
    );
  }
}
