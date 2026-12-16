import 'dart:math';

/// 下拉刷新动画样式（存的是下标，增删只能往后追加）
class RefreshAnimStyle {
  const RefreshAnimStyle._();

  /// 原版白色圆盘 + 主题色箭头
  static const int defaultCircle = 0;

  /// 每次刷新随机一款
  static const int random = 10;

  /// 主题装扮接管（不落盘；皮肤激活时由 RefreshIndicator 内部指定）
  static const int skinLinked = 100;

  /// 可选动画款数（1..9）
  static const int count = 9;

  static const List<String> names = <String>[
    '默认圆环（原版）',
    'A · 魔法阵 · 星环',
    'B · 樱花缭绕',
    'C · 霓虹脉冲',
    'D · 喵喵转圈',
    'E · 水波涟漪',
    'F · 烟花绽放',
    'H · 像素小电视',
    'I · 银河星涡',
    'K · 机甲能量核',
    '随机（每次刷新随机一款）',
  ];

  static const List<String> descriptions = <String>[
    '原版白色圆盘 + 主题色箭头，保持上游样式',
    '二次元：双层旋转魔法阵（六芒星 + 刻度符文环 + 中心光核），青→紫→粉流光描边，外圈樱瓣与星屑环绕；完成时爆闪扩散。',
    '和风唯美：五瓣樱花随下拉绽放，粉白渐变 + 金色花蕊；刷新时匀速旋转、外圈花瓣螺旋环绕飘落，完成时花瓣散开。',
    '绚丽赛博：两道反向彗星光弧（青→品红流光）+ 扩散涟漪，下拉时弧长随进度增长，刷新时高速对转，深色下最出彩。',
    '萌系二次元：奶油小猫头，下拉睁大眼竖耳朵，刷新开心眯眼摇头晃脑、星星快转，完成时爱心迸发。',
    '清爽玻璃：三层半透明液态水球反向旋转、边缘波浪起伏，外圈水珠环绕，完成时水花四溅，浅色深色都耐看。',
    '庆典绚丽：金色进度环蓄力，刷新时三处爆点轮流炸开多色烟花，完成时终场大烟花盛放并带重力下坠。',
    '复古萌趣：奶油色小电视，像素均衡器随进度跳动、屏幕扫光、天线闪灯、外圈像素星环绕；刷新时蹦跳摇摆，完成时屏幕亮起像素爱心并向外迸发。',
    '璀璨宇宙：倾斜视角三旋臂星系旋转，中心星系核带十字星芒，外圈虚线轨道上有一颗带环行星；刷新时流星划过，完成时超新星爆闪、星屑四射。',
    '硬核科技：琥珀×青双色六边形能量核 + 旋转装甲框 + 外圈 12 格充能刻度随下拉点亮；刷新时机械环反转、电弧跳动，完成时六边形冲击波与菱形碎片。',
    '每次下拉从 A–F、H、I、K 九款中随机挑选一款',
  ];

  static String nameOf(int index) =>
      (index >= 0 && index < names.length) ? names[index] : names[0];

  static String descOf(int index) =>
      (index >= 0 && index < descriptions.length)
          ? descriptions[index]
          : descriptions[0];

  /// 把存储值解析成实际要画的款式（处理随机）
  static int resolve(int stored) {
    if (stored == random) {
      return 1 + _rng.nextInt(count);
    }
    if (stored < 0) return defaultCircle;
    if (stored >= random) return defaultCircle;
    return stored;
  }

  static final Random _rng = Random();
}
