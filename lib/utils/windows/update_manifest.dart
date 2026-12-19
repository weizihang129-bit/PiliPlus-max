import 'dart:convert';

import 'package:crypto/crypto.dart';

const String kUpdateManifestFileName = 'update_manifest.json';
const String kUpdateManifestSigFileName = 'update_manifest.sig';
const String kUpdateProductName = 'PiliPlus max';
const int kUpdateManifestMaxBytes = 4 * 1024 * 1024;
const int kUpdateSignatureMaxBytes = 4096;

/// Windows 更新包签名公钥（RSA-3072，仅公钥；私钥保存在发布机，不得入库/入公开仓）。
const String kUpdatePublicKeyModulusHex =
    'b7c7a03d47dee4b7c0c99c6a4151052c289ae98e0e68a23bc9f7b7a34017cb0f9583fbc399d72305e8170b56b9f030b0346202513c120ba45a6cd746c8a475c4fcdefa0dc71d4412d0c7a5b3698bdfb6afdaa0fdd7640379f48dc4f89a8ebcce38f1f6f0b6563115cdf4b32aa7d24bfca9afec163e9a220712c9ea4630e90bf8f9e311b1dcc2bdc67186f9c3b9c5029d4dd1a81c063d45d9b84f6f8290591a1deb02921a841b85ec53d5088af19b880f3f8caeadc46c0112e918b204d1bc07c86be5bf4a6cc2559eecd8c4dd5e6e9a3a89b43d8ceee50d8dc2f2fb3303fd5e10d273f30d4e9b2885fea3bb015051aa3ebddc401c57056ad24465a10d668f96cd5b6797814f86c6002fce493f814f700f3290a8a52409b60fb602706bba8fc400cfa25929753b275b37e9e2038f61fac58d050c72d968901a41727a8b6109bec2fbd6dff3bd9977187c9a34af4e19b82e364b56bb4826fc934838fe2ec6a68465c550e5e45e1c32c23ee8f9e2f2494e5a3e1049788b76ccdc169990c3ca0fbb65';
const int kUpdatePublicKeyExponent = 65537;

final RegExp _kSha256Hex = RegExp(r'^[0-9a-f]{64}$');
final RegExp _kVersionName = RegExp(r'^\d+\.\d+\.\d+\.\d+$');
final RegExp _kDriveRegExp = RegExp(r'^[A-Za-z]:');
const List<int> _kSha256DigestInfoPrefix = [
  0x30,
  0x31,
  0x30,
  0x0d,
  0x06,
  0x09,
  0x60,
  0x86,
  0x48,
  0x01,
  0x65,
  0x03,
  0x04,
  0x02,
  0x01,
  0x05,
  0x00,
  0x04,
  0x20,
];

class UpdateManifestException implements Exception {
  final String message;
  const UpdateManifestException(this.message);

  @override
  String toString() => message;
}

/// RSA PKCS#1 v1.5 + SHA-256 验签（纯 Dart BigInt，不新增依赖）。
class RsaSha256Verifier {
  final BigInt modulus;
  final BigInt exponent;

  RsaSha256Verifier(String modulusHex, {BigInt? exponent})
    : modulus = BigInt.parse(modulusHex, radix: 16),
      exponent = exponent ?? BigInt.from(kUpdatePublicKeyExponent) {
    if (modulus <= BigInt.zero || this.exponent <= BigInt.zero) {
      throw ArgumentError('invalid RSA key');
    }
  }

  bool verify(List<int> message, String signatureBase64) {
    try {
      final cleaned = signatureBase64.replaceAll(RegExp(r'\s+'), '');
      if (cleaned.isEmpty) return false;
      final sigBytes = base64.decode(cleaned);
      final modLen = (modulus.bitLength + 7) >> 3;
      if (sigBytes.length != modLen) return false;
      final sigInt = _bytesToBigInt(sigBytes);
      if (sigInt >= modulus) return false;
      final em = sigInt.modPow(exponent, modulus);
      final emBytes = _bigIntToFixedBytes(em, modLen);
      if (emBytes.length < 11 || emBytes[0] != 0x00 || emBytes[1] != 0x01) {
        return false;
      }
      var sep = 2;
      while (sep < emBytes.length && emBytes[sep] == 0xff) {
        sep++;
      }
      if (sep < 10 || sep >= emBytes.length || emBytes[sep] != 0x00) {
        return false;
      }
      final digestInfo = emBytes.sublist(sep + 1);
      final digest = sha256.convert(message).bytes;
      if (digestInfo.length !=
          _kSha256DigestInfoPrefix.length + digest.length) {
        return false;
      }
      for (var i = 0; i < _kSha256DigestInfoPrefix.length; i++) {
        if (digestInfo[i] != _kSha256DigestInfoPrefix[i]) return false;
      }
      var diff = 0;
      final offset = _kSha256DigestInfoPrefix.length;
      for (var i = 0; i < digest.length; i++) {
        diff |= digestInfo[offset + i] ^ digest[i];
      }
      return diff == 0;
    } catch (_) {
      return false;
    }
  }

