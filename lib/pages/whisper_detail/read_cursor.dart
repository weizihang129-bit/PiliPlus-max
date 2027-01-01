import 'package:PiliPlus/grpc/bilibili/im/type.pb.dart' show Msg;

// 历史分页只更新翻页位置，不能把已读位置退回旧消息。
int? newestReadCursor(List<Msg> messages, {required bool isRefresh}) {
  if (!isRefresh || messages.isEmpty) return null;
  if (messages.length == 1 &&
      messages.first.msgType == 18 &&
      messages.first.msgSource == 18)
    return null;
  var newest = 0;
  for (final message in messages) {
    final seq = message.msgSeqno.toInt();
    if (seq > newest) newest = seq;
  }
  return newest > 0 ? newest : null;
}
