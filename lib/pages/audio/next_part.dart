int? nextAudioPartIndex<T, K>(List<T> parts, K? current, K Function(T) id) {
  if (current == null) return null;
  final index = parts.indexWhere((item) => id(item) == current);
  return index >= 0 && index + 1 < parts.length ? index + 1 : null;
}
