class Emoticon {
  final int? perm;
  final String? unlockShowText;
  bool get canSend => perm != 0;
  String? emoji;
  String? url;
  int? width;
  int? height;
  String? emoticonUnique;

  Emoticon({
    this.perm,
    this.unlockShowText,
    this.emoji,
    this.url,
    this.width,
    this.height,
    this.emoticonUnique,
  });

  factory Emoticon.fromJson(Map<String, dynamic> json) => Emoticon(
    perm: int.tryParse(json['perm'].toString()),
    unlockShowText: json['unlock_show_text'] as String?,
    emoji: json['emoji'] as String?,
    url: json['url'] as String?,
    width: json['width'] as int?,
    height: json['height'] as int?,
    emoticonUnique: json['emoticon_unique'] as String?,
  );
}
