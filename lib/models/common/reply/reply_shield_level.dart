/// 评论等级屏蔽档位
///
/// [value] 语义：**低于该等级的用户评论不显示**，`0` 表示关闭。
/// 例如 `value = 3` 表示屏蔽 LV0–LV2，只保留 LV3 及以上。
enum ReplyShieldLevel {
  off(0, '不过滤任何等级'),
  lv0(1, '未答题 / 新注册账号的评论不显示'),
  lv01(2, '保留 LV2 及以上'),
  lv02(3, '保留 LV3 及以上'),
  lv03(4, '保留 LV4 及以上'),
  lv04(5, '保留 LV5 及以上'),
  lv05(6, '只显示 LV6 满级用户评论');

  const ReplyShieldLevel(this.value, this.desc);

  final int value;
  final String desc;

  /// 档位标题，如「关闭」「屏蔽 LV0」「屏蔽 LV0–2」
  String get title {
    if (value == 0) return '关闭';
    final maxBlocked = value - 1;
    return maxBlocked == 0 ? '屏蔽 LV0' : '屏蔽 LV0–$maxBlocked';
  }

  static ReplyShieldLevel of(int? value) {
    if (value == null || value <= 0) return off;
    return values.firstWhere(
      (e) => e.value == value,
      orElse: () => off,
    );
  }
}
