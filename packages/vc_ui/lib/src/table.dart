import 'package:flutter/material.dart';
import 'icons.dart';
import 'layout.dart';
import 'tokens.dart';

class VcColumn<T> {
  const VcColumn(this.title, this.cell, {this.flex = 0, this.width = 120, this.sortKey, this.alignRight = false});
  final String title;
  final Widget Function(T row) cell;

  /// 0 = fixed [width].
  final int flex;
  final double width;
  final Comparable<Object?> Function(T row)? sortKey;
  final bool alignRight;
}

/// Dense read-first table: sticky header, sortable columns, whole-row target, keyboard reachable rows.
class VcTable<T> extends StatefulWidget {
  const VcTable({super.key, required this.columns, required this.rows, this.onTap, this.isSelected, this.rowKey, this.initialSort, this.initialDescending = false, this.accent, this.footer, this.controller, this.minWidth = 0, this.rowHeight = Vc.row});
  final List<VcColumn<T>> columns;
  final List<T> rows;
  final void Function(T row)? onTap;
  final bool Function(T row)? isSelected;
  final Object Function(T row)? rowKey;
  final int? initialSort;
  final bool initialDescending;
  final Color? Function(T row)? accent;
  final Widget? footer;
  final ScrollController? controller;
  final double minWidth, rowHeight;
  @override
  State<VcTable<T>> createState() => _VcTableState<T>();
}

class _VcTableState<T> extends State<VcTable<T>> {
  late int? _sort = widget.initialSort;
  late bool _desc = widget.initialDescending;

  Widget _cells(List<Widget> cells) => Row(
        children: [
          for (final (i, c) in widget.columns.indexed)
            if (c.flex > 0)
              Expanded(flex: c.flex, child: Padding(padding: const EdgeInsets.only(right: 16), child: Align(alignment: c.alignRight ? Alignment.centerRight : Alignment.centerLeft, child: cells[i])))
            else
              SizedBox(width: c.width, child: Padding(padding: const EdgeInsets.only(right: 16), child: Align(alignment: c.alignRight ? Alignment.centerRight : Alignment.centerLeft, child: cells[i]))),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final key = _sort == null ? null : widget.columns[_sort!].sortKey;
    var rows = widget.rows;
    if (key != null) {
      rows = [...rows]..sort((a, b) {
          final r = Comparable.compare(key(a), key(b));
          return _desc ? -r : r;
        });
    }
    final table = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: const BoxDecoration(color: Vc.surface1, border: Border(bottom: BorderSide(color: Vc.hairline))),
          child: _cells([for (final (i, c) in widget.columns.indexed) _header(i, c)]),
        ),
        Expanded(
          child: ListView.builder(
            controller: widget.controller,
            itemExtent: widget.footer == null ? widget.rowHeight : null,
            itemCount: rows.length + (widget.footer == null ? 0 : 1),
            itemBuilder: (context, i) {
              if (i == rows.length) return widget.footer!;
              final r = rows[i];
              return VcRow(
                key: ValueKey(widget.rowKey?.call(r) ?? i),
                height: widget.rowHeight,
                selected: widget.isSelected?.call(r) ?? false,
                accent: widget.accent?.call(r),
                onTap: widget.onTap == null ? null : () => widget.onTap!(r),
                child: _cells([for (final c in widget.columns) DefaultTextStyle(style: VcType.small, maxLines: 1, overflow: TextOverflow.ellipsis, child: c.cell(r))]),
              );
            },
          ),
        ),
      ],
    );
    return LayoutBuilder(
      builder: (context, box) => box.maxWidth >= widget.minWidth ? table : SingleChildScrollView(scrollDirection: Axis.horizontal, child: SizedBox(width: widget.minWidth, height: box.maxHeight, child: table)),
    );
  }

  Widget _header(int i, VcColumn<T> c) {
    final on = _sort == i;
    final text = Text(c.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: VcType.meta.on(on ? Vc.text : Vc.text3));
    if (c.sortKey == null) return text;
    return Semantics(
      button: true,
      label: '${c.title} üzrə sırala',
      child: InkWell(
        hoverColor: Colors.transparent,
        onTap: () => setState(() {
          _desc = on && !_desc;
          _sort = i;
        }),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(child: text),
            if (on) Padding(padding: const EdgeInsets.only(left: 4), child: Icon(_desc ? VcIcons.down : VcIcons.up, size: 13, color: Vc.brass)),
          ],
        ),
      ),
    );
  }
}
