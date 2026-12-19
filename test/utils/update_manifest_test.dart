import 'dart:convert';

import 'package:PiliPlus/utils/windows/update_manifest.dart';
import 'package:flutter_test/flutter_test.dart';

const _testModulusHex =
    '9d664914f944d19b73b8ddca4faf56bd3667622833775d3e31d1259db6fb49353e51b99089c89cba30b173a600271f2e5bb6c8cae44a3611dbd03ce1cde152f3b80ad74f8143a3c5c669104286e364967787239c555c554ede8bccb31d6b2525d6f5eaf5cbeec82bef76dac778f5a5e9a2b47b36a7c5a75a7504c1ce432008b630028e49c2cc7f503e66e291c86b203f22388764fb24c10ff2c353bbab57ee5b759cfac77d986d0bb10ac14e0ef7c582a79dd74f1a2c2354b7313cfc0451ddba2023a29d71b3b0f99b54691d656d6b2b2b20993fc2bce591b773063772430cda41be13e44068cea7381aa872c76fe73ff68e9e861c7299699e0d06c5c48a99f5';
const _testSignature =
    'bHfEcsrf3U4pytuwF0WiTfVwsMf51xNypIdRw+G1MnYeOAcOHaWJQ/WwzH+hcvmQQ396/AcL9mdsc3s3z4GcBCrRqPlFfW8XCtXQ/gQHGR9ZI/bJ45Xdso67xMGvg84PdZK27FkeNYkwGrSamkU3Gx87AW35N0zsCTag2FPIujmu3OFPfRRKp8c9kL53RmOShWU46hBoV3Zxa0XzeKyzQwdSdv+zNE0V8H/dkZL3781q7GaxvfpL4mATaqQtt0gf7WIFnFEHi25l7cguDW9zbFeZBCZZOlGxrDR5+qKMW0AzGPf9fCZP//e/hZZa3dT5gtxTUSYX/D6Y1WLzLnxS3w==';

void main() {
  test('RSA-SHA256 verifier accepts valid signature and rejects tamper', () {
    final verifier = RsaSha256Verifier(_testModulusHex);
    final payload = utf8.encode('test update manifest payload 2.2.1.82');
    expect(verifier.verify(payload, _testSignature), isTrue);
    expect(
      verifier.verify(utf8.encode('tampered payload'), _testSignature),
      isFalse,
    );
    expect(verifier.verify(payload, 'invalid'), isFalse);
  });

  test('manifest parser validates fields and rejects unsafe paths', () {
    final valid = jsonEncode({
      'schema': 1,
      'productName': kUpdateProductName,
      'versionName': '2.2.1.82',
      'versionCode': 2026120782,
      'files': {
        'PiliPlus max.exe': 'a' * 64,
        'data/app.so': 'b' * 64,
      },
    });
    final parsed = UpdateManifest.parse(utf8.encode(valid));
    expect(parsed.versionName, '2.2.1.82');
    expect(parsed.versionCode, 2026120782);
    expect(parsed.files.length, 2);

    Map<String, Object> base() => {
      'schema': 1,
      'productName': kUpdateProductName,
      'versionName': '2.2.1.82',
      'versionCode': 2026120782,
      'files': {'PiliPlus max.exe': 'a' * 64},
    };
    expect(
      () => UpdateManifest.parse(
        utf8.encode(jsonEncode(base()..['productName'] = 'evil')),
      ),
      throwsA(isA<UpdateManifestException>()),
    );
    expect(
      () => UpdateManifest.parse(
        utf8.encode(
          jsonEncode(base()..['files'] = {'../evil.exe': 'a' * 64}),
        ),
      ),
      throwsA(isA<UpdateManifestException>()),
    );
    expect(
      () => UpdateManifest.parse(
        utf8.encode(
          jsonEncode(base()..['files'] = {'data\\evil.exe': 'a' * 64}),
        ),
      ),
      throwsA(isA<UpdateManifestException>()),
    );
  });
}
