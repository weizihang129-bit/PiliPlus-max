import 'dart:convert';

import 'package:PiliPlus/http/danmaku_block.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/common/ban_word_store.dart';
import 'package:PiliPlus/models/common/dm_block_type.dart';
import 'package:PiliPlus/models/user/danmaku_block.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:archive/archive.dart' show getCrc32;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class DanmakuBlockController extends GetxController
    with GetSingleTickerProviderStateMixin {
  late final List<RxList<SimpleRule>> rules = List.generate(
    DmBlockType.values.length,
    (_) => <SimpleRule>[].obs,
  );

  late TabController tabController;

  /// 规则是否已成功从账号拉取。
  ///
  /// Rx 是为了让「添加」按钮在拉取完成前保持禁用：否则用户先添加、
  /// 服务端列表随后 addAll 回填，会出现同名重复标签。
  final RxBool loaded = false.obs;

  /// 拉取失败（非 loaded 且已结束），用于把按钮从「同步中」变成「重试」
  final RxBool loadFailed = false.obs;

  /// 导入评论关键词时的取消标志
  bool _cancelImport = false;

  @override
  void onInit() {
    super.onInit();
    queryDanmakuFilter();
    tabController = TabController(length: 3, vsync: this);
  }

  @override
  void onClose() {
    tabController.dispose();
    super.onClose();
  }

  Future<void> queryDanmakuFilter() async {
    loadFailed.value = false;
    SmartDialog.showLoading(msg: '正在同步弹幕屏蔽规则……');
    final result = await DanmakuFilterHttp.danmakuFilter();
    SmartDialog.dismiss();
    if (result case Success(:final response)) {
      // 清空空列表可避免重试时叠加重复项
      rules[0].clear();
      rules[1].clear();
      rules[2].clear();
      rules[0].addAll(response.rule);
      rules[1].addAll(response.rule1);
      rules[2].addAll(response.rule2);
      loaded.value = true;
      if (response.toast case final toast?) {
        SmartDialog.showToast(toast);
      }
    } else {
      loadFailed.value = true;
      result.toast();
    }
  }

  /// 删除一条账号规则；返回是否成功，供「先加后删」判断
  Future<bool> danmakuFilterDel(int tabIndex, int itemIndex, int id) async {
    SmartDialog.showLoading(msg: '正在删除弹幕屏蔽规则……');
    final res = await DanmakuFilterHttp.danmakuFilterDel(ids: id);
    SmartDialog.dismiss();
    if (res.isSuccess) {
      if (tabIndex < rules.length && itemIndex < rules[tabIndex].length) {
        rules[tabIndex].removeAt(itemIndex);
      }
      SmartDialog.showToast('删除成功');
      return true;
    }
    res.toast();
    return false;
  }

  /// 新增一条账号规则；返回是否成功，供「先加后删」判断
  Future<bool> danmakuFilterAdd({
    required String filter,
    required int type,
  }) async {
    if (type == 2) {
      filter = getCrc32(ascii.encode(filter), 0).toRadixString(16);
    }
    SmartDialog.showLoading(msg: '正在添加弹幕屏蔽规则……');
    final res = await DanmakuFilterHttp.danmakuFilterAdd(
      filter: filter,
      type: type,
    );
    SmartDialog.dismiss();
    if (res case Success(:final response)) {
      rules[type].add(response);
      SmartDialog.showToast('添加成功');
      return true;
    }
    res.toast();
    return false;
  }

  void cancelImport() => _cancelImport = true;

  /// 把「评论关键词过滤」的普通词逐条写入 B 站账号的弹幕屏蔽（type=0）
  ///
  /// 已存在于账号规则里的词会跳过；串行 + 间隔 260ms，避免触发风控。
  /// 支持中途停止，页面销毁后立即中断，不再往已释放的 RxList 写入。
  Future<void> importReplyWords() async {
    final words = BanWordStore.load(
      SettingBoxKey.banWordForReply,
    ).plain.where((e) => e.isNotEmpty).toList();
    if (words.isEmpty) {
      SmartDialog.showToast('评论关键词过滤里还没有词');
      return;
    }
    final exist = rules[0].map((e) => e.filter).toSet();
    final todo = words.where((e) => !exist.contains(e)).toList();
    if (todo.isEmpty) {
      SmartDialog.showToast('这 ${words.length} 个词已在弹幕屏蔽中');
      return;
    }

    _cancelImport = false;
    final progress = 0.obs;

    SmartDialog.show(
      clickMaskDismiss: false,
      builder: (_) => Obx(
        () => Card(
          margin: const EdgeInsets.symmetric(horizontal: 40),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('同步到 B 站账号 ${progress.value}/${todo.length}'),
                const SizedBox(height: 10),
                LinearProgressIndicator(value: progress.value / todo.length),
                TextButton(
                  onPressed: cancelImport,
                  child: const Text('停止'),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    var ok = 0;
    var fail = 0;
    for (var i = 0; i < todo.length; i++) {
      if (_cancelImport || isClosed) break;
      progress.value = i + 1;
      final res = await DanmakuFilterHttp.danmakuFilterAdd(
        filter: todo[i],
        type: 0,
      );
      if (res case Success(:final response)) {
        rules[0].add(response);
        ok++;
      } else {
        fail++;
      }
      if (_cancelImport || isClosed) break;
      await Future<void>.delayed(const Duration(milliseconds: 260));
    }

    SmartDialog.dismiss();
    if (isClosed) return;
    SmartDialog.showToast(
      _cancelImport
          ? '已停止：新增 $ok 条，剩余未同步'
          : '同步完成：新增 $ok 条${fail > 0 ? "，失败 $fail 条（可能已达账号上限）" : ""}',
    );
  }
}
