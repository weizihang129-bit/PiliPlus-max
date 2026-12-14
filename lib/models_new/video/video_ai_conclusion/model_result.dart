import 'package:PiliPlus/models_new/video/video_ai_conclusion/outline.dart';

class AiConclusionResult {
  String? summary;
  List<Outline>? outline;

  /// 非官方来源时的标注文案（如「本地模型」），官方总结保持 null。
  String? sourceLabel;

  AiConclusionResult({
    this.summary,
    this.outline,
    this.sourceLabel,
  });

  factory AiConclusionResult.fromJson(Map<String, dynamic> json) =>
      AiConclusionResult(
        summary: json['summary'] as String?,
        outline: (json['outline'] as List<dynamic>?)
            ?.map((e) => Outline.fromJson(e as Map<String, dynamic>))
            .toList(),
        sourceLabel: json['_src'] as String?,
      );
}
