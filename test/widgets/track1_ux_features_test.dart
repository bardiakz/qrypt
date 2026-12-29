// Copyright (c) 2026 bardiakz
// SPDX-License-Identifier: MPL-2.0
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:obfuscate/obfuscate.dart' as obfs;
import 'package:qrypt/pages/widgets/encryption/auto_detect_aes_key_chip.dart';
import 'package:qrypt/pages/widgets/encryption/decrypt_tag_preview_chip.dart';
import 'package:qrypt/pages/widgets/encryption/encrypt_config_section.dart';
import 'package:qrypt/pages/widgets/settings/edit_custom_profile_dialog.dart';
import 'package:qrypt/providers/encryption_providers.dart';
import 'package:qrypt/providers/simple_state_provider.dart';
import 'package:qrypt/services/obfuscate.dart';
import 'package:qrypt/services/obfuscation/custom_map_storage_service.dart';
import 'package:qrypt/services/obfuscation/encrypt_output_estimate.dart';
import 'package:qrypt_core/qrypt_core.dart';

obfs.SlotSeed _seed(String poolId, int byteFill) => obfs.SlotSeed(
  codecVersion: 1,
  poolId: poolId,
  poolRevision: 1,
  seedBytes: Uint8List.fromList(List<int>.filled(16, byteFill)),
);

