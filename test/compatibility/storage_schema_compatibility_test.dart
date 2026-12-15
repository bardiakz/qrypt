import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qrypt/models/aes_key.dart';
import 'package:qrypt/models/kem_key_pair.dart';
import 'package:qrypt/models/ml_dsa_key_pair.dart';
import 'package:qrypt/models/obfuscation_method.dart';
import 'package:qrypt/models/rsa_key_pair.dart';
import 'package:qrypt/services/aes/aes_key_storage_service.dart';
import 'package:qrypt/services/kem/kem_key_storage_service.dart';
import 'package:qrypt/services/ml_dsa/ml_dsa_key_storage_service.dart';
import 'package:qrypt/services/obfuscation/custom_map_storage_service.dart';
import 'package:qrypt/services/obfuscation/obfuscation_map_repository.dart';
import 'package:qrypt/services/obfuscation/v2_map_generator.dart';
import 'package:qrypt/services/oqs_bridge.dart';
import 'package:qrypt/services/rsa/rsa_key_storage_service.dart';
import 'package:qrypt/services/secure_storage_config.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    await CustomMapStorageService.instance.loadAll();
    await ObfuscationMapRepository.instance.reload();
  });

  group('Storage Key Names & JSON Schema Compatibility', () {
    test('AesKeyStorageService uses aes_keys and aes_last_used_key_id', () async {
      const service = AesKeyStorageService();
      final key = AESKey(
        id: 'aes-compat-1',
        name: 'Compat AES',
        key: '0123456789abcdef',
        createdAt: DateTime.utc(2026, 1, 2, 3, 4, 5),
      );

      await service.saveKey(key);
      await service.setLastUsedKeyId(key.id);

      final rawList = await qryptSecureStorage.read(key: 'aes_keys');
      final rawLastUsed = await qryptSecureStorage.read(
        key: 'aes_last_used_key_id',
      );
      expect(rawList, isNotNull);
      expect(rawLastUsed, equals('aes-compat-1'));

      final decoded = jsonDecode(rawList!) as List<dynamic>;
      expect(decoded, hasLength(1));
      final entry = Map<String, dynamic>.from(decoded.first as Map);
      expect(entry['id'], equals('aes-compat-1'));
      expect(entry['name'], equals('Compat AES'));
      expect(entry['key'], equals('0123456789abcdef'));
      expect(entry['createdAt'], equals('2026-01-02T03:04:05.000Z'));

      final loaded = await service.getKeys();
      expect(loaded, hasLength(1));
      expect(loaded.first.key, equals('0123456789abcdef'));
      expect(await service.getLastUsedKeyId(), equals('aes-compat-1'));
    });

    test('RSAKeyStorageService uses rsa_key_pairs', () async {
      const service = RSAKeyStorageService();
      final pair = RSAKeyPair(
        id: 'rsa-compat-1',
        name: 'Compat RSA',
        publicKey: '-----BEGIN PUBLIC KEY-----\nABC\n-----END PUBLIC KEY-----',
        privateKey: '-----BEGIN PRIVATE KEY-----\nXYZ\n-----END PRIVATE KEY-----',
        createdAt: DateTime.utc(2026, 2, 3, 4, 5, 6),
      );

      await service.saveKeyPair(pair);

      final raw = await qryptSecureStorage.read(key: 'rsa_key_pairs');
      expect(raw, isNotNull);
      final decoded = jsonDecode(raw!) as List<dynamic>;
      expect(decoded, hasLength(1));
      final entry = Map<String, dynamic>.from(decoded.first as Map);
      expect(entry['id'], equals('rsa-compat-1'));
      expect(entry['name'], equals('Compat RSA'));
      expect(entry['publicKey'], equals(pair.publicKey));
      expect(entry['privateKey'], equals(pair.privateKey));

      final loaded = await service.getKeyPairs();
      expect(loaded, hasLength(1));
      expect(loaded.first.id, equals('rsa-compat-1'));
      expect(loaded.first.privateKey, equals(pair.privateKey));
    });

    test('KemKeyStorageService uses kem_key_pairs', () async {
      const service = KemKeyStorageService();
      final pair = QryptKEMKeyPair(
        id: 'kem-compat-1',
        name: 'Compat KEM',
        algorithm: 'ML-KEM-768',
        kemKeyPair: KEMKeyPair(
          publicKey: Uint8List.fromList([1, 2, 3, 4]),
          secretKey: Uint8List.fromList([5, 6, 7, 8]),
        ),
        createdAt: DateTime.utc(2026, 3, 4, 5, 6, 7),
      );

      await service.saveKeyPair(pair);

      final raw = await qryptSecureStorage.read(key: 'kem_key_pairs');
      expect(raw, isNotNull);
      final decoded = jsonDecode(raw!) as List<dynamic>;
      expect(decoded, hasLength(1));
      final entry = Map<String, dynamic>.from(decoded.first as Map);
      expect(entry['id'], equals('kem-compat-1'));
      expect(entry['name'], equals('Compat KEM'));
      expect(entry['algorithm'], equals('ML-KEM-768'));

      final loaded = await service.getKeyPairs();
      expect(loaded, hasLength(1));
      expect(loaded.first.id, equals('kem-compat-1'));
      expect(loaded.first.publicKey, equals(Uint8List.fromList([1, 2, 3, 4])));
      expect(loaded.first.secretKey, equals(Uint8List.fromList([5, 6, 7, 8])));
    });

    test('MlDsaKeyStorageService uses mldsa_key_pairs', () async {
      const service = MlDsaKeyStorageService();
      final pair = QryptMLDSAKeyPair.create(
        name: 'Compat DSA',
        algorithm: 'ML-DSA-65',
        signatureKeyPair: SignatureKeyPair(
          publicKey: Uint8List.fromList([10, 20, 30]),
          secretKey: Uint8List.fromList([40, 50, 60]),
        ),
      );

      await service.saveKeyPair(pair);

      final raw = await qryptSecureStorage.read(key: 'mldsa_key_pairs');
      expect(raw, isNotNull);
      final decoded = jsonDecode(raw!) as List<dynamic>;
      expect(decoded, hasLength(1));
      final entry = Map<String, dynamic>.from(decoded.first as Map);
      expect(entry['name'], equals('Compat DSA'));
      expect(entry['algorithm'], equals('ML-DSA-65'));

      final loaded = await service.getKeyPairs();
      expect(loaded, hasLength(1));
      expect(loaded.first.name, equals('Compat DSA'));
      expect(loaded.first.publicKey, equals(Uint8List.fromList([10, 20, 30])));
      expect(loaded.first.secretKey, equals(Uint8List.fromList([40, 50, 60])));
    });

    test('CustomMapStorageService uses custom_v2_obfuscation_profiles', () async {
      final map = V2MapGenerator.generate('latin');
      final saved = await CustomMapStorageService.instance.saveMap(
        name: 'Compat Map',
        map: map,
      );

      final raw = await qryptSecureStorage.read(
        key: 'custom_v2_obfuscation_profiles',
      );
      expect(raw, isNotNull);
      final decoded = jsonDecode(raw!) as List<dynamic>;
      expect(decoded, hasLength(1));
      final entry = Map<String, dynamic>.from(decoded.first as Map);
      expect(entry['name'], equals('Compat Map'));
      expect(entry['id'], equals(saved.id));

      await CustomMapStorageService.instance.loadAll();
      expect(CustomMapStorageService.instance.profiles, hasLength(1));
      expect(
        CustomMapStorageService.instance.profiles.first.name,
        equals('Compat Map'),
      );
    });

    test('ObfuscationMapRepository uses custom_obfuscation_profiles_v1', () async {
      await ObfuscationMapRepository.instance.setCustomMap(
        ObfuscationMethod.en1,
        const {'a': 'z', 'b': 'y'},
      );

      final raw = await qryptSecureStorage.read(
        key: 'custom_obfuscation_profiles_v1',
      );
      expect(raw, isNotNull);
      final decoded = jsonDecode(raw!) as List<dynamic>;
      expect(decoded, hasLength(1));
      final entry = Map<String, dynamic>.from(decoded.first as Map);
      expect(entry['id'], equals('en1'));

      await ObfuscationMapRepository.instance.reload();
      expect(
        ObfuscationMapRepository.instance.getMap(ObfuscationMethod.en1),
        equals(const {'a': 'z', 'b': 'y'}),
      );
    });
  });
}
