import 'package:PiliPlus/common/assets.dart';
import 'package:PiliPlus/common/widgets/dialog/dialog.dart';
import 'package:PiliPlus/common/widgets/keep_alive_wrapper.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/common/widgets/scroll_physics.dart' show tabBarView;
import 'package:PiliPlus/common/widgets/view_insets_safe_area.dart';
import 'package:PiliPlus/models/common/ban_word_store.dart';
import 'package:PiliPlus/models/common/dm_block_type.dart';
import 'package:PiliPlus/models/user/danmaku_block.dart';
import 'package:PiliPlus/models/user/danmaku_rule.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/pages/danmaku_block/args.dart';
import 'package:PiliPlus/pages/danmaku_block/controller.dart';
import 'package:PiliPlus/pages/search/widgets/search_text.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter/services.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// 弹幕屏蔽（账号级规则）
///
/// 交互与「评论关键词过滤」保持一致：标签块平铺、点一下即删、
/// 底部通栏按钮唤出输入面板。三个栏位（关键词 / 正则 / 用户）同构。
class DanmakuBlockPage extends StatefulWidget {
  const DanmakuBlockPage({super.key});

  @override
  State<DanmakuBlockPage> createState() => _DanmakuBlockPageState();
}

class _DanmakuBlockPageState extends State<DanmakuBlockPage> {
  final DanmakuBlockController _controller = Get.put(DanmakuBlockController());

  /// 从播放器进入时用于即时刷新过滤器；从设置进入时为 null
  late PlPlayerController? plPlayerController;
  late EdgeInsets padding;

  @override
  void initState() {
    super.initState();
    final args = Get.arguments;
    plPlayerController = args is DanmakuBlockArgs ? args.player : null;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    padding = MediaQuery.viewPaddingOf(context);
  }

  @override
  void dispose() {
    // 只有成功拉取过账号规则才回写，避免网络失败时把本地规则清空
    if (_controller.loaded.value) {
      final ruleFilter = RuleFilter.fromRuleTypeEntries(_controller.rules);
      GStorage.localCache.put(LocalCacheKey.danmakuFilterRules, ruleFilter);
      plPlayerController?.filters = ruleFilter;
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SimpleScaffold(
      appBar: AppBar(
        title: const Text('弹幕屏蔽'),
        actions: [
          IconButton(
            tooltip: '导入评论关键词',
            icon: const Icon(Icons.playlist_add_check),
            onPressed: _importReplyWords,
          ),
        ],
      ),
      body: Column(
        children: [
          TabBar(
            controller: _controller.tabController,
            tabs: DmBlockType.values
                .map(
                  (e) => Obx(
                    () => Tab(
                      text: '${e.label}(${_controller.rules[e.index].length})',
                    ),
                  ),
                )
                .toList(),
          ),
          Expanded(
            child: tabBarView(
              controller: _controller.tabController,
              children: DmBlockType.values
                  .map(
                    (e) => KeepAliveWrapper(
                      child: Obx(
                        () => _buildTab(e, _controller.rules[e.index]),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
        ],
      ),
    );
  }

  /// 一键把「评论关键词过滤」的词表写入 B 站账号的弹幕屏蔽
  void _importReplyWords() {
    final words = BanWordStore.load(SettingBoxKey.banWordForReply).plain;
    if (words.isEmpty) {
      SmartDialog.showToast('评论关键词过滤里还没有词');
      return;
    }
    showConfirmDialog(
      context: context,
      title: const Text('同步评论关键词到账号？'),
      content: Text(
        '共 ${words.length} 个词，已在弹幕屏蔽中的会跳过。\n'
        '写入后官方 App 的弹幕屏蔽列表也会出现这些词。',
      ),
      onConfirm: _controller.importReplyWords,
    );
  }

  Widget _buildTab(DmBlockType type, List<SimpleRule> list) {
    if (list.isEmpty) return _buildEmpty(type);
    final theme = Theme.of(context);
    final hintStyle = TextStyle(
      fontSize: 13,
      color: theme.colorScheme.outline,
    );
    final maxChipWidth = MediaQuery.sizeOf(context).width - 48;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                type == DmBlockType.uid ? '点击即可删除' : '点击即可删除，长按可编辑',
                style: hintStyle,
              ),
              Text('共 ${list.length} 条', style: hintStyle),
            ],
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(12),
            child: Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final item in list)
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: maxChipWidth),
                    child: SearchText(
                      text: item.filter,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      fontSize: 16,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 10,
                      ),
                      borderRadius: BorderRadius.circular(26),
                      onTap: (_) => _onDelete(type, list, item),
                      onLongPress: type == DmBlockType.uid
                          ? null
                          : (_) => _showAddSheet(
                              type,
                              initFilter: item.filter,
                              itemId: item.id,
                            ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.only(
            left: 25,
            right: 25,
            bottom: padding.bottom + 10,
          ),
          child: _buildAddButton(type),
        ),
      ],
    );
  }

  /// 未拉取完成时禁用写入口：避免「先添加、回填后重复」的竞态。
  /// 拉取失败时按钮变成「重试」，不会永久卡死。
  Widget _buildAddButton(DmBlockType type, {bool compact = false}) {
    return Obx(() {
      final ready = _controller.loaded.value;
      final failed = _controller.loadFailed.value;
      if (!ready && failed) {
        return FilledButton.tonal(
          onPressed: _controller.queryDanmakuFilter,
          style: compact
              ? FilledButton.styleFrom(visualDensity: VisualDensity.compact)
              : null,
          child: Row(
            mainAxisSize: compact ? MainAxisSize.min : MainAxisSize.max,
            mainAxisAlignment: MainAxisAlignment.center,
            children: const [
              Icon(Icons.refresh, size: 20),
              SizedBox(width: 6),
              Text('同步失败，点击重试'),
            ],
          ),
        );
      }
      return FilledButton.tonal(
        onPressed: ready ? () => _showAddSheet(type) : null,
        style: compact
            ? FilledButton.styleFrom(visualDensity: VisualDensity.compact)
            : null,
        child: Row(
          mainAxisSize: compact ? MainAxisSize.min : MainAxisSize.max,
          mainAxisAlignment: MainAxisAlignment.center,
          children: ready
              ? [
                  const Icon(Icons.add, size: 22),
                  Text('添加${type.label}'),
                ]
              : const [
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  SizedBox(width: 8),
                  Text('正在同步规则…'),
                ],
        ),
      );
    });
  }

