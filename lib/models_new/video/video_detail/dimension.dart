class Dimension {
  int? width;
  int? height;

  bool get hasSize => (width ?? 0) > 0 && (height ?? 0) > 0;

  bool? get cacheWidth {
    if (hasSize) {
      return width! <= height!;
    }
    return null;
  }

  bool get isVertical => hasSize && height! > width!;

  Dimension({this.width, this.height});

  Dimension.fromJson(Map<String, dynamic> json) {
    if (json['rotate'] == 1) {
      width = json['height'] as int?;
      height = json['width'] as int?;
    } else {
      width = json['width'] as int?;
      height = json['height'] as int?;
    }
  }

  @override
  String toString() => 'width: $width, height: $height';
}
