import 'package:PiliPlus/common/assets.dart';
import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/dialog/dialog.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/common/widgets/view_insets_safe_area.dart';
import 'package:PiliPlus/models/common/ban_word_set.dart';
import 'package:PiliPlus/models/common/ban_word_store.dart';
import 'package:PiliPlus/pages/ban_word/ban_word_args.dart';
import 'package:PiliPlus/utils/global_ban_filter.dart';
import 'package:flutter/services.dart' show LengthLimitingTextInputFormatter;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// 通用关键词标签页
///
/// 评论 / 标题 / 分区 / 动态四个关键词过滤入口共用。
/// 规则分两类：[plain] 按字面量匹配，[regex] 按用户写的正则匹配；
/// 老版本的 `a|b|c` 单串由 [BanWordStore] 自动迁移。
class BanWordPage extends StatefulWidget {
  const BanWordPage({super.key});

  @override
  State<BanWordPage> createState() => _BanWordPageState();
}

class _BanWordPageState extends State<BanWordPage> {
  /// 缺参数进入（路由残留、外部唤起）时不再强转，避免红屏
  BanWordArgs? get _args =>
      Get.arguments is BanWordArgs ? Get.arguments as BanWordArgs : null;

  List<String> _plain = <String>[];
  List<String> _regex = <String>[];
  /// 「全站屏蔽」标记，必须是 _plain / _regex 中存在的词
  List<String> _globalPlain = <String>[];
  List<String> _globalRegex = <String>[];

  int get _count => _plain.length + _regex.length;

  @override
  void initState() {
    super.initState();
    final args = _args;
    if (args != null) {
      final set = BanWordStore.load(args.key);
      _plain = List<String>.of(set.plain);
      _regex = List<String>.of(set.regex);
      _globalPlain = List<String>.of(set.globalPlain);
      _globalRegex = List<String>.of(set.globalRegex);
    }
  }

  /// 唯一落盘入口：打包成规则集 -> 写库 -> 同步运行时 RegExp -> 刷新
  ///
  /// 普通词由 [BanWordSet.buildRegExp] 统一转义，语法上不可能失败；
  /// 正则逐条容错，坏的那条跳过并提示，不再阻塞整份配置。
  bool _commit() {
    final args = _args;
    if (args == null) return false;
    final set = BanWordSet(
      plain: _plain,
      regex: _regex,
      globalPlain: _globalPlain
          .where(_plain.contains)
          .toList(growable: false),
      globalRegex: _globalRegex
          .where(_regex.contains)
          .toList(growable: false),
    );
    final invalid = <String>[];
    final regExp = set.buildRegExp(invalid: invalid);
    BanWordStore.save(args.key, set);
    GlobalBanFilter.reload();
    args.onChanged(regExp);
    setState(() {});
    if (invalid.isNotEmpty) {
      SmartDialog.showToast('有 ${invalid.length} 条正则语法有误，已跳过');
    }
    return true;
  }

  Future<void> _onDelete(String word, {required bool isRegex}) async {
    final ok = await showConfirmDialog(
      context: context,
      title: const Text('删除规则？'),
      content: Text('「$word」将不再被过滤'),
    );
    if (!ok) return;
    (isRegex ? _regex : _plain).remove(word);
    (isRegex ? _globalRegex : _globalPlain).remove(word);
    _commit();
  }

  Future<void> _onEdit(
    String word, {
    required bool isRegex,
    bool isGlobal = false,
  }) async {
    final args = _args;
    if (args == null) return;
    final result = await _showEditor(
      init: word,
      isRegex: isRegex,
      isGlobal: isGlobal,
      isEdit: true,
    );
    if (result == null) return;
    final (text, regexMode, globalMode) = result;
    (isRegex ? _regex : _plain).remove(word);
    (isRegex ? _globalRegex : _globalPlain).remove(word);
    final target = regexMode ? _regex : _plain;
    final gTarget = regexMode ? _globalRegex : _globalPlain;
    if (!target.contains(text)) target.add(text);
    if (globalMode) {
      if (!gTarget.contains(text)) gTarget.add(text);
    } else {
      gTarget.remove(text);
    }
    _commit();
  }

  Future<void> _onAdd() async {
    final result = await _showEditor(isRegex: false);
    if (result == null) return;
    final (text, regexMode, globalMode) = result;
    final target = regexMode ? _regex : _plain;
    if (target.contains(text)) {
      SmartDialog.showToast('该规则已存在');
      return;
    }
    final args = _args;
    if (args != null && _count >= args.limit) {
      SmartDialog.showToast('最多 ${args.limit} 条规则');
      return;
    }
    target.add(text);
    if (globalMode) {
      (regexMode ? _globalRegex : _globalPlain).add(text);
    }
    _commit();
  }

  Future<void> _onClear() async {
    final ok = await showConfirmDialog(
      context: context,
      title: const Text('清空全部规则？'),
      content: const Text('清空后，该类内容将不再被过滤'),
    );
    if (!ok) return;
    _plain.clear();
    _regex.clear();
    _globalPlain.clear();
    _globalRegex.clear();
    _commit();
  }

