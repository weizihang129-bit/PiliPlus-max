import 'dart:convert';
import 'dart:typed_data';

import 'package:PiliPlus/pages/webdav/webdav.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:webdav_client/webdav_client.dart' as dav;

class _Box extends Fake implements Box<dynamic> {
  _Box(this.name);
  @override
  final String name;
  final valuesMap = <dynamic, dynamic>{};
  bool failNextWrite = false;

  @override
  Map<dynamic, dynamic> toMap() => Map.of(valuesMap);
  @override
  Iterable<dynamic> get keys => valuesMap.keys;
  @override
  Future<void> putAll(Map<dynamic, dynamic> entries) async {
    if (failNextWrite) {
      failNextWrite = false;
      throw StateError('simulated write error');
    }
    valuesMap.addAll(entries);
  }

  @override
  Future<void> deleteAll(Iterable<dynamic> keys) async {
    for (final key in keys) {
      valuesMap.remove(key);
    }
  }
}

class _DavAdapter implements HttpClientAdapter {
  static const path = '/DAV/备份 文件/settings.json';
  final files = <String, List<int>>{
    path: [9],
  };
  final deletes = <String>[];
  int moves = 0;
  int status = 204;
  bool failUpload = false;
  bool corruptTemp = false;
  bool corruptFinal = false;
  String? destination;
  String? overwrite;

  @override
  Future<ResponseBody> fetch(
    RequestOptions request,
    Stream<Uint8List>? body,
    Future<void>? cancel,
  ) async {
    final key = Uri.decodeComponent(request.uri.path);
    ResponseBody answer(int status, [List<int> bytes = const []]) =>
        ResponseBody.fromBytes(bytes, status);
    switch (request.method) {
      case 'OPTIONS':
        return answer(200);
      case 'MKCOL':
        return answer(405);
      case 'PUT':
        files[key] = await body!.expand((bytes) => bytes).toList();
        return answer(failUpload ? 507 : 201);
      case 'GET':
        if (key == path ? corruptFinal : corruptTemp) return answer(200, [0]);
        return files.containsKey(key) ? answer(200, files[key]!) : answer(404);
      case 'MOVE':
        moves++;
        destination = request.headers['destination'] as String;
        overwrite = request.headers['overwrite'] as String;
        if (status == 201 || status == 204) {
          final target = Uri.decodeComponent(Uri.parse(destination!).path);
          files[target] = files.remove(key)!;
        }
        return answer(status);
      case 'DELETE':
        deletes.add(key);
        files.remove(key);
        return answer(204);
      default:
        throw UnsupportedError(request.method);
    }
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  final setting = _Box('setting');
  final video = _Box('video');
  setUpAll(() {
    GStorage.setting = setting;
    GStorage.video = video;
  });
  const local = {
    SettingBoxKey.aiSummaryApiKey: 'marker-a',
    SettingBoxKey.aiSummaryBaseUrl: 'marker-b',
    SettingBoxKey.webdavUri: 'marker-c',
    SettingBoxKey.webdavPassword: 'marker-d',
    SettingBoxKey.webdavUsername: 'marker-e',
    SettingBoxKey.webdavDirectory: 'marker-f',
  };
  setUp(() {
    setting.valuesMap
      ..clear()
      ..addAll({...local, 'old': 1});
    video.valuesMap
      ..clear()
      ..addAll({'original': true});
  });
  test('普通设置只导出可迁移数据，导出不修改本机', () {
    final raw = GStorage.exportAllSettings();
    expect(jsonDecode(raw), {
      'setting': {'old': 1},
      'video': {'original': true},
    });
    expect(setting.valuesMap, {...local, 'old': 1});
  });
  test('旧备份不能覆盖密钥和服务地址，正常设置仍能替换', () async {
    final input = jsonEncode({
      'setting': {for (final k in local.keys) k: 'remote', 'new': 2},
      'video': {'quality': 80},
    });
    await GStorage.importAllSettings(input);
    expect(setting.valuesMap, {...local, 'new': 2});
    expect(video.valuesMap, {'quality': 80});
    setting.valuesMap.clear();
    await GStorage.importAllSettings(input);
    expect(setting.valuesMap, {'new': 2});
  });
  test('缺组、错误类型都不会清空本机设置', () async {
    for (final input in ['{}', '{"setting":{}}', '{"setting":{},"video":[]}']) {
      await expectLater(
        GStorage.importAllSettings(input),
        throwsFormatException,
      );
      expect(setting.valuesMap, {...local, 'old': 1});
      expect(video.valuesMap, {'original': true});
    }
  });
  test('第二组写入出错，两组都回滚', () async {
    video.failNextWrite = true;
    await expectLater(
      GStorage.importAllSettings('{"setting":{"new":1},"video":{}}'),
      throwsStateError,
    );
    expect(setting.valuesMap, {...local, 'old': 1});
    expect(video.valuesMap, {'original': true});
  });

  Future<void> save(_DavAdapter server) {
    final client = dav.newClient(
      'https://example.invalid/DAV/',
      adapter: server,
    );
    addTearDown(() => client.c.close(force: true));
    return WebDav.writeVerified(
      client,
      '/备份 文件/settings.json',
      Uint8List.fromList([1, 2, 3]),
    );
  }

  for (final status in [201, 204]) {
    test('WebDAV 校验临时文件后替换并回读，MOVE $status', () async {
      final server = _DavAdapter()..status = status;
      await save(server);
      expect(server.files, {
        _DavAdapter.path: [1, 2, 3],
      });
      expect(server.moves, 1);
      expect(server.overwrite, 'T');
      expect(server.deletes, isEmpty);
    });
  }
  for (final status in [207, 409, 405]) {
    test('MOVE $status 不重试或删除旧文件', () async {
      final server = _DavAdapter()..status = status;
      await expectLater(save(server), throwsStateError);
      expect(server.moves, 1);
      expect(server.files, {
        _DavAdapter.path: [9],
      });
      expect(server.deletes.single, endsWith('.tmp'));
    });
  }
  test('上传失败、临时数据不同均保留旧文件', () async {
    for (final server in [
      _DavAdapter()..failUpload = true,
      _DavAdapter()..corruptTemp = true,
    ]) {
      await expectLater(save(server), throwsA(anything));
      expect(server.moves, 0);
      expect(server.files, {
        _DavAdapter.path: [9],
      });
      expect(server.deletes.single, endsWith('.tmp'));
    }
  });
  test('替换后内容无法核实，不报成功也不删除正式文件', () async {
    final server = _DavAdapter()..corruptFinal = true;
    await expectLater(save(server), throwsStateError);
    expect(server.moves, 1);
    expect(server.deletes, isEmpty);
  });
}
