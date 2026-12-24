import 'dart:convert';

/// 关键词过滤规则集：普通词按字面量匹配，正则按用户原样匹配。
///
/// 存储为 JSON：`{"v":3,"plain":["1.5万","C++"],"regex":["^\\d{4,}$"],
/// "globalPlain":["原神"],"globalRegex":[]}`
/// `globalPlain` / `globalRegex` 是 `plain` / `regex` 的子集：带「全站屏蔽」标记的词。
/// v2 数据没有这两个字段，读进来为空，行为与旧版完全一致。
/// 旧数据（`a|b|c` 单串）通过 [BanWordSet.fromLegacy] 一次性迁移。
class BanWordSet {
  const BanWordSet({
    this.plain = const [],
    this.regex = const [],
    this.globalPlain = const [],
    this.globalRegex = const [],
  });

  final List<String> plain;
  final List<String> regex;
  final List<String> globalPlain;
  final List<String> globalRegex;

  static const _version = 3;
  static const empty = BanWordSet();

  bool get isEmpty => plain.isEmpty && regex.isEmpty;
  int get length => plain.length + regex.length;
  bool get hasGlobal => globalPlain.isNotEmpty || globalRegex.isNotEmpty;

  factory BanWordSet.decodeV2(String? raw) {
    if (raw == null || raw.isEmpty) return empty;
    try {
      final map = jsonDecode(raw);
      if (map is! Map<String, dynamic>) return empty;
      List<String> read(String key) =>
          (map[key] as List?)
              ?.whereType<String>()
              .map((e) => e.trim())
              .where((e) => e.isNotEmpty)
              .toList(growable: false) ??
          const [];
      final plain = read('plain');
      final regex = read('regex')
          .map(normalizeRegex)
          .where((e) => e.isNotEmpty)
          .toList(growable: false);
      // 全站标记必须是词库里存在的词；脏数据（词已删、标记还在）直接丢掉
      // 只给有全站标记的词库建索引，保留原标记顺序和重复项。
      List<String> retainKnown(List<String> words, List<String> marked) {
        if (marked.isEmpty) return const [];
        final Iterable<String> known = marked.length == 1
            ? words
            : words.toSet();
        return marked.where(known.contains).toList(growable: false);
      }

      final globalPlain = retainKnown(plain, read('globalPlain'));
      final globalRegex = retainKnown(
        regex,
        read('globalRegex').map(normalizeRegex).toList(growable: false),
      );
      return BanWordSet(
        plain: plain,
        regex: regex,
        globalPlain: globalPlain,
        globalRegex: globalRegex,
      );
    } catch (_) {
      return empty;
    }
  }

  /// 旧版单串：优先按顶层 `|` 拆分（每段独立成一个胶囊），
  /// 含分组/字符类等无法安全拆分时整体作为一条正则。
  ///
  /// 整串根本不是合法正则时（外部导入或极早期脏数据），按普通词处理，
  /// 避免迁移后这条规则被 [buildRegExp] 静默跳过、等于丢配置。
  factory BanWordSet.fromLegacy(String? raw) {
    final s = raw?.trim() ?? '';
    if (s.isEmpty) return empty;
    final parts = _splitTopLevel(s);
    if (!_isValidRegExp(s)) {
      return BanWordSet(plain: parts ?? [s]);
    }
    if (parts != null && parts.every(_isValidRegExp)) {
      return BanWordSet(regex: parts);
    }
    return BanWordSet(regex: [s]);
  }

  String encode() => jsonEncode({
    'v': _version,
    'plain': plain,
    'regex': regex,
    'globalPlain': globalPlain,
    'globalRegex': globalRegex,
  });

  /// 正则条目规范化：去首尾空白；若写成 JS 习惯的 `/表达式/` 外壳则剥掉外壳
  /// （UI 校验与运行时匹配都以剥壳后的表达式为准，避免斜杠被当成字面量）。
  static String normalizeRegex(String raw) {
    var s = raw.trim();
    if (s.length >= 2 && s.startsWith('/') && s.endsWith('/')) {
      final body = s.substring(1, s.length - 1).trim();
      if (body.isNotEmpty) s = body;
    }
    return s;
  }

  /// 运行时 RegExp。[invalid] 会收集语法有误、被跳过的正则，供 UI 提示。
  ///
  /// 空集返回 `RegExp('')`，其 pattern 为空，调用方用
  /// `pattern.isNotEmpty` 判断是否启用，与原有代码一致。
  RegExp buildRegExp({List<String>? invalid}) {
    final parts = <String>[];
    for (final w in plain) {
      if (w.isNotEmpty) parts.add(RegExp.escape(w));
    }
    for (final raw in regex) {
      final r = normalizeRegex(raw);
      if (r.isEmpty) continue;
      try {
        RegExp(r);
        parts.add('(?:$r)');
      } on FormatException {
        invalid?.add(raw);
      }
    }
    if (parts.isEmpty) return RegExp('');
    return RegExp(parts.join('|'), caseSensitive: false);
  }

  BanWordSet copyWith({
    List<String>? plain,
    List<String>? regex,
    List<String>? globalPlain,
    List<String>? globalRegex,
  }) => BanWordSet(
    plain: plain ?? this.plain,
    regex: regex ?? this.regex,
    globalPlain: globalPlain ?? this.globalPlain,
    globalRegex: globalRegex ?? this.globalRegex,
  );

  // 仅在「括号 / 字符类都闭合」时才按顶层 | 拆分，否则返回 null
  static List<String>? _splitTopLevel(String s) {
    final out = <String>[];
    var depth = 0;
    var inClass = false;
    var start = 0;
    for (var i = 0; i < s.length; i++) {
      final c = s[i];
      if (c == '\\') {
        i++; // 跳过被转义的字符，\| \( 之类不参与结构判断
        continue;
      }
      if (inClass) {
        if (c == ']') inClass = false;
        continue;
      }
      if (c == '[') {
        inClass = true;
      } else if (c == '(') {
        depth++;
      } else if (c == ')') {
        if (--depth < 0) return null;
      } else if (c == '|' && depth == 0) {
        out.add(s.substring(start, i).trim());
        start = i + 1;
      }
    }
    if (depth != 0 || inClass) return null;
    out.add(s.substring(start).trim());
    return out.where((e) => e.isNotEmpty).toList();
  }

  static bool _isValidRegExp(String s) {
    try {
      RegExp(s);
      return true;
    } on FormatException {
      return false;
    }
  }
}