  /// 正则批量编辑：一行一条，方便一次性粘贴多行
  Future<void> _onBatchEditRegex() async {
    final args = _args;
    if (args == null) return;
    var text = _regex.join('\n');
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        constraints: Style.dialogFixedConstraints,
        title: const Text('批量编辑正则'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('一行一条，保存前会逐行校验语法'),
            TextFormField(
              autofocus: true,
              initialValue: text,
              minLines: 3,
              maxLines: 8,
              onChanged: (v) => text = v,
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: Get.back, child: const Text('取消')),
          TextButton(
            onPressed: () {
              final lines = text
                  .split('\n')
                  .map((e) => e.trim())
                  .where((e) => e.isNotEmpty)
                  .toList();
              final invalid = <String>[];
              final valid = <String>[];
              for (final line in lines) {
                // 校验值与保存值统一用剥掉 `/…/` 外壳后的表达式
                final body = BanWordSet.normalizeRegex(line);
                if (body.isEmpty) continue;
                try {
                  RegExp(body, caseSensitive: false);
                  valid.add(body);
                } on FormatException {
                  invalid.add(line);
                }
              }
              if (invalid.isNotEmpty) {
                SmartDialog.showToast('有 ${invalid.length} 行语法有误，未保存');
                return;
              }
              _regex = valid.toSet().toList();
              // 词被删了，全站标记同步清掉；留下的正则保留原标记
              _globalRegex = _globalRegex.where(_regex.contains).toList();
              _commit();
              Get.back(result: true);
            },
            child: const Text('保存'),
          ),
        ],
      ),
    );
    if (saved == true) SmartDialog.showToast('已保存');
  }

  /// 底部升起的输入面板；返回 (内容, 是否正则, 是否全站)，取消返回 null
  Future<(String, bool, bool)?> _showEditor({
    String init = '',
    required bool isRegex,
    bool isGlobal = false,
    bool isEdit = false,
  }) {
    final args = _args;
    if (args == null) return Future.value(null);
    final controller = TextEditingController(text: init);
    var regexMode = isRegex;
    var globalMode = args.supportGlobal && isGlobal;

    return showModalBottomSheet<(String, bool, bool)>(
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
            child: StatefulBuilder(
              builder: (context, setSheetState) => Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        isEdit ? '编辑规则' : args.addLabel,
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
                    controller: controller,
                    autofocus: true,
                    maxLength: regexMode ? 100 : args.charLimit,
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: regexMode
                          ? r'例如：^\d{4,}$'
                          : args.hint,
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
                    inputFormatters: regexMode
                        ? null
                        : [LengthLimitingTextInputFormatter(args.charLimit)],
                  ),
                  SwitchListTile(
                    value: regexMode,
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      '按正则匹配',
                      style: TextStyle(fontSize: 14),
                    ),
                    subtitle: const Text(
                      '关闭时按普通文字匹配，. ( ) + 等符号无需转义',
                      style: TextStyle(fontSize: 12),
                    ),
                    onChanged: (v) => setSheetState(() => regexMode = v),
                  ),
                  if (args.supportGlobal) ...[
                    const SizedBox(height: 4),
                    SizedBox(
                      width: double.infinity,
                      child: globalMode
                          ? FilledButton(
                              onPressed: () => setSheetState(
                                () => globalMode = !globalMode,
                              ),
                              style: FilledButton.styleFrom(
                                backgroundColor: theme.colorScheme.error,
                                foregroundColor: theme.colorScheme.onError,
                                minimumSize: const Size.fromHeight(44),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                ),
                                shape: const RoundedRectangleBorder(
                                  borderRadius: BorderRadius.all(
                                    Radius.circular(22),
                                  ),
                                ),
                              ),
                              child: const Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.public, size: 19),
                                  SizedBox(width: 8),
                                  Text(
                                    '全站屏蔽 · 已开启',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            )
                          : OutlinedButton(
                              onPressed: () => setSheetState(
                                () => globalMode = !globalMode,
                              ),
                              style: OutlinedButton.styleFrom(
                                foregroundColor:
                                    theme.colorScheme.onSurfaceVariant,
                                side: BorderSide(
                                  color: theme.colorScheme.outlineVariant,
                                ),
                                minimumSize: const Size.fromHeight(44),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                ),
                                shape: const RoundedRectangleBorder(
                                  borderRadius: BorderRadius.all(
                                    Radius.circular(22),
                                  ),
                                ),
                              ),
                              child: const Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.public_off, size: 19),
                                  SizedBox(width: 8),
                                  Text(
                                    '全站屏蔽 · 未开启',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                    ),
                    const SizedBox(height: 8),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: Text(
                        '开启后，该词在 UP 主主页、动态、每周必看、首页、搜索等所有刷视频的地方都会被完全屏蔽',
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.5,
                          color: theme.colorScheme.error,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 4),
                  FilledButton.tonal(
                    onPressed: () {
                      var word = controller.text.trim();
                      if (word.isEmpty) {
                        SmartDialog.showToast('内容不能为空');
                        return;
                      }
                      if (regexMode) {
                        word = BanWordSet.normalizeRegex(word);
                        if (word.isEmpty) {
                          SmartDialog.showToast('内容不能为空');
                          return;
                        }
                        try {
                          RegExp(word, caseSensitive: false);
                        } on FormatException {
                          SmartDialog.showToast('正则语法有误，未保存');
                          return;
                        }
                      }
                      Navigator.pop(context, (word, regexMode, globalMode));
                    },
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.add, size: 22),
                        Text(isEdit ? '保存' : args.addLabel),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final args = _args;
    if (args == null) {
      return SimpleScaffold(
        appBar: AppBar(title: const Text('关键词过滤')),
        body: const Center(child: Text('缺少参数，请从设置进入')),
      );
    }
    return SimpleScaffold(
      appBar: AppBar(
        title: Text(args.title),
        actions: [
          if (_count > 0)
            IconButton(
              tooltip: '清空',
              onPressed: _onClear,
              icon: const Icon(Icons.delete_sweep_outlined),
            ),
        ],
      ),
      body: _count == 0 ? _buildEmpty(theme, args) : _buildList(theme, args),
    );
  }

  Widget _buildList(ThemeData theme, BanWordArgs args) {
    final hintStyle = TextStyle(
      fontSize: 13,
      color: theme.colorScheme.outline,
    );
    final maxChipWidth = MediaQuery.sizeOf(context).width - 48;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('点击删除，长按编辑', style: hintStyle),
              Text('共 $_count 条', style: hintStyle),
            ],
          ),
        ),
        if (args.scope != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
            child: Text(
              '作用域：${args.scope}',
              style: TextStyle(
                fontSize: 12,
                color: theme.colorScheme.outline,
              ),
            ),
          ),
        if (_regex.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Row(
              children: [
                Icon(
                  Icons.code,
                  size: 15,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '彩色标签为正则，${_regex.length} 条',
                    style: TextStyle(
                      fontSize: 12,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: _onBatchEditRegex,
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    visualDensity: VisualDensity.compact,
                  ),
                  child: const Text('批量编辑', style: TextStyle(fontSize: 12)),
                ),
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
                ..._plain.map(
                  (e) => _buildChip(
                    theme,
                    e,
                    maxChipWidth,
                    isRegex: false,
                    isGlobal: _globalPlain.contains(e),
                  ),
                ),
                ..._regex.map(
                  (e) => _buildChip(
                    theme,
                    e,
                    maxChipWidth,
                    isRegex: true,
                    isGlobal: _globalRegex.contains(e),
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
            bottom: MediaQuery.viewPaddingOf(context).bottom + 10,
          ),
          child: FilledButton.tonal(
            onPressed: _onAdd,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [const Icon(Icons.add, size: 22), Text(args.addLabel)],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildChip(
    ThemeData theme,
    String word,
    double maxWidth, {
    required bool isRegex,
    required bool isGlobal,
  }) {
    final radius = BorderRadius.circular(26);
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: Material(
        color: isRegex
            ? theme.colorScheme.secondaryContainer
            : theme.colorScheme.onInverseSurface,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          // 全站词：红框 + 红色「全站」标
          side: isGlobal
              ? BorderSide(color: theme.colorScheme.error, width: 1.5)
              : BorderSide.none,
        ),
        child: InkWell(
          onTap: () => _onDelete(word, isRegex: isRegex),
          onLongPress: () =>
              _onEdit(word, isRegex: isRegex, isGlobal: isGlobal),
          borderRadius: radius,
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: isGlobal ? 14 : 18,
              vertical: 10,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    word,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 16,
                      color: isRegex
                          ? theme.colorScheme.onSecondaryContainer
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                if (isGlobal) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.error,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '全站',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        height: 1.4,
                        color: theme.colorScheme.onError,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEmpty(ThemeData theme, BanWordArgs args) {
    return Align(
      alignment: const Alignment(0, -0.5),
      child: Column(
        spacing: 6,
        mainAxisSize: MainAxisSize.min,
        children: [
          Image.asset(
            Assets.illustration,
            height: 156,
            fit: BoxFit.contain,
          ),
          Text(
            args.emptyTitle,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
            ),
          ),
          Text(args.emptyDesc),
          if (args.scope != null)
            Text(
              '作用域：${args.scope}',
              style: TextStyle(
                fontSize: 12,
                color: theme.colorScheme.outline,
              ),
            ),
          const SizedBox(height: 6),
          FilledButton.tonal(
            onPressed: _onAdd,
            style: FilledButton.styleFrom(
              visualDensity: VisualDensity.compact,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [const Icon(Icons.add, size: 22), Text(args.addLabel)],
            ),
          ),
        ],
      ),
    );
  }
}
