import 'package:flutter/widgets.dart';

import '../../models/Qrypt.dart';
import '../../models/kem_key_pair.dart';
import '../../services/aes/aes_key_storage_service.dart';
import '../../services/input_handler.dart';
import '../../services/pipeline/compression_stage.dart';
import '../../services/pipeline/crypto_stage.dart';
import '../../services/pipeline/pipeline_prompt_delegate.dart';
import '../../services/pipeline/signature_stage.dart';
import 'flutter_pipeline_prompt_delegate.dart';

/// Flutter UI adapter around pure-Dart [InputHandler] that accepts a
/// [BuildContext] and builds a [FlutterPipelinePromptDelegate] automatically.
class FlutterInputHandler {
  final InputHandler _handler;
  final AesKeyStorageService _aesKeyStorage;
  final PipelinePromptDelegate Function(BuildContext context)?
      _promptDelegateFactory;

  FlutterInputHandler({
    AesKeyStorageService? aesKeyStorage,
    PipelinePromptDelegate? promptDelegate,
    PipelinePromptDelegate Function(BuildContext context)?
        promptDelegateFactory,
    CompressionStage compressionStage = const CompressionStage(),
    CryptoStage? cryptoStage,
    SignatureStage signatureStage = const SignatureStage(),
  })  : _aesKeyStorage = aesKeyStorage ?? const AesKeyStorageService(),
        _promptDelegateFactory = promptDelegateFactory,
        _handler = InputHandler(
          aesKeyResolver: aesKeyStorage ?? const AesKeyStorageService(),
          promptDelegate: promptDelegate,
          compressionStage: compressionStage,
          cryptoStage: cryptoStage,
          signatureStage: signatureStage,
        );

  PipelinePromptDelegate? _delegateFor(BuildContext? context) {
    if (context == null) return null;
    return _promptDelegateFactory?.call(context) ??
        FlutterPipelinePromptDelegate(
          context,
          aesKeyStorage: _aesKeyStorage,
        );
  }

  Qrypt handleCompression(Qrypt qrypt) => _handler.handleCompression(qrypt);

  Future<Qrypt> handleEncrypt(Qrypt qrypt) => _handler.handleEncrypt(qrypt);

  Future<Qrypt> handleSign(Qrypt qrypt) => _handler.handleSign(qrypt);

  Qrypt handleObfs(Qrypt qrypt) => _handler.handleObfs(qrypt);

  Qrypt handleDeObfs(Qrypt qrypt) => _handler.handleDeObfs(qrypt);

  Qrypt handleDeCompression(Qrypt qrypt) => _handler.handleDeCompression(qrypt);

  Future<Qrypt> handleProcess(Qrypt qrypt) => _handler.handleProcess(qrypt);

  Future<Qrypt> handleVerify(Qrypt qrypt, [BuildContext? context]) =>
      _handler.handleVerifyWithDelegate(qrypt, _delegateFor(context));

  Future<Qrypt> handleDecrypt(Qrypt qrypt, [BuildContext? buildContext]) =>
      _handler.handleDecryptWithDelegate(qrypt, _delegateFor(buildContext));

  Future<Qrypt> handleDeProcess(
    BuildContext? context,
    Qrypt qrypt,
    bool useTag,
  ) =>
      _handler.handleDeProcessWithDelegate(
        qrypt,
        useTag,
        promptDelegate: _delegateFor(context),
      );

  Future<Qrypt> handleKemProcess(Qrypt krypt, String publicKey) =>
      _handler.handleKemProcess(krypt, publicKey);

  Future<Qrypt> handleKemDeProcess(Qrypt krypt, QryptKEMKeyPair keyPair) =>
      _handler.handleKemDeProcess(krypt, keyPair);
}