  static BigInt _bytesToBigInt(List<int> bytes) {
    var result = BigInt.zero;
    for (final b in bytes) {
      result = (result << 8) | BigInt.from(b & 0xff);
    }
    return result;
  }

  static List<int> _bigIntToFixedBytes(BigInt value, int length) {
    final hex = value.toRadixString(16).padLeft(length * 2, '0');
    if (hex.length > length * 2) return const [];
    final out = List<int>.filled(length, 0);
    for (var i = 0; i < length; i++) {
      out[i] = int.parse(hex.substring(i * 2, i * 2 + 2), radix: 16);
    }
    return out;
  }
}

class UpdateManifest {
  final int schema;
  final String productName;
  final String versionName;
  final int versionCode;
  final Map<String, String> files;

  const UpdateManifest({
    required this.schema,
    required this.productName,
    required this.versionName,
    required this.versionCode,
    required this.files,
  });

  static UpdateManifest parse(List<int> bytes) {
    final Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(bytes));
    } catch (_) {
      throw const UpdateManifestException('更新清单不是有效的 JSON 文件');
    }
    if (decoded is! Map) {
      throw const UpdateManifestException('更新清单格式错误');
    }
    if (decoded['schema'] != 1) {
      throw const UpdateManifestException('更新清单版本不受支持');
    }
    final productName = decoded['productName'];
    if (productName != kUpdateProductName) {
      throw const UpdateManifestException('更新清单产品标识不匹配');
    }
    final versionName = decoded['versionName'];
    if (versionName is! String || !_kVersionName.hasMatch(versionName)) {
      throw const UpdateManifestException('更新清单版本名格式错误');
    }
    final versionCode = decoded['versionCode'];
    if (versionCode is! int || versionCode <= 0) {
      throw const UpdateManifestException('更新清单版本号格式错误');
    }
    final rawFiles = decoded['files'];
    if (rawFiles is! Map) {
      throw const UpdateManifestException('更新清单缺少文件哈希列表');
    }
    final files = <String, String>{};
    for (final entry in rawFiles.entries) {
      final path = entry.key;
      final value = entry.value;
      if (path is! String || !_isSafeRelativePath(path)) {
        throw UpdateManifestException('更新清单包含非法路径：$path');
      }
      if (value is! String) {
        throw UpdateManifestException('更新清单文件哈希格式错误：$path');
      }
      final hash = value.toLowerCase();
      if (!_kSha256Hex.hasMatch(hash)) {
        throw UpdateManifestException('更新清单文件哈希格式错误：$path');
      }
      files[path] = hash;
    }
    if (files.isEmpty) {
      throw const UpdateManifestException('更新清单文件列表为空');
    }
    return UpdateManifest(
      schema: 1,
      productName: kUpdateProductName,
      versionName: versionName,
      versionCode: versionCode,
      files: files,
    );
  }

  static bool _isSafeRelativePath(String path) {
    if (path.isEmpty ||
        path.startsWith('/') ||
        path.contains('\\') ||
        path.contains('\u0000') ||
        _kDriveRegExp.hasMatch(path)) {
      return false;
    }
    if (path == kUpdateManifestFileName || path == kUpdateManifestSigFileName) {
      return false;
    }
    for (final seg in path.split('/')) {
      if (seg.isEmpty || seg == '.' || seg == '..') return false;
    }
    return true;
  }
}

bool verifyUpdateManifestSignature(List<int> manifestBytes, String signature) {
  return RsaSha256Verifier(kUpdatePublicKeyModulusHex).verify(
    manifestBytes,
    signature,
  );
}
