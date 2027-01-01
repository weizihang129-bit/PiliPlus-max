import 'package:PiliPlus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show ReplyInfo;
import 'package:fixnum/fixnum.dart';

({Int64 mid, String name}) replyAuthor(ReplyInfo reply) {
  final basic = reply.memberV2.basic;
  final legacy = reply.member;
  final mid = basic.mid > Int64.ZERO
      ? basic.mid
      : legacy.mid > Int64.ZERO
      ? legacy.mid
      : reply.mid;
  final name = basic.name.isNotEmpty ? basic.name : legacy.name;
  return (mid: mid, name: name);
}
