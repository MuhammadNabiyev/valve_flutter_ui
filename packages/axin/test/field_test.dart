import 'package:axin/axin.dart';
import 'package:axin/src/ax_field.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget valve(AxLive live, {bool reduced = false}) => Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
          data: MediaQueryData(disableAnimations: reduced),
          child: Center(child: AxFieldValve(live: live))));
  AxFieldPainter painter(WidgetTester tester) => tester
      .widgetList<CustomPaint>(find.byType(CustomPaint))
      .map((w) => w.painter)
      .whereType<AxFieldPainter>()
      .single;
  testWidgets('field valve interpolates feedback linearly without overshoot',
      (tester) async {
    await tester.pumpWidget(valve(const AxLive(position: 0)));
    await tester.pumpWidget(valve(const AxLive(position: .9)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 90));
    expect(painter(tester).position, closeTo(.45, .01));
    await tester.pump(const Duration(milliseconds: 90));
    expect(painter(tester).position, .9);
    await tester.pumpWidget(valve(const AxLive(position: .2)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 180));
    expect(painter(tester).position, .2);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('static and reduced-motion field equipment schedule no ticker',
      (tester) async {
    await tester.pumpWidget(valve(const AxLive(position: .35)));
    await tester.pump();
    expect(tester.binding.transientCallbackCount, 0);
    await tester.pumpWidget(valve(
        const AxLive(position: .7, motion: AxMotion.opening),
        reduced: true));
    await tester.pump();
    expect(tester.binding.transientCallbackCount, 0);
    expect(painter(tester).position, .7);
    await tester.pumpWidget(
        valve(const AxLive(position: .7, motion: AxMotion.opening)));
    await tester.pump();
    expect(tester.binding.transientCallbackCount, greaterThan(0));
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