  Widget _buildEmpty(DmBlockType type) {
    final theme = Theme.of(context);
    return Align(
      alignment: const Alignment(0, -0.5),
      child: Column(
        spacing: 6,
        mainAxisSize: MainAxisSize.min,
        children: [
          Image.asset(Assets.illustration, height: 156, fit: BoxFit.contain),
          Text(
            '还没有${type.label}屏蔽规则',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
          ),
          Text(
            switch (type) {
              DmBlockType.keyword => '弹幕里含这些词就会被过滤',
              DmBlockType.regex => '按正则表达式匹配弹幕内容',
              DmBlockType.uid => '屏蔽该用户发出的全部弹幕',
            },
            style: TextStyle(fontSize: 13, color: theme.colorScheme.outline),
          ),
          const SizedBox(height: 6),
          _buildAddButton(type, compact: true),
        ],
      ),
    );
  }

  Future<void> _onDelete(
    DmBlockType type,
    List<SimpleRule> list,
    SimpleRule item,
  ) async {
    final ok = await showConfirmDialog(
      context: context,
      title: const Text('删除该规则？'),
      content: Text('「${item.filter}」将不再被屏蔽'),
    );
    if (!ok) return;
    final index = list.indexWhere((e) => e.id == item.id);
    if (index == -1) return;
    await _controller.danmakuFilterDel(type.index, index, item.id);
  }

  /// 添加 / 编辑面板（与评论关键词过滤同一套形式）
  void _showAddSheet(
    DmBlockType type, {
    String initFilter = '',
    int? itemId,
  }) {
    String value = initFilter;
    final isUid = type == DmBlockType.uid;
    final isEdit = itemId != null;
    final charLimit = isUid ? 20 : (type == DmBlockType.regex ? 200 : 50);
    final hint = switch (type) {
      DmBlockType.keyword => '输入要屏蔽的关键词，命中即过滤',
      DmBlockType.regex => '输入正则表达式，无需包含头尾的 /',
      DmBlockType.uid => '输入用户 UID',
    };
    showModalBottomSheet(
      context: context,
      enableDrag: false,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (context) {
        final theme = Theme.of(context);
        return Padding(
          padding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 12) +
              EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
          child: ViewInsetsSafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '${isEdit ? "编辑" : "添加"}${type.label}',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    GestureDetector(
                      onTap: Get.back,
                      behavior: HitTestBehavior.opaque,
                      child: Icon(
                        Icons.clear,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextFormField(
                  autofocus: true,
                  initialValue: initFilter,
                  maxLength: charLimit,
                  keyboardType: isUid ? TextInputType.number : null,
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(charLimit),
                    if (isUid) FilteringTextInputFormatter.digitsOnly,
                  ],
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: hint,
                    visualDensity: .standard,
                    hintStyle: const TextStyle(fontSize: 14),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    border: const OutlineInputBorder(
                      borderSide: BorderSide.none,
                      borderRadius: BorderRadius.all(Radius.circular(25)),
                    ),
                    filled: true,
                    fillColor: theme.colorScheme.onInverseSurface,
                  ),
                  onChanged: (v) => value = v,
                ),
                const SizedBox(height: 4),
                FilledButton.tonal(
                  onPressed: () => _submit(type, value, initFilter, itemId),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.add, size: 22),
                      Text('${isEdit ? "保存" : "添加"}${type.label}'),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _submit(
    DmBlockType type,
    String raw,
    String initFilter,
    int? itemId,
  ) async {
    final filter = raw.trim();
    if (filter.isEmpty) {
      SmartDialog.showToast('内容不能为空');
      return;
    }
    if (filter == initFilter) {
      SmartDialog.showToast('与原内容相同');
      return;
    }
    if (type == DmBlockType.regex) {
      // RuleFilter.fromRuleTypeEntries 会直接 new RegExp，语法错会让整页崩，
      // 所以这里先校验；允许带 /xxx/ 写法。
      final body = RegExp(r'^/(.*)/$').matchAsPrefix(filter)?.group(1) ?? filter;
      try {
        RegExp(body, caseSensitive: false);
      } on FormatException {
        SmartDialog.showToast('正则语法有误，未保存');
        return;
      }
    }
    if (type == DmBlockType.uid && int.tryParse(filter) == null) {
      SmartDialog.showToast('请输入数字 UID');
      return;
    }
    Get.back();
    // 先加：失败则旧规则原样保留，避免「先删后加」的丢失窗口
    final added = await _controller.danmakuFilterAdd(
      filter: filter,
      type: type.index,
    );
    if (!added) return;
    if (itemId != null) {
      final list = _controller.rules[type.index];
      final index = list.indexWhere((e) => e.id == itemId);
      if (index != -1) {
        final removed = await _controller.danmakuFilterDel(
          type.index,
          index,
          itemId,
        );
        if (!removed) {
          SmartDialog.showToast('新规则已保存，旧规则删除失败，请在列表里手动删除');
        }
      }
    }
  }
}
