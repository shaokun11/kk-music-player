import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kk_music/core/widgets/keep_alive.dart';

class _Probe extends StatefulWidget {
  const _Probe();

  @override
  State<_Probe> createState() => _ProbeState();
}

class _ProbeState extends State<_Probe> {
  final controller = ScrollController();

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      controller: controller,
      itemExtent: 50,
      itemCount: 100,
      itemBuilder: (_, i) => Text('item $i'),
    );
  }
}

void main() {
  testWidgets('切换标签页后保留滚动位置；未显示的页面关闭 TickerMode', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: DefaultTabController(
          length: 2,
          child: const TabBarView(
            children: [
              KeepAliveTab(index: 0, child: _Probe()),
              KeepAliveTab(index: 1, child: Center(child: Text('second'))),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final tabs = DefaultTabController.of(
      tester.element(find.byType(TabBarView)),
    );

    final state = tester.state<_ProbeState>(find.byType(_Probe));
    await tester.drag(find.byType(ListView), const Offset(0, -600));
    await tester.pumpAndSettle();
    final offset = state.controller.offset;
    expect(offset, greaterThan(0));
    expect(TickerMode.valuesOf(state.context).enabled, isTrue);

    tabs.animateTo(1);
    await tester.pumpAndSettle();
    expect(find.text('second'), findsOneWidget);
    // 页面保活：State 没有被销毁，只是不再显示、动画暂停
    expect(
      tester.state<_ProbeState>(find.byType(_Probe, skipOffstage: false)),
      same(state),
    );
    expect(TickerMode.valuesOf(state.context).enabled, isFalse);

    tabs.animateTo(0);
    await tester.pumpAndSettle();
    expect(tester.state<_ProbeState>(find.byType(_Probe)), same(state));
    expect(TickerMode.valuesOf(state.context).enabled, isTrue);
    expect(state.controller.offset, offset);
  });
}
