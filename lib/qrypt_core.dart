/// Pure-Dart, stateless Qrypt cryptographic engine, wire-format pipeline,
/// obfuscation, compression, and key-generation core.
///
/// This library has zero `package:flutter/*`, `flutter_riverpod`,
/// `flutter_secure_storage`, or persistence-layer dependencies and is
/// structured for direct extraction into a standalone `qrypt_core` pub package
/// usable by the Qrypt Flutter app, `qrypt_cli`, and messaging applications.
library;

// Bootstrap
export 'services/qrypt_core_init.dart';

// Models & wire-format enums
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

// Built-in obfuscation maps & pools
export 'resources/obfuscation/built_in_obfuscation_maps.dart';
export 'resources/obfuscation/built_in_v2_maps.dart';
export 'resources/obfuscation/v2_map_pools.dart';

// Core utilities
export 'services/core_logger.dart';
export 'services/memory_wiper.dart';

// Crypto, compression, obfuscation, and tagging primitives
export 'services/aes/aes_key_utils.dart';
export 'services/aes_encryption.dart';
export 'services/compression.dart';
export 'services/crypto.dart';
export 'services/kem/kem_crypto_service.dart';
export 'services/ml_dsa/ml_dsa_crypto_service.dart';
export 'services/obfuscation/obfuscation_service.dart';
export 'services/obfuscation/v2_map_generator.dart';
export 'services/oqs_loader.dart';
export 'services/rsa/rsa_crypto_service.dart';
export 'services/tag_manager.dart';

// Stateless pipeline & orchestration
export 'services/input_handler.dart';
export 'services/pipeline/aes_key_resolver.dart';
export 'services/pipeline/compression_stage.dart';
export 'services/pipeline/crypto_stage.dart';
export 'services/pipeline/payload_encoding_helpers.dart';
export 'services/pipeline/pipeline_prompt_delegate.dart';
export 'services/pipeline/signature_stage.dart';
