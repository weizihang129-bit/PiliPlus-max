import 'dart:math';

import 'package:PiliPlus/common/widgets/flutter/refresh_anim.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/models/common/refresh_anim_style.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/theme_skin_utils.dart';
import 'package:material_ui/material_ui.dart';

/// 下拉刷新动画样式设置页
///
/// 路由 `/refreshAnimSet`，入口在「额外设置」→「下拉刷新动画」。
/// 只影响本机绘制样式，不改刷新逻辑。
class RefreshAnimSetPage extends StatefulWidget {
  const RefreshAnimSetPage({super.key});

  @override
  State<RefreshAnimSetPage> createState() => _RefreshAnimSetPageState();
}

class _RefreshAnimSetPageState extends State<RefreshAnimSetPage> {
  late int _style = _normalize(Pref.refreshAnimStyle);

  static int _normalize(int v) =>
      (v < 0 || v > RefreshAnimStyle.random) ? 0 : v;

  void _onChanged(int? value) {
    if (value == null || value == _style) return;
    setState(() => _style = value);
    GStorage.setting.put(SettingBoxKey.refreshAnimStyle, value);
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final outline = colorScheme.outline;
    final skin = ThemeSkinUtils.current;
    return SimpleScaffold(
      appBar: AppBar(title: const Text('下拉刷新动画')),
      body: ListView(
        padding: EdgeInsets.only(
          top: 4,
          bottom: MediaQuery.viewPaddingOf(context).bottom + 24,
        ),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(25, 10, 25, 8),
            child: Text(
              skin == null
                  ? '选择下拉刷新时显示的动画样式，全部页面共用；切换后下一次下拉立即生效，无需重启。'
                  : '当前由主题装扮·${skin.name} 接管：下拉刷新显示该皮肤的专属动效；'
                        '切回「默认外观」后恢复下面所选动画。',
              style: TextStyle(color: outline, fontSize: 13, height: 1.4),
            ),
          ),
          if (skin != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: _SkinTakeoverCard(skinName: skin.name),
            )
          else
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: _PreviewCard(style: _style),
            ),
          if (skin != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(25, 2, 25, 4),
              child: Text(
                '默认外观下的动画样式（切回默认外观后生效）',
                style: TextStyle(
                  color: outline,
                  fontSize: 12.5,
                  fontWeight: .w600,
                ),
              ),
            ),
          Opacity(
            opacity: skin == null ? 1 : 0.72,
            child: RadioGroup<int>(
              groupValue: _style,
              onChanged: _onChanged,
              child: Column(
                children: [
                  for (final i in const [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10])
                    RadioListTile<int>(
                      value: i,
                      dense: true,
                      title: Text(
                        RefreshAnimStyle.nameOf(i),
                        style: TextStyle(
                          fontSize: 14,
                          color: i == _style ? colorScheme.primary : null,
                        ),
                      ),
                      subtitle: Text(
                        RefreshAnimStyle.descOf(i),
                        style: TextStyle(
                          fontSize: 12,
                          color: outline,
                          height: 1.4,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(25, 8, 25, 0),
            child: Text(
              '动画为本机纯绘制实现，不联网、不额外耗电，也不影响刷新逻辑与速度；选择「默认圆环」即恢复原版样式。',
              style: TextStyle(fontSize: 12, color: outline, height: 1.5),
            ),
          ),
        ],
      ),
    );
  }
}

/// 主题装扮接管时的预览卡（显示当前皮肤专属刷新动效）
class _SkinTakeoverCard extends StatelessWidget {
  const _SkinTakeoverCard({required this.skinName});

  final String skinName;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final outline = colorScheme.outline;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: .55),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          Container(
            height: 192,
            width: double.infinity,
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xFF0F141B)
                  : const Color(0xFFE8ECF2),
              borderRadius: BorderRadius.circular(12),
            ),
            alignment: Alignment.center,
            child: SizedBox(
              width: 176,
              height: 176,
              child: _PreviewStage(
                key: ValueKey('skin_$skinName'),
                style: RefreshAnimStyle.skinLinked,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            '当前：主题装扮 · ${skinName.isEmpty ? '皮肤' : skinName}',
            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 3),
          Text(
            '皮肤专属下拉刷新：圆托、进度环与母题均随当前装扮配色，'
            '完成时柔和淡出放大。',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11.5, color: outline, height: 1.45),
          ),
        ],
      ),
    );
  }
}

class _PreviewCard extends StatelessWidget {
  const _PreviewCard({required this.style});

  final int style;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final outline = colorScheme.outline;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: .55),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          Container(
            height: 192,
            width: double.infinity,
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xFF0F141B)
                  : const Color(0xFFE8ECF2),
              borderRadius: BorderRadius.circular(12),
            ),
            alignment: Alignment.center,
            child: SizedBox(
              width: 176,
              height: 176,
              child: _PreviewStage(key: ValueKey(style), style: style),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            '当前：${RefreshAnimStyle.nameOf(style)}',
            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 3),
          Text(
            RefreshAnimStyle.descOf(style),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11.5, color: outline, height: 1.45),
          ),
        ],
      ),
    );
  }
}

/// 设置页顶部的循环预览：下拉 → 阈值 → 刷新 → 完成，3.6 秒一轮
class _PreviewStage extends StatefulWidget {
  const _PreviewStage({super.key, required this.style});

  final int style;

  @override
  State<_PreviewStage> createState() => _PreviewStageState();
}

class _PreviewStageState extends State<_PreviewStage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3600),
  )..repeat();

  int _randomPick = 1;

  @override
  void initState() {
    super.initState();
    _randomPick = 1 + Random().nextInt(RefreshAnimStyle.count);
    _ctrl.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        setState(() {
          _randomPick = 1 + Random().nextInt(RefreshAnimStyle.count);
        });
      }
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final t = _ctrl.value * 3600.0;
        final actual = widget.style == RefreshAnimStyle.random
            ? _randomPick
            : widget.style;
        if (actual == RefreshAnimStyle.defaultCircle) {
          return const Center(
            child: SizedBox(
              width: 49,
              height: 49,
              child: RefreshProgressIndicator(value: null),
            ),
          );
        }
        if (t >= 3500) return const SizedBox.expand();
        final RefreshAnimPhase phase;
        double progress = 1;
        double doneP = 0;
        if (t < 900) {
          phase = RefreshAnimPhase.pull;
          progress = t / 900;
        } else if (t < 1200) {
          phase = RefreshAnimPhase.hold;
        } else if (t < 3000) {
          phase = RefreshAnimPhase.refresh;
        } else {
          phase = RefreshAnimPhase.done;
          doneP = (t - 3000) / 500;
        }
        return RefreshAnimView(
          style: actual,
          phase: phase,
          progress: progress,
          doneP: doneP,
        );
      },
    );
  }
}
