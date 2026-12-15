import 'package:PiliPlus/models/common/ban_word_store.dart';
import 'package:PiliPlus/utils/storage_key.dart';

/// 全站屏蔽：把「标题关键词过滤」与「分区关键词过滤」两个词库里
/// 勾了「全站」的词（普通词 + 正则）合并成一个运行时 RegExp。
///
/// 命中后整条内容在所有刷视频的入口隐藏：首页推荐、热门、排行榜、
/// 相关推荐、每周必看、入站必刷、搜索、UP 主主页投稿、动态。
/// 优先级高于「已关注 UP 豁免」（完全屏蔽）。
abstract final class GlobalBanFilter {
  static RegExp _regExp = _build();
  static bool get enabled => _regExp.pattern.isNotEmpty;
  static RegExp get regExp => _regExp;

  static RegExp _build() {
    final parts = <String>[];
    for (final key in const [
      SettingBoxKey.banWordForRecommend,
      SettingBoxKey.banWordForZone,
    ]) {
      final set = BanWordStore.load(key);
      for (final w in set.globalPlain) {
        if (w.isNotEmpty) parts.add(RegExp.escape(w));
      }
      for (final r in set.globalRegex) {
        if (r.isEmpty) continue;
        try {
          RegExp(r);
          parts.add('(?:$r)');
        } on FormatException {
          // 保存时已校验；这里兜底跳过坏正则，不影响其它规则生效
        }
      }
    }
    if (parts.isEmpty) return RegExp('');
    return RegExp(parts.join('|'), caseSensitive: false);
  }

  /// 词库提交改动后刷新（由 BanWordPage._commit 调用）
  static void reload() {
    _regExp = _build();
  }

  static bool matches(String? text) =>
      enabled && text != null && text.isNotEmpty && _regExp.hasMatch(text);

  static bool matchesAny(Iterable<String?> texts) {
    if (!enabled) return false;
    for (final t in texts) {
      if (t != null && t.isNotEmpty && _regExp.hasMatch(t)) return true;
    }
    return false;
  }
}
