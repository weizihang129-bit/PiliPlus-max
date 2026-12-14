import 'package:PiliPlus/models/dynamics/result.dart' show DynamicItemModel;

/// 把「UP 置顶」的动态从列表首位归位到它自己的发布时间位置。
///
/// 背景：`feed/space`（空间动态流）会把 UP 置顶的那条固定放在 `items[0]`，
/// 并下发 `module_tag.text = "置顶"`。实测 `module_author.is_top` 在该接口里
/// 恒为 `false`，只有 `module_tag` 可靠。
///
/// 本项目要求动态列表恒为「按发布时间由新到旧」，因此这里：
/// 1. 扫描整页找带置顶标记的条目（不依赖「一定在首位」这个假设）；
/// 2. 清掉置顶标记（`moduleTag` / `isTop`），避免 UI 继续显示「置顶」；
/// 3. 按 `pubTs` 遍历找插入点放回去。
///
/// 不用 `List.sort`：它不稳定，同秒发布的两条会被打乱。
///
/// **只在第一页刷新时调用**；翻页数据原样追加，不要重排。
///
/// 返回被归位的条数，便于调试。
int normalizeDynamicsTopPin(List<DynamicItemModel>? items) {
  if (items == null || items.length < 2) return 0;

  final pinnedIndexes = <int>[];
  for (var i = 0; i < items.length; i++) {
    final modules = items[i].modules;
    if (modules.moduleAuthor?.isTop == true ||
        modules.moduleTag?.text?.trim() == '置顶') {
      pinnedIndexes.add(i);
    }
  }
  if (pinnedIndexes.isEmpty) return 0;

  // 从后往前摘，索引不会错位；摘的同时清标记
  final pinned = <DynamicItemModel>[];
  for (final i in pinnedIndexes.reversed) {
    final item = items.removeAt(i);
    item.modules
      ..moduleTag = null
      ..moduleAuthor?.isTop = false;
    pinned.add(item);
  }

  for (final item in pinned.reversed) {
    final ts = item.modules.moduleAuthor?.pubTs ?? 0;
    if (ts <= 0) {
      // 时间缺失时放回最前（它原本就在最前），不甩到列表末尾
      items.insert(0, item);
      continue;
    }
    var index = 0;
    while (index < items.length &&
        (items[index].modules.moduleAuthor?.pubTs ?? 0) > ts) {
      index++;
    }
    items.insert(index, item);
  }
  return pinned.length;
}