int _wordCount(String text) =>
    text.trim().isEmpty ? 0 : text.trim().split(RegExp(r'\s+')).length;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    FlutterSecureStorage.setMockInitialValues({});
    await Obfuscate.setAllMaps();
    TagManager.initializeTags();
  });

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    CustomMapStorageService.instance.setStorage(null);
    await CustomMapStorageService.instance.loadAll();
  });

  group('CustomMapStorageService.updateProfile', () {
    test(
      'renames v2 map, edits slot templates, preserves id/createdAt, bumps changes, and guards errors',
      () async {
        var notifications = 0;
        void listener() => notifications++;
        CustomMapStorageService.instance.changes.addListener(listener);
        addTearDown(
          () =>
              CustomMapStorageService.instance.changes.removeListener(listener),
        );

        // 1. Rename v2 map preserving id & createdAt.
        final v2 = await CustomMapStorageService.instance.saveMap(
          name: 'Original V2',
          map: V2MapGenerator.fromPassphrase('latin', 'update-v2-seed-1'),
        );
        final beforeRename = notifications;
        final renamedV2 = await CustomMapStorageService.instance.updateProfile(
          CustomObfuscationProfile(
            id: v2.id,
            name: 'Renamed V2',
            map: v2.map,
            createdAt: DateTime.utc(2099, 1, 1),
          ),
        );
        expect(renamedV2.id, equals(v2.id));
        expect(renamedV2.createdAt, equals(v2.createdAt));
        expect(renamedV2.name, equals('Renamed V2'));
        expect(notifications, equals(beforeRename + 1));

        // 2. Rename + edit customTemplates on slot profile (self-collision excluded).
        final slotSeed = _seed('en-s1', 11);
        final slotProfile = await CustomMapStorageService.instance
            .saveSlotProfile(name: 'Slot Orig', seed: slotSeed);
        final updatedSlot = await CustomMapStorageService.instance
            .updateProfile(
              CustomObfuscationProfile.slotSeed(
                id: slotProfile.id,
                name: 'Slot Edited',
                seed: slotSeed,
                customTemplates: ['Our {0} {1} {2} this {3}.'],
              ),
            );
        expect(updatedSlot.id, equals(slotProfile.id));
        expect(updatedSlot.createdAt, equals(slotProfile.createdAt));
        expect(updatedSlot.name, equals('Slot Edited'));
        expect(
          (updatedSlot.payload as SlotSeedPayload).customTemplates,
          equals(['Our {0} {1} {2} this {3}.']),
        );

        // 3. Duplicate contentSignature against another profile throws StateError.
        final otherV2 = await CustomMapStorageService.instance.saveMap(
          name: 'Other V2',
          map: V2MapGenerator.fromPassphrase('latin', 'update-v2-seed-2'),
        );
        await expectLater(
          () => CustomMapStorageService.instance.updateProfile(
            CustomObfuscationProfile(
              id: otherV2.id,
              name: 'Dup Attempt',
              map: v2.map,
            ),
          ),
          throwsStateError,
        );

        // 4. Missing profile id throws StateError.
        await expectLater(
          () => CustomMapStorageService.instance.updateProfile(
            CustomObfuscationProfile(
              id: 'does-not-exist',
              name: 'Ghost',
              map: v2.map,
            ),
          ),
          throwsStateError,
        );

        // 5. UnsupportedCustomPayload update throws UnsupportedError.
        final unsupported = CustomObfuscationProfile.fromPayload(
          id: v2.id,
          name: 'Future',
          payload: UnsupportedCustomPayload(
            kind: 'quantum_v99',
            rawJson: const {'kind': 'quantum_v99'},
            reason: 'too new',
          ),
        );
        await expectLater(
          () => CustomMapStorageService.instance.updateProfile(unsupported),
          throwsUnsupportedError,
        );
      },
    );
  });

  group('Live Decrypt Tag Preview', () {
    test(
      'classifies built-in slot/text tags, custom slot tags, bidi noise, and 100 KB inputs',
      () async {
        // Built-in slot tag (en3 AES-GCM + GZip).
        final en3Tag = ObfuscationService.obfuscateTagged(
          ObfuscationMethod.en3,
          TagManager.tagHashFor(
            CompressionMethod.gZip,
            EncryptionMethod.aesGcm,
            SignMethod.none,
            ObfuscationMethod.en3,
          ),
          'aabbccdd',
        );
        final en3Info = classifyDecryptTagPrefix(
          ' \t\u200B\u200E\uFEFF$en3Tag${'x' * 100000}',
        );
        expect(en3Info.kind, equals(DetectedTagKind.builtIn));
        expect(en3Info.label, contains('AES-GCM'));
        expect(en3Info.label, contains('GZip'));
        expect(en3Info.label, contains('English · Sentences'));
        expect(en3Info.shouldShowAesKeyChip, isTrue);

        // Built-in text tag (en2v2 None + No compression).
        final noneTag = ObfuscationService.obfuscateTagged(
          ObfuscationMethod.en2v2,
          TagManager.tagHashFor(
            CompressionMethod.none,
            EncryptionMethod.none,
            SignMethod.none,
            ObfuscationMethod.en2v2,
          ),
          'aabb',
        );
        final noneInfo = classifyDecryptTagPrefix(noneTag);
        expect(noneInfo.kind, equals(DetectedTagKind.builtIn));
        expect(noneInfo.shouldShowAesKeyChip, isFalse);

        // Custom slot tag.
        final customProfile = await CustomMapStorageService.instance
            .saveSlotProfile(name: 'My Slot', seed: _seed('en-w1', 22));
        final customTag = ObfuscationService.obfuscateCustomTagged(
          customProfile,
          TagManager.tagHashFor(
            CompressionMethod.gZip,
            EncryptionMethod.aesGcm,
            SignMethod.none,
            ObfuscationMethod.custom,
          ),
          'aabbccdd',
        );
        final customInfo = classifyDecryptTagPrefix(customTag);
        expect(customInfo.kind, equals(DetectedTagKind.custom));
        expect(customInfo.label, contains('Custom "My Slot"'));
        expect(customInfo.shouldShowAesKeyChip, isTrue);

        // Giant leading whitespace (100 KB) safely caps out as unknown.
        expect(extractTagScanPrefix('${' ' * 100000}$en3Tag'), isNull);
        final giantWsInfo = classifyDecryptTagPrefix('${' ' * 100000}$en3Tag');
        expect(giantWsInfo.kind, equals(DetectedTagKind.unknown));
        expect(giantWsInfo.shouldShowAesKeyChip, isTrue);

        // Unknown text.
        expect(
          classifyDecryptTagPrefix('not a valid tag at all').kind,
          equals(DetectedTagKind.unknown),
        );
      },
    );

    testWidgets(
      'debounces updates, hides AES chip for non-AES tags, and reacts to custom profile saves',
      (tester) async {
        final noneTag = ObfuscationService.obfuscateTagged(
          ObfuscationMethod.en2v2,
          TagManager.tagHashFor(
            CompressionMethod.none,
            EncryptionMethod.none,
            SignMethod.none,
            ObfuscationMethod.en2v2,
          ),
          'aabb',
        );

        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              home: Scaffold(
                body: DecryptTagPreviewSection(
                  primaryColor: Colors.blue,
                  aesKeyChip: AutoDetectAesKeyChip(
                    primaryColor: Colors.blue,
                    onKeySelected: (_) {},
                  ),
                ),
              ),
            ),
          ),
        );

        // Empty input: tag chip hidden, AES key chip visible.
        expect(find.textContaining('Tag detected:'), findsNothing);
        expect(find.text('No known tag detected'), findsNothing);
        expect(find.text('Change'), findsOneWidget);

        // Paste non-AES tag -> debounce 150ms -> tag shown, AES key chip hidden.
        container.read(inputTextProvider.notifier).state = noneTag;
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        await tester.pump();
        expect(find.textContaining('Tag detected:'), findsOneWidget);
        expect(find.text('Change'), findsNothing);

        // Unknown custom slot tag -> shows "No known tag detected", then saves -> live update!
        final seed = _seed('en-w1', 33);
        final tempProfile = CustomObfuscationProfile.slotSeed(
          name: 'Imported Live',
          seed: seed,
        );
        final customTag = ObfuscationService.obfuscateCustomTagged(
          tempProfile,
          TagManager.tagHashFor(
            CompressionMethod.gZip,
            EncryptionMethod.aesGcm,
            SignMethod.none,
            ObfuscationMethod.custom,
          ),
          'aabbccdd',
        );
        container.read(inputTextProvider.notifier).state = customTag;
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        await tester.pump();
        expect(find.text('No known tag detected'), findsOneWidget);
        expect(find.text('Change'), findsOneWidget);

        await CustomMapStorageService.instance.saveSlotProfile(
          name: 'Imported Live',
          seed: seed,
        );
        await tester.pump();
        expect(find.textContaining('Custom "Imported Live"'), findsOneWidget);
      },
    );
  });

  group('Encrypt Output Estimate', () {
    test(
      'matches actual InputHandler word count for uncompressed none and aesGcm across en2v3, en3, en2v2',
      () async {
        final handler = InputHandler();
        final aesKey = base64.encode(List<int>.filled(32, 7));
        const plaintext = 'Hello positional slot estimate check!';

        for (final enc in [EncryptionMethod.none, EncryptionMethod.aesGcm]) {
          for (final obf in [
            ObfuscationMethod.en2v3,
            ObfuscationMethod.en3,
            ObfuscationMethod.en2v2,
          ]) {
            final q = Qrypt.withTag(
              text: plaintext,
              encryption: enc,
              compression: CompressionMethod.none,
              obfuscation: obf,
              sign: SignMethod.none,
              useTag: true,
            );
            if (enc == EncryptionMethod.aesGcm) {
              q
                ..customKey = aesKey
                ..useCustomKey = true;
            }
            final processed = await handler.handleProcess(q);
            final actualWords = _wordCount(processed.text);

            final label = estimateEncryptOutputLabel(
              plaintext: plaintext,
              encryption: enc,
              compression: CompressionMethod.none,
              sign: SignMethod.none,
              obfuscation: obf,
              useTag: true,
            );
            expect(label, equals('~$actualWords words'));
          }
        }

        // Compressed label honesty.
        final compressedLabel = estimateEncryptOutputLabel(
          plaintext: plaintext,
          encryption: EncryptionMethod.aesGcm,
          compression: CompressionMethod.gZip,
          sign: SignMethod.none,
          obfuscation: ObfuscationMethod.en2v3,
          useTag: true,
        );
        expect(compressedLabel, endsWith('words (before compression)'));
        expect(compressedLabel, startsWith('≤ '));

        // Non-word methods return null.
        for (final obf in [
          ObfuscationMethod.en1v2,
          ObfuscationMethod.fa1v2,
          ObfuscationMethod.b64,
          ObfuscationMethod.rot13,
          ObfuscationMethod.xor,
          ObfuscationMethod.none,
        ]) {
          expect(
            estimateEncryptOutputLabel(
              plaintext: plaintext,
              encryption: EncryptionMethod.aesGcm,
              compression: CompressionMethod.none,
              sign: SignMethod.none,
              obfuscation: obf,
              useTag: true,
            ),
            isNull,
          );
        }
      },
    );

    testWidgets(
      'EncryptConfigSection renders estimate for en2v3, en3, en2v2 with and without compression',
      (tester) async {
        final container = ProviderContainer(
          overrides: [
            defaultEncryptionProvider.overrideWith(
              () => SimpleNotifier<bool>(false),
            ),
            selectedEncryptionProvider.overrideWith(
              () => SimpleNotifier<EncryptionMethod>(EncryptionMethod.aesGcm),
            ),
            selectedCompressionProvider.overrideWith(
              () => SimpleNotifier<CompressionMethod>(CompressionMethod.gZip),
            ),
            selectedObfuscationProvider.overrideWith(
              () => SimpleNotifier<ObfuscationMethod>(ObfuscationMethod.en2v3),
            ),
            inputTextProvider.overrideWith(
              () => SimpleNotifier<String>('Sample message for estimate'),
            ),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              home: Scaffold(
                body: SingleChildScrollView(
                  child: EncryptConfigSection(
                    primaryColor: Colors.blue,
                    customAesKeyController: TextEditingController(),
                    customAesKeyUndoController: UndoHistoryController(),
                    mlKemPublicKeyController: TextEditingController(),
                    encryptPublicKeyController: TextEditingController(),
                    onEncryptPressed: () {},
                  ),
                ),
              ),
            ),
          ),
        );

        expect(
          find.byKey(const ValueKey('encrypt-output-estimate')),
          findsOneWidget,
        );
        expect(find.textContaining('before compression'), findsOneWidget);

        container.read(selectedCompressionProvider.notifier).state =
            CompressionMethod.none;
        await tester.pump();
        expect(find.textContaining('before compression'), findsNothing);
        expect(find.textContaining('words'), findsOneWidget);
      },
    );

    test(
      'estimateEncryptCharOutputLabel matches exact output char length for compact modes',
      () async {
        final handler = InputHandler();
        final aesKey = generateRandomAesKey();
        const plaintext = 'Hello compact estimate test 123!';

        for (final obf in [
          ObfuscationMethod.en1v2,
          ObfuscationMethod.fa1v2,
          ObfuscationMethod.b64,
          ObfuscationMethod.rot13,
          ObfuscationMethod.xor,
          ObfuscationMethod.none,
        ]) {
          for (final enc in [EncryptionMethod.none, EncryptionMethod.aesGcm]) {
            for (final useTag in [false, true]) {
              final q = Qrypt.withTag(
                text: plaintext,
                encryption: enc,
                compression: CompressionMethod.none,
                obfuscation: obf,
                sign: SignMethod.none,
                useTag: useTag,
              );
              if (enc == EncryptionMethod.aesGcm) {
                q
                  ..customKey = aesKey
                  ..useCustomKey = true;
              }
              final processed = await handler.handleProcess(q);
              final label = estimateEncryptDisplayLabel(
                plaintext: plaintext,
                encryption: enc,
                compression: CompressionMethod.none,
                sign: SignMethod.none,
                obfuscation: obf,
                useTag: useTag,
              );
              expect(
                label,
                equals('~${processed.text.length} chars'),
                reason: 'obf=${obf.name} enc=${enc.name} useTag=$useTag',
              );
            }
          }
        }
      },
    );
  });

  group('EditCustomProfileDialog', () {
    testWidgets('edits slot profile name and custom templates with warning', (
      tester,
    ) async {
      final profile = await CustomMapStorageService.instance.saveSlotProfile(
        name: 'Before Edit',
        seed: _seed('en-s1', 44),
      );

      CustomObfuscationProfile? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  result = await showDialog<CustomObfuscationProfile>(
                    context: context,
                    builder: (_) => EditCustomProfileDialog(profile: profile),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextField, 'Profile Name'),
        'After Edit',
      );
      await tester.enterText(
        find.byType(TextField).last,
        'Our {0} {1} {2} this {3}.',
      );
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Changing sentence templates changes how messages'),
        findsOneWidget,
      );

      await tester.tap(find.text('Save Changes'));
      await tester.pumpAndSettle();

      expect(result, isNotNull);
      expect(result!.id, equals(profile.id));
      expect(result!.name, equals('After Edit'));
      expect(
        (result!.payload as SlotSeedPayload).customTemplates,
        equals(['Our {0} {1} {2} this {3}.']),
      );
    });
  });
}
