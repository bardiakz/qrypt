// Copyright (c) 2026 bardiakz
// SPDX-License-Identifier: MPL-2.0
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qrypt_core/qrypt_core.dart';
import 'package:qrypt/services/obfuscate.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    FlutterSecureStorage.setMockInitialValues({});
    await Obfuscate.setAllMaps();
    TagManager.loadAllTags();
  });

  group('TagManager Collision & Bijection Invariants', () {
    test(
      'knownTags contains exactly 1680 unique routing tags (zero collision)',
      () {
        final builtInObfs = ObfuscationMethod.values
            .where((m) => m != ObfuscationMethod.custom)
            .toList();
        final totalCombinations =
            CompressionMethod.values.length *
            EncryptionMethod.values.length *
            SignMethod.values.length *
            builtInObfs.length;

        expect(totalCombinations, equals(1680));
        expect(
          TagManager.knownTags.length,
          equals(1680),
          reason:
              'Collision detected in 6-character tag hashes! Multiple algorithm combinations mapped to the same tag.',
        );
      },
    );

    test(
      'every algorithm combination maps bijectively and decodes back to original methods',
      () {
        final seenTags = <String, String>{};
        final builtInObfs = ObfuscationMethod.values
            .where((m) => m != ObfuscationMethod.custom)
            .toList();

        for (final comp in CompressionMethod.values) {
          for (final enc in EncryptionMethod.values) {
            for (final sign in SignMethod.values) {
              for (final obf in builtInObfs) {
                final tagHash = TagManager.tagHashFor(comp, enc, sign, obf);
                final obfsTag = ObfuscationService.encodeTagPrefix(
                  obf,
                  tagHash,
                );

                // Assert uniqueness across combinations
                final comboKey =
                    '${comp.name}_${enc.name}_${sign.name}_${obf.name}';
                if (seenTags.containsKey(obfsTag)) {
                  fail(
                    'Tag collision between "$comboKey" and "${seenTags[obfsTag]}": both produce "$obfsTag"',
                  );
                }
                seenTags[obfsTag] = comboKey;

                // Assert tag exists in loaded knownTags
                expect(
                  TagManager.knownTags.contains(obfsTag),
                  isTrue,
                  reason: 'knownTags missing tag "$obfsTag" for $comboKey',
                );

                // Assert bidirectional resolution
                final resolved = TagManager.getMethodsFromTag(obfsTag);
                expect(
                  resolved,
                  isNotNull,
                  reason:
                      'Failed to resolve methods from tag "$obfsTag" ($comboKey)',
                );
                expect(resolved!.compression, equals(comp));
                expect(resolved.encryption, equals(enc));
                expect(resolved.sign, equals(sign));
                expect(resolved.obfuscation, equals(obf));
              }
            }
          }
        }
      },
    );

    test('setTag populates Qrypt.tag matching expected hash', () {
      final q = Qrypt(
        text: 'hello',
        compression: CompressionMethod.gZip,
        encryption: EncryptionMethod.aesGcm,
        obfuscation: ObfuscationMethod.en2,
        sign: SignMethod.none,
      );

      TagManager.setTag(q);
      final expectedHash = Crypto.generateTagHash('gZipaesGcmen2');
      expect(q.tag, equals(expectedHash));
    });

    test(
      'matchedTag stays text-only while unified helpers cover slot tags',
      () {
        final textTagHash = TagManager.tagHashFor(
          CompressionMethod.gZip,
          EncryptionMethod.aesGcm,
          SignMethod.none,
          ObfuscationMethod.en2v2,
        );
        final textTag = ObfuscationService.encodeTagPrefix(
          ObfuscationMethod.en2v2,
          textTagHash,
        );
        final payloadWithTag = '$textTag:some_encrypted_body_here';

        expect(TagManager.matchedTag(payloadWithTag), equals(textTag));
        expect(TagManager.hasKnownTagPrefix(payloadWithTag), isTrue);

        final slotTagHash = TagManager.tagHashFor(
          CompressionMethod.gZip,
          EncryptionMethod.aesGcm,
          SignMethod.none,
          ObfuscationMethod.en3,
        );
        final slotTag = ObfuscationService.encodeTagPrefix(
          ObfuscationMethod.en3,
          slotTagHash,
        );
        expect(TagManager.matchedTag(slotTag), isNull);
        expect(TagManager.hasKnownTagPrefix(slotTag), isFalse);
        expect(TagManager.hasAnyKnownTagPrefix(slotTag), isTrue);
        expect(
          TagManager.matchBuiltInTag(slotTag)?.methods.obfuscation,
          equals(ObfuscationMethod.en3),
        );
        expect(
          TagManager.getMethodsFromTag(slotTag)?.obfuscation,
          equals(ObfuscationMethod.en3),
        );

        expect(TagManager.matchedTag('not_a_valid_tag_at_all'), isNull);
        expect(TagManager.matchedTag(''), isNull);
        expect(TagManager.matchedTag('123'), isNull);
      },
    );
  });
}
