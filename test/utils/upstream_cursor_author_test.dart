import 'package:PiliPlus/grpc/bilibili/im/type.pb.dart' show Msg;
import 'package:PiliPlus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show ReplyInfo;
import 'package:PiliPlus/pages/video/reply/reply_author.dart';
import 'package:PiliPlus/pages/whisper_detail/read_cursor.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Msg msg(int id) => Msg()..msgSeqno = Int64(id);
  test('私信已读取最新序号，不依赖接口顺序', () {
    for (final list in [
      [msg(8), msg(2)],
      [msg(2), msg(8)],
    ]) {
      expect(newestReadCursor(list, isRefresh: true), 8);
      expect(newestReadCursor(list, isRefresh: false), isNull);
    }
  });
  test('空消息、无效序号和单条系统限制不标已读', () {
    expect(newestReadCursor([], isRefresh: true), isNull);
    expect(newestReadCursor([msg(0)], isRefresh: true), isNull);
    expect(
      newestReadCursor([
        msg(9)
          ..msgType = 18
          ..msgSource = 18,
      ], isRefresh: true),
      isNull,
    );
  });
  test('楼中楼作者兼容两种资料格式', () {
    final r = ReplyInfo()..mid = Int64(7);
    expect(replyAuthor(r).mid, Int64(7));
    r.ensureMember()
      ..name = 'old'
      ..mid = Int64(7);
    expect(replyAuthor(r), (mid: Int64(7), name: 'old'));
    r.ensureMemberV2().ensureBasic()
      ..name = 'new'
      ..mid = Int64(7);
    expect(replyAuthor(r), (mid: Int64(7), name: 'new'));
    r.clearMember();
    expect(replyAuthor(r), (mid: Int64(7), name: 'new'));
  });
}
