/// 「哔哩发评反诈」只需要用于身份校验的登录 Cookie，避免把其它跟踪/设备 Cookie 一并交给第三方应用。
const Set<String> kAntifraudCookieAllowlist = {
  'SESSDATA',
  'bili_jct',
  'DedeUserID',
  'DedeUserID__ckMd5',
};

String buildAntifraudCookie(Map<String, dynamic> cookies) {
  final parts = <String>[];
  for (final name in kAntifraudCookieAllowlist) {
    final value = cookies[name];
    if (value == null) continue;
    final text = value.toString();
    if (text.isEmpty) continue;
    parts.add('$name=$text');
  }
  return parts.join(';');
}
