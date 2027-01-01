import 'dart:ui';

bool allowPlayerScaleStart(
  Offset point,
  Size size, {
  required bool fullScreen,
}) {
  if (!size.isFinite || !size.contains(point)) return false;
  // Keep room for the top toolbar and seek bar even in an embedded player.
  final horizontal = fullScreen ? 25.0 : 14.0;
  return point.dx >= horizontal &&
      point.dx <= size.width - horizontal &&
      point.dy >= 25 &&
      point.dy <= size.height - 25;
}
