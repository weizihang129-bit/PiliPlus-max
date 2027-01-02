/// One manual play gesture for the in-flight source query on this page.
/// Consume before invoking so a new query cannot replay a previous tap.
class PendingPlay {
  void Function()? _play;

  void request(void Function() play) => _play ??= play;

  void cancel() => _play = null;

  void finish(bool ready) {
    final play = _play;
    cancel();
    if (ready) play?.call();
  }
}
