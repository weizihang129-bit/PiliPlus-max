import 'package:PiliPlus/models/common/ban_word_set.dart';
import 'package:PiliPlus/utils/storage.dart';

/// 关键词规则的读写与一次性迁移。
///
/// 新格式写 `<key>V2`，旧 `<key>` 原样冻结不删：
/// - 新版读 V2；V2 不存在时读旧值迁移，然后写 V2
/// - 回滚到旧版本时仍读旧 key，配置不会坏、也不会因为 JSON 被当正则解析而崩
abstract final class BanWordStore {
  static String v2Key(String key) => '${key}V2';

  static BanWordSet load(String key) {
    final box = GStorage.setting;
    final v2 = v2Key(key);
    if (box.containsKey(v2)) {
      return BanWordSet.decodeV2(box.get(v2) as String?);
    }
    final migrated = BanWordSet.fromLegacy(box.get(key, defaultValue: ''));
    box.put(v2, migrated.encode());
    return migrated;
  }

  static void save(String key, BanWordSet set) {
    GStorage.setting.put(v2Key(key), set.encode());
  }
}
