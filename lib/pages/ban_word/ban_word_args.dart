import 'package:material_ui/material_ui.dart';

/// 通用关键词标签页的入参
///
/// 四个关键词过滤入口（评论 / 标题 / 分区 / 动态）共用同一个页面，
/// 差异全部通过本类传入，避免复制四份 UI。
class BanWordArgs {
  final String title;
  final String key;
  final ValueChanged<RegExp> onChanged;

  /// 作用域说明，如「推荐、热门、分区、相关视频」
  final String? scope;

  /// 是否显示「全站屏蔽」按钮（仅标题、分区两页为 true；
  /// 评论、动态两页原本就只作用于各自场景，不显示）
  final bool supportGlobal;

  /// 添加按钮与弹层标题文案
  final String addLabel;
  final String emptyTitle;
  final String emptyDesc;
  final String hint;

  /// 数量上限（只限制新增，不裁剪已有数据）
  final int limit;

  /// 单条最大长度
  final int charLimit;

  const BanWordArgs({
    required this.title,
    required this.key,
    required this.onChanged,
    this.scope,
    this.supportGlobal = false,
    this.addLabel = '添加关键词',
    this.emptyTitle = '还未添加关键词',
    this.emptyDesc = '添加后，包含该关键词的内容将不再展示',
    this.hint = '请输入关键词',
    this.limit = 100,
    this.charLimit = 20,
  });
}
