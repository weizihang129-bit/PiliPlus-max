abstract final class HttpString {
  static const String baseUrl = 'https://www.bilibili.com';
  static const String apiBaseUrl = 'https://api.bilibili.com';
  static const String tUrl = 'https://api.vc.bilibili.com';
  static const String appBaseUrl = 'https://app.bilibili.com';
  static const String liveBaseUrl = 'https://api.live.bilibili.com';
  static const String liveTraceBaseUrl = 'https://live-trace.bilibili.com';
  static const String liveUrl = 'https://live.bilibili.com';
  static const String passBaseUrl = 'https://passport.bilibili.com';
  static const String messageBaseUrl = 'https://message.bilibili.com';
  static const String dynamicShareBaseUrl = 'https://t.bilibili.com';
  static const String opusBaseUrl = 'https://www.bilibili.com/opus';
  static const String spaceBaseUrl = 'https://space.bilibili.com';
  static const String accountBaseUrl = 'https://account.bilibili.com';
  static const String mallBaseUrl = 'https://mall.bilibili.com';

  /// 空降助手服务器默认地址。
  /// 原地址 https://www.bsbsb.top 已于 2026-12-04 合规停服（/api/* 至今 404），
  /// 现由同一套后端的 bsb.prts.cc 提供服务；备用站见设置页预设按钮。
  static const String sponsorBlockBaseUrl = 'https://bsb.prts.cc';
  static const String sponsorBlockBackupUrl = 'https://bsb.mugendaimewtype.com';
}

/// `Options.extra` 中的内部请求标记。
abstract final class RequestOptionKey {
  /// 为 true 时，该请求失败不弹全局错误 toast（由调用方自行静默降级）。
  static const String silent = 'silent';
}
