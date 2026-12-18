import 'package:PiliPlus/models/theme_skin.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Map<String, dynamic> _variant(String mode) => {
  'color_mode': mode,
  'color': mode == 'dark' ? '#e6faf5' : '#143430',
  'color_second_page': mode == 'dark' ? '#0d1b1d' : '#edf9f5',
  'card_color': mode == 'dark' ? 'rgba(255,255,255,.08)' : '#ffffff',
  'sub_color': 'rgba(20,52,48,.58)',
  'tail_color': mode == 'dark' ? '#8fd8cf' : '#1b7d76',
  'tail_color_selected': mode == 'dark' ? '#45cdbf' : '#2fb9ae',
  'accent2': '#8fe6dd',
  'deep': '#1b7d76',
  'search_bg': 'rgba(255,255,255,.88)',
  'search_fg': '#1d423d',
  'search_hole': 'rgba(20,52,48,.42)',
  'preview': 'preview_$mode.jpg',
  'cover': 'cover_$mode.jpg',
  'head_bg': mode == 'dark' ? 'head_bg_dark.jpg' : 'head_bg.jpg',
  'dyn_head_bg': mode == 'dark' ? 'dyn_head_bg_dark.jpg' : 'dyn_head_bg.jpg',
  'mine_head_bg': mode == 'dark' ? 'mine_head_bg_dark.jpg' : 'mine_head_bg.jpg',
  'tail_bg': mode == 'dark' ? 'tail_bg_dark.jpg' : 'tail_bg.jpg',
  'refresh': {
    'motif': 'soda',
    'accent': mode == 'dark' ? '#3fc9bb' : '#2fb9ae',
    'accent2': '#ff7fb2',
    'soft': '#fff3c9',
  },
};

Map<String, dynamic> _dualJson() => {
  'id': 'miku',
  'name': '初音未来',
  'en': 'Hatsune Miku',
  'mood': '苍绿青音',
  'credit': 'test',
  'dual_mode': true,
  'tail_icon_mode': 'img',
  'tail_icon_ani': false,
  'tail_icon_main': 'tail_icon_main.png',
  'tail_icon_dynamic': 'tail_icon_dynamic.png',
  'tail_icon_myself': 'tail_icon_myself.png',
  'preview': 'preview_light.jpg',
  'light': _variant('light'),
  'dark': _variant('dark'),
};

void main() {
  test('dual-mode skin.json yields light and dark variants', () {
    final json = _dualJson();
    expect(ThemeSkin.isDualJson(json), isTrue);

    final light = ThemeSkin.fromJson(
      json,
      basePath: 'assets/theme_skins/miku',
      dark: false,
    );
    final dark = ThemeSkin.fromJson(
      json,
      basePath: 'assets/theme_skins/miku',
      dark: true,
    );

    expect(light.id, 'miku');
    expect(dark.id, 'miku');
    expect(light.name, dark.name);
    expect(light.mood, '苍绿青音');
    expect(light.isDark, isFalse);
    expect(dark.isDark, isTrue);

    expect(light.bg, const Color(0xFFEDF9F5));
    expect(dark.bg, const Color(0xFF0D1B1D));
    expect(light.fg, const Color(0xFF143430));
    expect(dark.fg, const Color(0xFFE6FAF5));
    expect(light.tailSelected, const Color(0xFF2FB9AE));
    expect(dark.tailSelected, const Color(0xFF45CDBF));
    expect(light.colorScheme.brightness, Brightness.light);
    expect(dark.colorScheme.brightness, Brightness.dark);

    expect(light.preview, 'assets/theme_skins/miku/preview_light.jpg');
    expect(dark.preview, 'assets/theme_skins/miku/preview_dark.jpg');
    expect(light.cover, 'assets/theme_skins/miku/cover_light.jpg');
    expect(dark.cover, 'assets/theme_skins/miku/cover_dark.jpg');
    expect(light.headBg, 'assets/theme_skins/miku/head_bg.jpg');
    expect(dark.headBg, 'assets/theme_skins/miku/head_bg_dark.jpg');
    expect(light.mineHeadBg, 'assets/theme_skins/miku/mine_head_bg.jpg');
    expect(dark.mineHeadBg, 'assets/theme_skins/miku/mine_head_bg_dark.jpg');
    expect(light.tailBg, 'assets/theme_skins/miku/tail_bg.jpg');
    expect(dark.tailBg, 'assets/theme_skins/miku/tail_bg_dark.jpg');
    expect(dark.iconMain, 'assets/theme_skins/miku/tail_icon_main.png');

    expect(light.refresh?['motif'], 'soda');
    expect(dark.refresh?['accent'], '#3fc9bb');
  });

  test('legacy flat skin.json still parses without variant blocks', () {
    // 旧单形态皮肤没有 cover 字段：应回退为 null，由页面回退 preview。
    final flat = <String, dynamic>{
      ..._variant('dark'),
      'id': 'legacy',
      'name': 'Legacy',
      'en': 'Legacy',
      'mood': '旧皮肤',
      'credit': '',
      'tail_icon_main': 'tail_icon_main.png',
      'tail_icon_dynamic': 'tail_icon_dynamic.png',
      'tail_icon_myself': 'tail_icon_myself.png',
    }..remove('cover');
    expect(ThemeSkin.isDualJson(flat), isFalse);
    final skin = ThemeSkin.fromJson(
      flat,
      basePath: 'assets/theme_skins/legacy',
    );
    expect(skin.id, 'legacy');
    expect(skin.isDark, isTrue);
    expect(skin.bg, const Color(0xFF0D1B1D));
    expect(skin.preview, 'assets/theme_skins/legacy/preview_dark.jpg');
    expect(skin.cover, isNull);
    expect(skin.cardColor, isNot(const Color(0xFFFFFFFF)));
  });

  test('missing variant block degrades to top-level fields', () {
    final json = <String, dynamic>{..._variant('light'), 'id': 'only'};
    final dark = ThemeSkin.fromJson(
      json,
      basePath: 'assets/theme_skins/only',
      dark: true,
    );
    expect(dark.id, 'only');
    expect(dark.isDark, isFalse);
  });
}
