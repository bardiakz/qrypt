// Copyright (c) 2026 bardiakz
// SPDX-License-Identifier: MPL-2.0
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qrypt/pages/widgets/Dropdown_button_forms.dart';
import 'package:qrypt/providers/encryption_providers.dart';
import 'package:qrypt/providers/simple_state_provider.dart';
import 'package:qrypt/services/obfuscate.dart';
import 'package:qrypt/services/obfuscation/custom_map_storage_service.dart';
import 'package:qrypt_core/qrypt_core.dart';

void main() {
  testWidgets(
    'pipeline dropdowns use expanded layout, recommended ordering, and clean labels at 360px',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            selectedEncryptionProvider.overrideWith(
              () => SimpleNotifier<EncryptionMethod>(EncryptionMethod.aesGcm),
            ),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: Padding(
                padding: EdgeInsets.all(16),
                child: Column(
                  children: [
                    EncryptionsDropdownButtonForm(
                      selectedEncryption: EncryptionMethod.aesGcm,
                      primaryColor: Colors.blue,
                    ),
                    SizedBox(height: 12),
                    CompressionsDropdownButtonForm(
                      selectedCompression: CompressionMethod.gZip,
                      primaryColor: Colors.blue,
                    ),
                    SizedBox(height: 12),
                    SignsDropdownButtonForm(
                      selectedSign: SignMethod.none,
                      primaryColor: Colors.blue,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

      final encDropdown = tester.widget<DropdownButton<EncryptionMethod>>(
        find.byType(DropdownButton<EncryptionMethod>),
      );
      expect(encDropdown.isExpanded, isTrue);
      expect(
        encDropdown.items?.map((i) => i.value).toList(),
        equals([
          EncryptionMethod.aesGcm,
          EncryptionMethod.mlKem,
          EncryptionMethod.rsa,
          EncryptionMethod.aesCbc,
          EncryptionMethod.aesCtr,
          EncryptionMethod.none,
        ]),
      );

      final compDropdown = tester.widget<DropdownButton<CompressionMethod>>(
        find.byType(DropdownButton<CompressionMethod>),
      );
      expect(compDropdown.isExpanded, isTrue);

      final signDropdown = tester.widget<DropdownButton<SignMethod>>(
        find.byType(DropdownButton<SignMethod>),
      );
      expect(signDropdown.isExpanded, isTrue);

      expect(find.text('AES-GCM (Recommended)'), findsOneWidget);
      expect(find.text('GZip (Default)'), findsOneWidget);
      expect(find.text('None'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'CustomMapDropdownButtonForm refreshes live when custom maps are added or deleted',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({});
      await Obfuscate.setAllMaps();
      TagManager.initializeTags();
      CustomMapStorageService.instance.setStorage(null);
      await CustomMapStorageService.instance.loadAll();

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: Padding(
                padding: EdgeInsets.all(16),
                child: CustomMapDropdownButtonForm(primaryColor: Colors.blue),
              ),
            ),
          ),
        ),
      );

      expect(find.text('No Custom Maps — Create or Import'), findsOneWidget);

      final created = await CustomMapStorageService.instance.saveMap(
        name: 'Live Map',
        map: V2MapGenerator.fromPassphrase('latin', 'live-refresh-seed'),
      );
      await tester.pumpAndSettle();

      expect(find.text('Live Map'), findsOneWidget);

      await CustomMapStorageService.instance.deleteMap(created.id);
      await tester.pumpAndSettle();

      expect(find.text('No Custom Maps — Create or Import'), findsOneWidget);
    },
  );
}
