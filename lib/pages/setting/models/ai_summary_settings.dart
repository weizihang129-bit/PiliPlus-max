import 'package:PiliPlus/pages/setting/models/model.dart';
import 'package:PiliPlus/services/ai_summary_service.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// B 站官方 AI 总结只覆盖一部分视频（实测约两成，且长视频、敏感题材常直接返回
/// `data.code=-1`）。这里提供「官方拿不到时用自己配的模型生成」的兜底开关。
///
/// 只新增设置项，所有历史 `SettingBoxKey` 保持不变，升级不丢配置。
final List<SettingsModel> aiSettings = [
  const SwitchModel(
    title: '启用本地 AI 总结',
    subtitle:
        '官方没有总结时，用你自己配置的模型生成。'
        '会先复用官方内嵌字幕，其次读视频字幕轨，都没有才转写音频。'
        '默认关闭；关闭时行为与之前完全一致。',
    leading: Icon(Icons.auto_awesome_outlined),
    setKey: SettingBoxKey.aiSummaryEnabled,
    defaultVal: false,
  ),
  NormalModel(
    leading: const Icon(Icons.link_outlined),
    title: '接口地址',
    getSubtitle: () {
      final v = Pref.aiSummaryBaseUrl.trim();
      return v.isEmpty
          ? '默认 ${AiSummaryService.defaultBaseUrl}（OpenAI 兼容接口）'
          : v;
    },
    onTap: (context, setState) => _editText(
      context,
      setState,
      title: '接口地址',
      subtitle: '兼容 OpenAI 的服务地址，通常以 /v1 结尾',
      key: SettingBoxKey.aiSummaryBaseUrl,
      defaultValue: Pref.aiSummaryBaseUrl,
      hint: AiSummaryService.defaultBaseUrl,
    ),
  ),
  NormalModel(
    leading: const Icon(Icons.key_outlined),
    title: 'API Key',
    getSubtitle: () {
      final v = Pref.aiSummaryApiKey.trim();
      if (v.isEmpty) return '未填写，本地总结无法工作';
      final masked = v.length <= 8
          ? '****'
          : '${v.substring(0, 4)}****${v.substring(v.length - 4)}';
      return '已填写：$masked（仅存本机，不上传）';
    },
    onTap: (context, setState) => _editText(
      context,
      setState,
      title: 'API Key',
      subtitle: '只保存在本机设置里，不会发到任何第三方（除你配置的服务商）',
      key: SettingBoxKey.aiSummaryApiKey,
      defaultValue: Pref.aiSummaryApiKey,
      obscure: true,
    ),
  ),
  NormalModel(
    leading: const Icon(Icons.psychology_outlined),
    title: '摘要模型',
    getSubtitle: () {
      final v = Pref.aiSummaryModel.trim();
      return v.isEmpty ? '默认 ${AiSummaryService.defaultModel}' : v;
    },
    onTap: (context, setState) => _editText(
      context,
      setState,
      title: '摘要模型',
      subtitle: '填服务商提供的模型名，例如 deepseek-ai/DeepSeek-V3',
      key: SettingBoxKey.aiSummaryModel,
      defaultValue: Pref.aiSummaryModel,
      hint: AiSummaryService.defaultModel,
    ),
  ),
  NormalModel(
    leading: const Icon(Icons.graphic_eq_outlined),
    title: '语音转写模型',
    getSubtitle: () {
      final v = Pref.aiSummaryAsrModel.trim();
      return '${v.isEmpty ? AiSummaryService.defaultAsrModel : v}'
          '\n无字幕时才会用到，会把音轨上传到服务商';
    },
    onTap: (context, setState) => _editText(
      context,
      setState,
      title: '语音转写模型',
      subtitle: '兼容 OpenAI /audio/transcriptions 的模型名',
      key: SettingBoxKey.aiSummaryAsrModel,
      defaultValue: Pref.aiSummaryAsrModel,
      hint: AiSummaryService.defaultAsrModel,
    ),
  ),
  const SwitchModel(
    title: '仅 Wi-Fi 下转写',
    subtitle: '无字幕视频要上传音轨（约 20MB/40 分钟），默认只在 Wi-Fi 下做',
    leading: Icon(Icons.wifi_outlined),
    setKey: SettingBoxKey.aiSummaryWifiOnly,
    defaultVal: true,
  ),
  NormalModel(
    leading: const Icon(Icons.wifi_tethering_outlined),
    title: '测试连接',
    subtitle: '发一条极短请求，验证地址、Key、模型名是否可用',
    onTap: (context, setState) async {
      SmartDialog.showLoading(msg: '正在测试');
      final msg = await AiSummaryService.testConnection();
      SmartDialog.dismiss();
      SmartDialog.showToast(msg);
    },
  ),
  NormalModel(
    leading: const Icon(Icons.delete_sweep_outlined),
    title: '清除本地生成的总结',
    getSubtitle: () => '当前缓存 ${AiSummaryService.cacheCount} 条',
    onTap: (context, setState) async {
      final cleared = await AiSummaryService.clearCache();
      if (context.mounted) setState();
      SmartDialog.showToast(cleared ? '已清除' : '未能清除全部总结，请重试');
    },
  ),
];

Future<void> _editText(
  BuildContext context,
  VoidCallback setState, {
  required String title,
  required String subtitle,
  required String key,
  required String defaultValue,
  String? hint,
  bool obscure = false,
}) async {
  final controller = TextEditingController(text: defaultValue);
  final result = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            subtitle,
            style: TextStyle(
              fontSize: 12,
              color: ColorScheme.of(context).outline,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: controller,
            autofocus: true,
            obscureText: obscure,
            enableSuggestions: !obscure,
            autocorrect: false,
            inputFormatters: obscure
                ? null
                : [FilteringTextInputFormatter.deny(RegExp(r'\s'))],
            decoration: InputDecoration(hintText: hint),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: Get.back,
          child: Text(
            '取消',
            style: TextStyle(color: ColorScheme.of(context).outline),
          ),
        ),
        TextButton(
          onPressed: () => Get.back(result: controller.text.trim()),
          child: const Text('确定'),
        ),
      ],
    ),
  );
  if (result == null) return;
  if (result.isEmpty) {
    await GStorage.setting.delete(key);
  } else {
    await GStorage.setting.put(key, result);
  }
  setState();
}
