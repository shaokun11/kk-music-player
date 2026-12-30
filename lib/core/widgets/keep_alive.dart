import 'package:flutter/material.dart';

/// 让 [TabBarView] 中的页面切走后仍保留状态与滚动位置（默认切走即销毁），
/// 同时在页面未显示时关闭其 TickerMode：不播放动画，也让依赖 TickerMode
/// 判断「是否可见」的组件（如歌曲列表的自动定位）不会在后台误动作。
class KeepAliveTab extends StatefulWidget {
  final int index;
  final Widget child;

  const KeepAliveTab({super.key, required this.index, required this.child});

  @override
  State<KeepAliveTab> createState() => _KeepAliveTabState();
}

class _KeepAliveTabState extends State<KeepAliveTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final controller = DefaultTabController.of(context);
    final animation = controller.animation;
    // 页面位置（单位：页）：滑动过程中每帧变化，落定后等于 index
    double page() => animation?.value ?? controller.index.toDouble();
    return AnimatedBuilder(
      animation: animation ?? controller,
      child: widget.child,
      // 滑动过程中相邻两页都算「显示中」，落定后只有当前页可见
      builder: (context, child) =>
          TickerMode(enabled: (page() - widget.index).abs() < 1, child: child!),
    );
  }
}
