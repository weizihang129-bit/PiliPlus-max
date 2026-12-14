import 'package:PiliPlus/pages/video/ai_conclusion/view.dart';
import 'package:PiliPlus/pages/video/introduction/ugc/controller.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// 视频页底部「AI总结」tab 的内容。
///
/// 四态：生成中（进度条 + 阶段）/ 成功（正文，可下滑，时间点可点跳转）/
/// 失败（原因 + 重试）/ 未开始（引导 + 开始按钮）。
///
/// [autoStart] 只给「一直并列可见」的布局（平板分栏）用。TabBarView 里
/// 相邻页会被预构建，那几处传 false，等用户真的点到这个 tab 才开始，
/// 免得为了预加载白调一次付费接口。
class AiSummaryTabPage extends StatefulWidget {
  const AiSummaryTabPage({
    super.key,
    required this.controller,
    this.autoStart = false,
  });

  final UgcIntroController controller;
  final bool autoStart;

  @override
  State<AiSummaryTabPage> createState() => _AiSummaryTabPageState();
}

class _AiSummaryTabPageState extends State<AiSummaryTabPage> {
  @override
  void initState() {
    super.initState();
    if (widget.autoStart) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.controller.aiConclusion();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ctr = widget.controller;
    return Obx(() {
      if (ctr.aiRunning.value) {
        return _AiProgressView(ctr: ctr, theme: theme);
      }

      final res = ctr.aiResult.value;
      if (res != null) {
        return AiConclusionPanel.buildContent(
          context,
          theme,
          res,
          bottomPad: 16,
          onSeek: (seconds) => ctr.videoDetailCtr.plPlayerController.seekTo(
            Duration(seconds: seconds),
          ),
        );
      }

      final err = ctr.aiError.value;
      if (err != null) {
        return _AiMessageView(
          theme: theme,
          icon: Icons.error_outline,
          title: err,
          subtitle: '如果开了本地模型兜底，也可以直接重试一次',
          actionText: '重试',
          onAction: () => ctr.aiConclusion(force: true),
        );
      }

      return _AiMessageView(
        theme: theme,
        icon: Icons.auto_awesome_outlined,
        title: '生成这个视频的 AI 总结',
        subtitle: '先问官方总结；拿不到再用你自己配置的模型——优先用字幕，'
            '一条字幕都没有才下载音频转写（约 1–3 分钟）',
        actionText: '开始生成',
        onAction: ctr.aiConclusion,
      );
    });
  }
}

class _AiProgressView extends StatelessWidget {
  const _AiProgressView({required this.ctr, required this.theme});

  final UgcIntroController ctr;
  final ThemeData theme;

  /// 三个粗粒度阶段，只用来回答「现在卡在哪一大步」。
  static const List<String> _stepLabels = ['获取内容', '分析内容', '生成总结'];

  int _stepIndex(double p) {
    if (p < 0.35) return 0;
    if (p < 0.8) return 1;
    return 2;
  }

  @override
  Widget build(BuildContext context) {
    final p = ctr.aiProgress.value.clamp(0.0, 1.0);
    final pct = (p * 100).round().toString();
    final cur = _stepIndex(p);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 26, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                pct,
                style: TextStyle(
                  fontSize: 42,
                  height: 1,
                  fontWeight: FontWeight.w600,
                  color: theme.colorScheme.primary,
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 5, left: 2),
                child: Text(
                  '%',
                  style: TextStyle(
                    fontSize: 15,
                    color: theme.colorScheme.primary.withValues(alpha: 0.7),
                  ),
                ),
              ),
              const Spacer(),
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: theme.colorScheme.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: const BorderRadius.all(Radius.circular(4)),
            child: LinearProgressIndicator(
              value: p <= 0 ? null : p,
              minHeight: 6,
              backgroundColor: theme.colorScheme.primary.withValues(
                alpha: 0.12,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            ctr.aiStage.value.isEmpty ? '正在准备' : ctr.aiStage.value,
            style: const TextStyle(fontSize: 13.5, height: 1.4),
          ),
          const SizedBox(height: 20),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var i = 0; i < _stepLabels.length; i++)
                _StepChip(
                  theme: theme,
                  label: _stepLabels[i],
                  state: i < cur
                      ? _StepState.done
                      : (i == cur ? _StepState.doing : _StepState.waiting),
                ),
            ],
          ),
          const SizedBox(height: 22),
          Text(
            '进度只在能拿到真实数据时前进（比如下载音频的字节数）。'
            '语音转写和模型生成都是一次请求，服务商不返回中间进度，'
            '所以进度条会停在某一段，右边的转圈表示仍在跑。',
            style: TextStyle(
              fontSize: 12,
              height: 1.6,
              color: theme.colorScheme.outline,
            ),
          ),
        ],
      ),
    );
  }
}

enum _StepState { done, doing, waiting }

class _StepChip extends StatelessWidget {
  const _StepChip({
    required this.theme,
    required this.label,
    required this.state,
  });

  final ThemeData theme;
  final String label;
  final _StepState state;

  @override
  Widget build(BuildContext context) {
    final cs = theme.colorScheme;
    final (bg, fg, icon) = switch (state) {
      _StepState.done => (
        cs.primary.withValues(alpha: 0.12),
        cs.primary,
        Icons.check_circle_outline,
      ),
      _StepState.doing => (
        cs.primary.withValues(alpha: 0.18),
        cs.primary,
        Icons.radio_button_checked,
      ),
      _StepState.waiting => (
        cs.surfaceContainerHighest.withValues(alpha: 0.6),
        cs.outline,
        Icons.radio_button_unchecked,
      ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: const BorderRadius.all(Radius.circular(20)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: fg),
          const SizedBox(width: 5),
          Text(label, style: TextStyle(fontSize: 12, color: fg)),
        ],
      ),
    );
  }
}

class _AiMessageView extends StatelessWidget {
  const _AiMessageView({
    required this.theme,
    required this.icon,
    required this.title,
    required this.actionText,
    required this.onAction,
    this.subtitle,
  });

  final ThemeData theme;
  final IconData icon;
  final String title;
  final String? subtitle;
  final String actionText;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 40, 24, 24),
      child: Column(
        children: [
          Icon(icon, size: 40, color: theme.colorScheme.primary),
          const SizedBox(height: 14),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 14, height: 1.5),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 8),
            Text(
              subtitle!,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                height: 1.6,
                color: theme.colorScheme.outline,
              ),
            ),
          ],
          const SizedBox(height: 18),
          FilledButton.tonal(onPressed: onAction, child: Text(actionText)),
        ],
      ),
    );
  }
}
