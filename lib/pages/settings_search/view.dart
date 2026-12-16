import 'package:PiliPlus/common/widgets/loading_widget/http_error.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/common/widgets/view_insets_safe_area.dart';
import 'package:PiliPlus/common/widgets/view_sliver_safe_area.dart';
import 'package:PiliPlus/models/common/setting_type.dart';
import 'package:PiliPlus/pages/search/controller.dart' show DebounceStreamState;
import 'package:PiliPlus/pages/setting/models/model.dart';
import 'package:PiliPlus/utils/grid.dart';
import 'package:PiliPlus/utils/waterfall.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class SettingsSearchPage extends StatefulWidget {
  const SettingsSearchPage({super.key});

  @override
  State<SettingsSearchPage> createState() => _SettingsSearchPageState();
}

class _SearchEntry {
  const _SearchEntry(this.model, this.path);

  final SettingsModel model;
  final String path;
}

class _SettingsSearchPageState
    extends DebounceStreamState<SettingsSearchPage, String> {
  final _textEditingController = TextEditingController();
  final RxList<_SearchEntry> _list = <_SearchEntry>[].obs;

  /// 搜索池：设置项 + 打开路径（「设置 › 分组」；屏蔽设置带页内小节为三级）。
  /// 顺序与原先平铺的 11 个列表保持一致。
  late final List<_SearchEntry> _entries = _buildEntries();

  List<_SearchEntry> _buildEntries() {
    final entries = <_SearchEntry>[];
    void addType(SettingType type) {
      final base = '设置 › ${type.title}';
      String? section;
      for (final model in type.settings) {
        if (model.isSection) {
          // 页内小节标题不是可点的设置项：不进搜索结果，只作为路径段
          section = model.effectiveTitle;
          continue;
        }
        entries.add(
          _SearchEntry(model, section == null ? base : '$base › $section'),
        );
      }
    }

    const order = [
      SettingType.extraSetting,
      SettingType.dmSetting,
      SettingType.replySetting,
      SettingType.dynSetting,
      SettingType.aiSetting,
      SettingType.privacySetting,
      SettingType.banSetting,
      SettingType.recommendSetting,
      SettingType.videoSetting,
      SettingType.playSetting,
      SettingType.styleSetting,
    ];
    for (final type in order) {
      addType(type);
    }
    return entries;
  }

  @override
  void onValueChanged(String value) {
    if (value.isEmpty) {
      _list.clear();
    } else {
      value = value.toLowerCase();
      _list.value = _entries
          .where(
            (entry) =>
                entry.model.effectiveTitle.toLowerCase().contains(value) ||
                entry.model.effectiveSubtitle?.toLowerCase().contains(value) ==
                    true,
          )
          .toList();
    }
  }

  @override
  void dispose() {
    _textEditingController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SimpleScaffold(
      appBar: AppBar(
        actions: [
          IconButton(
            onPressed: () {
              if (_textEditingController.text.isNotEmpty) {
                _textEditingController.clear();
                _list.clear();
              } else {
                Get.back();
              }
            },
            icon: const Icon(Icons.clear),
          ),
          const SizedBox(width: 10),
        ],
        title: TextField(
          autofocus: true,
          controller: _textEditingController,
          textAlignVertical: TextAlignVertical.center,
          onChanged: ctr!.add,
          decoration: const InputDecoration(
            isDense: true,
            hintText: '搜索',
            visualDensity: .standard,
            border: InputBorder.none,
          ),
        ),
      ),
      body: ViewInsetsSafeArea(
        child: CustomScrollView(
          slivers: [
            ViewSliverSafeArea(
              sliver: Obx(
                () => _list.isEmpty
                    ? const HttpError()
                    : SliverMasonryGrid(
                        gridDelegate: gridDelegate,
                        delegate: SliverChildBuilderDelegate(
                          (context, index) =>
                              _SearchResultItem(entry: _list[index]),
                          childCount: _list.length,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  late final gridDelegate = SliverSimpleGridDelegateWithMaxCrossAxisExtent_(
    maxCrossAxisExtent: Grid.smallCardWidth * 2,
  );
}

/// 搜索结果条目：原设置项 widget 不变，正下方补一行小字「↳ 打开路径」。
class _SearchResultItem extends StatelessWidget {
  const _SearchResultItem({required this.entry});

  final _SearchEntry entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.outline.withValues(alpha: 0.9);
    final hasLeading = switch (entry.model) {
      SplitModel m => m.normalModel.leading != null,
      _ => entry.model.leading != null,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        entry.model.widget,
        Padding(
          padding: EdgeInsetsDirectional.only(
            start: hasLeading ? 56 : 16,
            end: 24,
            bottom: 9,
          ),
          child: Row(
            children: [
              Icon(Icons.subdirectory_arrow_right, size: 13, color: color),
              const SizedBox(width: 3),
              Expanded(
                child: Text(
                  entry.path,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 11,
                    height: 1.3,
                    letterSpacing: 0.2,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
