/// Pure-Dart Qrypt cryptographic engine, wire-format pipeline, obfuscation,
/// compression, and key-management core.
///
/// This library has zero `package:flutter/*`, `flutter_riverpod`, or
/// `flutter_secure_storage` dependencies and is structured so it can be
/// extracted directly into a standalone `qrypt_core` Dart package.
library;

// Models
export 'models/Qrypt.dart';
export 'models/aes_key.dart';
export 'models/compression_method.dart';
export 'models/custom_obfuscation_profile.dart';
export 'models/encryption_method.dart';
export 'models/exceptions.dart';
export 'models/kem_key_pair.dart';
export 'models/kyber_models.dart';
export 'models/ml_dsa_key_pair.dart';
export 'models/obfuscation_method.dart';
export 'models/obfuscation_profile.dart';
export 'models/rsa_key_pair.dart';
export 'models/sign_method.dart';

// Obfuscation resources
export 'resources/obfuscation/built_in_obfuscation_maps.dart';
export 'resources/obfuscation/built_in_v2_maps.dart';
export 'resources/obfuscation/v2_map_pools.dart';

// Core utilities & storage abstraction
export 'services/core_logger.dart';
export 'services/memory_wiper.dart';
export 'services/storage/key_value_store.dart';

// Crypto, compression, obfuscation, and tagging primitives
export 'services/aes/aes_key_storage_service.dart';
export 'services/aes/aes_key_utils.dart';
export 'services/aes_encryption.dart';
export 'services/compression.dart';
export 'services/crypto.dart';
export 'services/kem/kem_key_storage_service.dart';
export 'services/kem/kem_service.dart';
export 'services/ml_dsa/ml_dsa_key_service.dart';
export 'services/ml_dsa/ml_dsa_key_storage_service.dart';
export 'services/obfuscate.dart';
export 'services/obfuscation/custom_map_storage_service.dart';
export 'services/obfuscation/obfuscation_map_repository.dart';
export 'services/obfuscation/obfuscation_service.dart';
export 'services/obfuscation/v2_map_generator.dart';
export 'services/oqs_loader.dart';
export 'services/rsa/rsa_key_service.dart';
export 'services/rsa/rsa_key_storage_service.dart';
export 'services/tag_manager.dart';

// Pipeline & orchestration
export 'services/encryption_coordinator.dart';
export 'services/input_handler.dart';
export 'services/pipeline/compression_stage.dart';
export 'services/pipeline/crypto_stage.dart';
export 'services/pipeline/payload_encoding_helpers.dart';
export 'services/pipeline/pipeline_prompt_delegate.dart';
export 'services/pipeline/signature_stage.dart';
