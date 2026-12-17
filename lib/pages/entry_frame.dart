import 'package:flutter/material.dart';
import 'package:vc_ui/vc_ui.dart';

/// Girişdən əvvəlki səhifələrin ortaq çərçivəsi. Arxada öz 3D zavodumuzun kadrı: sol üçdə biri qaranlıqdır, forma orada durur.
class EntryFrame extends StatelessWidget {
  const EntryFrame({super.key, required this.title, required this.intro, required this.children, this.footer});
  final String title, intro;
  final List<Widget> children;
  final Widget? footer;

  static const _form = 440.0;

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Vc.canvas,
        body: Column(
          children: [
            const VcTitleBar(name: 'ValveControl'),
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  const Image(
                    image: AssetImage('assets/entry/plant.webp'),
                    fit: BoxFit.cover,
                    alignment: Alignment.centerRight,
                    filterQuality: FilterQuality.medium,
                    excludeFromSemantics: true,
                    gaplessPlayback: true,
                  ),
                  // Kadr necə kəsilsə də, formanın altı həmişə tünd qalır.
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: SizedBox(
                      width: _form + 260,
                      height: double.infinity,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(colors: [Color(0xF20E1213), Color(0xE60E1213), Color(0x8C0E1213), Color(0x2E0E1213), Color(0x000E1213)], stops: [0, .52, .74, .9, 1]),
                        ),
                      ),
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: SizedBox(
                      width: _form,
                      child: Column(
                        children: [
                          Expanded(
                            child: Center(
                              child: SingleChildScrollView(
                                padding: const EdgeInsets.symmetric(horizontal: 48, vertical: 32),
                                child: AutofillGroup(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.stretch,
                                    children: [
                                      Text(title, style: VcType.title.copyWith(fontSize: 28)),
                                      const SizedBox(height: 8),
                                      Text(intro, style: VcType.body),
                                      const SizedBox(height: 28),
                                      ...children,
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                          if (footer != null) Padding(padding: const EdgeInsets.fromLTRB(48, 0, 48, 24), child: footer),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
}
