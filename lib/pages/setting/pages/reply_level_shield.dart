import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/grpc/reply.dart';
import 'package:PiliPlus/models/common/reply/reply_shield_level.dart';
import 'package:PiliPlus/utils/bili_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:material_ui/material_ui.dart';

/// 评论等级屏蔽：按评论者账号等级过滤评论
///
/// 独立设置页，路由 `/replyLevelShield`，入口在「评论设置」内。
/// 仅作用于本机显示，不修改服务器数据，不产生额外接口请求。
class ReplyLevelShieldPage extends StatefulWidget {
  const ReplyLevelShieldPage({super.key});

  @override
  State<ReplyLevelShieldPage> createState() => _ReplyLevelShieldPageState();
}

class _ReplyLevelShieldPageState extends State<ReplyLevelShieldPage> {
  late ReplyShieldLevel _level = ReplyShieldLevel.of(Pref.replyShieldLevel);

  void _onChanged(ReplyShieldLevel? value) {
    if (value == null || value == _level) return;
    setState(() => _level = value);
    ReplyGrpc.replyShieldLevel = value.value; // 立即生效
    GStorage.setting.put(SettingBoxKey.replyShieldLevel, value.value);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final outline = colorScheme.outline;
    final minLevel = _level.value;

    return SimpleScaffold(
      appBar: AppBar(title: const Text('评论等级屏蔽')),
      body: ListView(
        padding: EdgeInsets.only(
          top: 4,
          bottom: MediaQuery.viewPaddingOf(context).bottom + 24,
        ),
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 25, top: 10, bottom: 5),
            child: Text(
              '按评论者账号等级过滤评论，只影响本机显示，不改变服务器数据',
              style: TextStyle(color: outline, fontSize: 13, height: 1.4),
            ),
          ),
          RadioGroup<ReplyShieldLevel>(
            groupValue: _level,
            onChanged: _onChanged,
            child: Column(
              children: [
                for (final item in ReplyShieldLevel.values)
                  RadioListTile<ReplyShieldLevel>(
                    value: item,
                    dense: true,
                    title: Text(
                      item.title,
                      style: TextStyle(
                        fontSize: 14,
                        color: item == _level ? colorScheme.primary : null,
                      ),
                    ),
                    subtitle: Text(
                      item.desc,
                      style: TextStyle(fontSize: 12, color: outline),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Container(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHighest.withValues(
                  alpha: .55,
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '显示效果预览',
                    style: TextStyle(fontSize: 12.5, color: outline),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      for (var level = 0; level <= 6; level++)
                        Opacity(
                          opacity: minLevel > 0 && level < minLevel ? .25 : 1,
                          child: BiliUtils.levelPicture(level, height: 14),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    minLevel == 0
                        ? '全部等级评论都会显示'
                        : '灰掉的等级评论不会出现在评论区',
                    style: TextStyle(fontSize: 11, color: outline),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          _scopeLine('视频 / 番剧评论区主列表', outline),
          _scopeLine('楼中楼、折叠评论与对话详情', outline),
          _scopeLine('切换后下拉刷新评论区立即生效', outline),
          Padding(
            padding: const EdgeInsets.fromLTRB(25, 10, 25, 0),
            child: Text(
              '等级取自评论接口自带的账号等级，过滤在本地完成，不额外请求 B 站接口，也不影响其他人看到的评论。',
              style: TextStyle(fontSize: 12, color: outline, height: 1.5),
            ),
          ),
        ],
      ),
    );
  }

  Widget _scopeLine(String text, Color color) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 25, vertical: 4),
      child: Row(
        children: [
          Icon(Icons.check_circle_outline, size: 16, color: color),
          const SizedBox(width: 7),
          Expanded(
            child: Text(text, style: TextStyle(fontSize: 13, color: color)),
          ),
        ],
      ),
    );
  }
}
