// Copyright (c) 2026 bardiakz
// SPDX-License-Identifier: MPL-2.0
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qrypt_core/qrypt_core.dart';
import 'package:qrypt/pages/settings_page.dart';
import 'package:qrypt/pages/widgets/kyber_widgets.dart';
import 'package:qrypt/pages/widgets/mode_switch.dart';
import 'package:qrypt/providers/aes_providers.dart';
import 'package:qrypt/providers/encryption_providers.dart';
import 'package:qrypt/providers/kem_providers.dart';
import 'package:qrypt/providers/ml_dsa_providers.dart';
import 'package:qrypt/providers/rsa_providers.dart';

import '../providers/resource_providers.dart';
import '../resources/constants.dart';
import '../resources/global_resources.dart';
import '../services/encryption_coordinator.dart';
import '../services/obfuscation/custom_map_storage_service.dart';
import '../services/settings/settings_storage_service.dart';
import 'key_management_page.dart';
import 'widgets/aes/aes_key_management_dialog.dart';
import 'widgets/aes/create_aes_key_dialog.dart';
import 'widgets/disclaimer_dialog.dart';
import 'widgets/encryption/decrypt_config_section.dart';
import 'widgets/encryption/encrypt_config_section.dart';
import 'widgets/encryption_output_panel.dart';
import 'widgets/flutter_memory_wiper.dart';
import 'widgets/flutter_pipeline_prompt_delegate.dart';
import 'widgets/web_storage_notice_banner.dart';

class EncryptionPage extends ConsumerStatefulWidget {
  const EncryptionPage({super.key});

  @override
  ConsumerState<EncryptionPage> createState() => _EncryptionPageState();
}

class _EncryptionPageState extends ConsumerState<EncryptionPage> {
  TextEditingController _encryptTextController = TextEditingController();
  TextEditingController _decryptTextController = TextEditingController();
  UndoHistoryController _encryptUndoController = UndoHistoryController();
  UndoHistoryController _decryptUndoController = UndoHistoryController();
  final List<ChangeNotifier> _pendingDisposables = <ChangeNotifier>[];

  final _encryptPublicKeyController = TextEditingController();
  final _decryptPublicKeyController = TextEditingController();
  TextEditingController _customAesKeyController = TextEditingController();
  TextEditingController _customDecryptAesKeyController =
      TextEditingController();
  UndoHistoryController _customEncryptAesUndoController =
      UndoHistoryController();
  UndoHistoryController _customDecryptAesUndoController =
      UndoHistoryController();
  final _mlKemPublicKeyController = TextEditingController();
  final _mlKemDecryptController = TextEditingController();
  final _dsaPublicKeyController = TextEditingController();
  final _rsaVerifyPublicKeyController = TextEditingController();

  bool _isKeyPromptActive = false;
  bool _isSwitchingMode = false;
  String _mlKemSharedSecret = '';

  // Metadata-only snapshot from the most recent successful decryption
  // (reset on input edit/clear/error; never retains decrypted plaintext).
  Qrypt? _lastDecryptSummary;
  int _handledWipeNonce = 0;

  // Tracks an in-flight encrypt/decrypt operation so dispose() can still wipe
  // input buffers and reset isProcessingProvider even if an awaited modal
  // dialog's Navigator is torn down and its Future never resolves.
  ProviderContainer? _inFlightContainer;
  Qrypt? _activeInFlightInput;
  bool _isDisposed = false;

  EncryptionCoordinator _createCoordinator() {
    final storage = ref.read(aesKeyStorageServiceProvider);
    return EncryptionCoordinator(aesKeyStorage: storage);
  }

  void _scheduleDispose(List<ChangeNotifier> notifiers) {
    _pendingDisposables.addAll(notifiers);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final n in notifiers) {
        if (_pendingDisposables.remove(n)) {
          n.dispose();
        }
      }
    });
  }

  @override
  void dispose() {
    _isDisposed = true;
    final pendingContainer = _inFlightContainer;
    final pendingInput = _activeInFlightInput;
    _inFlightContainer = null;
    _activeInFlightInput = null;
    if (pendingContainer != null) {
      Future<void>.microtask(() {
        _safeCleanupContainer(
          pendingContainer,
          inFlightInput: pendingInput,
          resetProcessing: true,
        );
      });
    }
    for (final n in List<ChangeNotifier>.from(_pendingDisposables)) {
      n.dispose();
    }
    _pendingDisposables.clear();
    FlutterMemoryWiper.wipeTextController(_encryptTextController);
    FlutterMemoryWiper.wipeTextController(_decryptTextController);
    FlutterMemoryWiper.wipeTextController(_customAesKeyController);
    FlutterMemoryWiper.wipeTextController(_customDecryptAesKeyController);
    _encryptTextController.dispose();
    _decryptTextController.dispose();
    _encryptUndoController.dispose();
    _decryptUndoController.dispose();
    _encryptPublicKeyController.dispose();
    _decryptPublicKeyController.dispose();
    _customAesKeyController.dispose();
    _customDecryptAesKeyController.dispose();
    _customEncryptAesUndoController.dispose();
    _customDecryptAesUndoController.dispose();
    _mlKemPublicKeyController.dispose();
    _mlKemDecryptController.dispose();
    _dsaPublicKeyController.dispose();
    _rsaVerifyPublicKeyController.dispose();
    super.dispose();
  }

  void _clearCurrentInput(bool isEncryptMode) {
    final oldController = isEncryptMode
        ? _encryptTextController
        : _decryptTextController;
    final oldUndoController = isEncryptMode
        ? _encryptUndoController
        : _decryptUndoController;
    FlutterMemoryWiper.wipeTextController(oldController);

    // Replacing the TextEditingController triggers Flutter's UndoHistory to
    // clear its internal undo/redo stack so Undo cannot resurrect cleared text.
    final freshController = TextEditingController();
    final freshUndoController = UndoHistoryController();

    ref.read(inputTextProvider.notifier).state = '';

    final prevInput = ref.read(inputQryptProvider);
    final currentEncrypt = ref.read(processedEncryptProvider);
    final currentDecrypt = ref.read(processedDecryptProvider);
    ref.read(inputQryptProvider.notifier).state =
        EncryptionCoordinator.createEmptyQrypt();

    if (!identical(prevInput, currentEncrypt) &&
        !identical(prevInput, currentDecrypt)) {
      MemoryWiper.wipeQrypt(prevInput);
    } else {
      // Shared with active output: zero any lingering input-side buffers
      // without clobbering the currently displayed output text.
      MemoryWiper.wipeBytes(prevInput.compressedText);
      prevInput.compressedText = Uint8List(0);
      prevInput.customKey = 'noCustomKey';
      prevInput.useCustomKey = false;
    }

    setState(() {
      if (isEncryptMode) {
        _encryptTextController = freshController;
        _encryptUndoController = freshUndoController;
      } else {
        _decryptTextController = freshController;
        _decryptUndoController = freshUndoController;
      }
      _mlKemSharedSecret = '';
      if (!isEncryptMode) {
        _lastDecryptSummary = null;
      }
    });
    ref.read(currentTextControllerProvider.notifier).state = freshController;
    _scheduleDispose([oldController, oldUndoController]);
  }

  void _clearCurrentOutput(bool isEncryptMode) {
    final prevOutput = isEncryptMode
        ? ref.read(processedEncryptProvider)
        : ref.read(processedDecryptProvider);
    final otherOutput = isEncryptMode
        ? ref.read(processedDecryptProvider)
        : ref.read(processedEncryptProvider);
    final prevInput = ref.read(inputQryptProvider);

    if (isEncryptMode) {
      ref.read(processedEncryptProvider.notifier).state =
          EncryptionCoordinator.createEmptyQrypt();
    } else {
      ref.read(processedDecryptProvider.notifier).state =
          EncryptionCoordinator.createEmptyQrypt();
    }

    if (identical(prevInput, prevOutput)) {
      ref.read(inputQryptProvider.notifier).state =
          EncryptionCoordinator.createEmptyQrypt();
    } else if (!isEncryptMode && !identical(prevInput, otherOutput)) {
      ref.read(inputQryptProvider.notifier).state =
          EncryptionCoordinator.createEmptyQrypt();
      MemoryWiper.wipeQrypt(prevInput);
    }

    if (!identical(prevOutput, otherOutput)) {
      MemoryWiper.wipeQrypt(prevOutput);
    }

    setState(() {
      _mlKemSharedSecret = '';
      if (!isEncryptMode) {
        _lastDecryptSummary = null;
      }
    });
  }

  /// Wipes and swaps every sensitive input/key controller and its undo history
  /// across both Encrypt and Decrypt modes, and clears ephemeral screen state.
  /// Invoked when Settings triggers "Clear All Saved Data".
  void _wipeAllControllersAndLocalState() {
    final oldEncryptController = _encryptTextController;
    final oldDecryptController = _decryptTextController;
    final oldEncryptUndo = _encryptUndoController;
    final oldDecryptUndo = _decryptUndoController;
    final oldCustomEncryptKey = _customAesKeyController;
    final oldCustomDecryptKey = _customDecryptAesKeyController;
    final oldCustomEncryptKeyUndo = _customEncryptAesUndoController;
    final oldCustomDecryptKeyUndo = _customDecryptAesUndoController;

    FlutterMemoryWiper.wipeTextController(oldEncryptController);
    FlutterMemoryWiper.wipeTextController(oldDecryptController);
    FlutterMemoryWiper.wipeTextController(oldCustomEncryptKey);
    FlutterMemoryWiper.wipeTextController(oldCustomDecryptKey);
    FlutterMemoryWiper.wipeTextController(_encryptPublicKeyController);
    FlutterMemoryWiper.wipeTextController(_decryptPublicKeyController);
    FlutterMemoryWiper.wipeTextController(_mlKemPublicKeyController);
    FlutterMemoryWiper.wipeTextController(_mlKemDecryptController);
    FlutterMemoryWiper.wipeTextController(_dsaPublicKeyController);
    FlutterMemoryWiper.wipeTextController(_rsaVerifyPublicKeyController);

    final freshEncryptController = TextEditingController();
    final freshDecryptController = TextEditingController();
    final freshEncryptUndo = UndoHistoryController();
    final freshDecryptUndo = UndoHistoryController();
    final freshCustomEncryptKey = TextEditingController();
    final freshCustomDecryptKey = TextEditingController();
    final freshCustomEncryptKeyUndo = UndoHistoryController();
    final freshCustomDecryptKeyUndo = UndoHistoryController();

    setState(() {
      _encryptTextController = freshEncryptController;
      _decryptTextController = freshDecryptController;
      _encryptUndoController = freshEncryptUndo;
      _decryptUndoController = freshDecryptUndo;
      _customAesKeyController = freshCustomEncryptKey;
      _customDecryptAesKeyController = freshCustomDecryptKey;
      _customEncryptAesUndoController = freshCustomEncryptKeyUndo;
      _customDecryptAesUndoController = freshCustomDecryptKeyUndo;
      _mlKemSharedSecret = '';
      _lastDecryptSummary = null;
    });

    final isEncryptMode = ref.read(appModeProvider) == AppMode.encrypt;
    ref.read(currentTextControllerProvider.notifier).state = isEncryptMode
        ? freshEncryptController
        : freshDecryptController;

    _scheduleDispose([
      oldEncryptController,
      oldDecryptController,
      oldEncryptUndo,
      oldDecryptUndo,
      oldCustomEncryptKey,
      oldCustomDecryptKey,
      oldCustomEncryptKeyUndo,
      oldCustomDecryptKeyUndo,
    ]);
  }

  /// Safely detaches/wipes an in-flight [Qrypt] input container and optionally
  /// resets [isProcessingProvider] using a pre-captured [ProviderContainer], so
  /// cleanup still succeeds even if [EncryptionPage] is unmounted mid-flight.
  void _safeCleanupContainer(
    ProviderContainer container, {
    Qrypt? inFlightInput,
    bool resetProcessing = false,
  }) {
    if (inFlightInput != null) {
      try {
        final activeEncrypt = container.read(processedEncryptProvider);
        final activeDecrypt = container.read(processedDecryptProvider);
        if (identical(container.read(inputQryptProvider), inFlightInput)) {
          container.read(inputQryptProvider.notifier).state =
              EncryptionCoordinator.createEmptyQrypt();
        }
        if (!identical(inFlightInput, activeEncrypt) &&
            !identical(inFlightInput, activeDecrypt)) {
          MemoryWiper.wipeQrypt(inFlightInput);
        }
      } catch (_) {
        MemoryWiper.wipeQrypt(inFlightInput);
      }
    }
    if (resetProcessing) {
      try {
        container.read(isProcessingProvider.notifier).state = false;
      } catch (_) {}
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _checkDisclaimer();
      _initAutoSelectAesKey();
      final isEncryptMode = ref.read(appModeProvider) == AppMode.encrypt;
      ref.read(currentTextControllerProvider.notifier).state = isEncryptMode
          ? _encryptTextController
          : _decryptTextController;
    });
  }

  Future<void> _checkDisclaimer() async {
    final accepted = await SettingsStorageService.isDisclaimerAccepted();
    if (!accepted && mounted) {
      await DisclaimerDialog.show(context, isFirstTime: true);
    }
  }

  Future<void> _initAutoSelectAesKey() async {
    final currentSelected = ref.read(selectedAESEncryptKeyProvider);
    if (currentSelected != null) return;

    final keyToSelect = await _createCoordinator().resolveInitialAesKey();
    if (keyToSelect == null || !mounted) return;
    if (ref.read(selectedAESEncryptKeyProvider) != null) return;

    ref.read(selectedAESEncryptKeyProvider.notifier).state = keyToSelect;
    _customAesKeyController.text = keyToSelect.key;
    ref.read(customEncryptAesKeyProvider.notifier).state = keyToSelect.key;
    if (ref.read(selectedAESDecryptKeyProvider) == null) {
      ref.read(selectedAESDecryptKeyProvider.notifier).state = keyToSelect;
      _customDecryptAesKeyController.text = keyToSelect.key;
      ref.read(customDecryptAesKeyProvider.notifier).state = keyToSelect.key;
    }
  }

  void _onSwipeLeft() {
    final currentMode = ref.read(appModeProvider);
    if (currentMode == AppMode.encrypt) {
      ref.read(appModeProvider.notifier).state = AppMode.decrypt;
      ref.read(inputTextProvider.notifier).state = _decryptTextController.text;
      HapticFeedback.lightImpact();
    }
  }

  void _onSwipeRight() {
    final currentMode = ref.read(appModeProvider);
    if (currentMode == AppMode.decrypt) {
      ref.read(appModeProvider.notifier).state = AppMode.encrypt;
      ref.read(inputTextProvider.notifier).state = _encryptTextController.text;
      HapticFeedback.lightImpact();
    }
  }

  void _handleHorizontalSwipe(DragEndDetails details) {
    const double sensitivity = 280.0;
    final velocity = details.primaryVelocity;
    if (velocity == null) return;
    if (velocity > sensitivity) {
      _onSwipeRight();
    } else if (velocity < -sensitivity) {
      _onSwipeLeft();
    }
  }

  void _onShortcutTriggerProcess() {
    if (ref.read(isProcessingProvider)) return;
    final isEncryptMode = ref.read(appModeProvider) == AppMode.encrypt;
    final defaultEncryption = ref.read(defaultEncryptionProvider);
    final selectedEncryption = ref.read(selectedEncryptionProvider);
    final selectedCompression = ref.read(selectedCompressionProvider);
    final useTagManually = ref.read(useTagProvider);
    final selectedObfuscation = ref.read(selectedObfuscationProvider);

    if (isEncryptMode) {
      _encrypt(
        defaultEncryption,
        selectedEncryption,
        selectedObfuscation,
        selectedCompression,
        useTagManually,
      );
    } else {
      final autoDetectTag = ref.read(autoDetectTagProvider);
      _decrypt(
        autoDetectTag,
        selectedEncryption,
        selectedObfuscation,
        selectedCompression,
      );
    }
  }

  void _onShortcutCopyOutput() {
    final isEncryptMode = ref.read(appModeProvider) == AppMode.encrypt;
    final outputText = isEncryptMode
        ? ref.read(processedEncryptProvider).text
        : ref.read(processedDecryptProvider).text;
    if (outputText.isNotEmpty) {
      copyToClipboard(outputText, context, isSensitive: !isEncryptMode);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No output to copy')),
      );
    }
  }

  void _onShortcutClearInput() {
    final isEncryptMode = ref.read(appModeProvider) == AppMode.encrypt;
    _clearCurrentInput(isEncryptMode);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Input cleared (Ctrl+L)'),
        duration: Duration(seconds: 1),
      ),
    );
  }

  void _onShortcutToggleMode() {
    final isEncryptMode = ref.read(appModeProvider) == AppMode.encrypt;
    if (isEncryptMode) {
      _onSwipeLeft();
    } else {
      _onSwipeRight();
    }
  }

  String _getInputFieldLabel(bool isEncryptMode, bool isMLKemMode) {
    if (isMLKemMode) {
      return isEncryptMode
          ? 'Key Exchange (Optional Note)'
          : 'Ciphertext to Decrypt';
    }
    return 'Message';
  }

  String _getInputFieldHint(bool isEncryptMode, bool isMLKemMode) {
    if (isMLKemMode) {
      return isEncryptMode
          ? 'Optional note (KEM ciphertext is generated automatically)...'
          : 'Paste ML-KEM ciphertext (with tag / obfuscation) to decapsulate...';
    }
    return 'Enter or paste text...';
  }

  void _registerListeners() {
    ref.listen(selectedEncryptionProvider, (previous, next) {
      if (previous != next && _mlKemSharedSecret.isNotEmpty) {
        setState(() {
          _mlKemSharedSecret = '';
        });
      }
    });
    ref.listen(appModeProvider, (previous, next) {
      if (previous != next) {
        if (_mlKemSharedSecret.isNotEmpty) {
          setState(() {
            _mlKemSharedSecret = '';
          });
        }
        if (previous != null) {
          final profiles = CustomMapStorageService.instance.profiles;
          _isSwitchingMode = true;
          try {
            if (previous == AppMode.encrypt && next == AppMode.decrypt) {
              ref.read(encryptSessionOptionsProvider.notifier).state =
                  captureCurrentEncryptOptionsFromWidget(ref).options;
              final decryptSession = ref.read(decryptSessionOptionsProvider);
              if (decryptSession != null) {
                final resolved = decryptSession.resolveAgainstProfiles(profiles);
                ref.read(selectedCompressionProvider.notifier).state =
                    resolved.compression;
                ref.read(selectedEncryptionProvider.notifier).state =
                    resolved.encryption;
                ref.read(selectedObfuscationProvider.notifier).state =
                    resolved.obfuscation;
                ref.read(selectedSignProvider.notifier).state = resolved.sign;
                ref.read(selectedCustomMapProvider.notifier).state =
                    resolved.findCustomProfile(profiles);
              }
            } else if (previous == AppMode.decrypt && next == AppMode.encrypt) {
              ref.read(decryptSessionOptionsProvider.notifier).state =
                  captureCurrentDecryptOptionsFromWidget(ref);
              final encryptSession = ref.read(encryptSessionOptionsProvider);
              if (encryptSession != null) {
                final resolved = encryptSession.resolveAgainstProfiles(profiles);
                ref.read(selectedCompressionProvider.notifier).state =
                    resolved.compression;
                ref.read(selectedEncryptionProvider.notifier).state =
                    resolved.encryption;
                ref.read(selectedObfuscationProvider.notifier).state =
                    resolved.obfuscation;
                ref.read(selectedSignProvider.notifier).state = resolved.sign;
                ref.read(useTagProvider.notifier).state = resolved.useTag;
                ref.read(selectedCustomMapProvider.notifier).state =
                    resolved.findCustomProfile(profiles);
              }
            }
          } finally {
            _isSwitchingMode = false;
          }
        }
      }
      ref.read(currentTextControllerProvider.notifier).state =
          next == AppMode.encrypt
          ? _encryptTextController
          : _decryptTextController;
    });
    final wipeNonce = ref.watch(memoryWipeNonceProvider);
    if (wipeNonce != _handledWipeNonce) {
      _handledWipeNonce = wipeNonce;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _wipeAllControllersAndLocalState();
        }
      });
    }
    ref.listen(memoryWipeNonceProvider, (previous, next) {
      if (next != _handledWipeNonce) {
        _handledWipeNonce = next;
        _wipeAllControllersAndLocalState();
      }
    });
    ref.listen(selectedAESEncryptKeyProvider, (previous, next) {
      if (next != null && _customAesKeyController.text != next.key) {
        _customAesKeyController.text = next.key;
      }
    });
    ref.listen(selectedAESDecryptKeyProvider, (previous, next) {
      if (next != null && _customDecryptAesKeyController.text != next.key) {
        _customDecryptAesKeyController.text = next.key;
      }
    });
    ref.listen(rsaDecryptPublicKeyProvider, (previous, next) {
      if (_decryptPublicKeyController.text != next) {
        _decryptPublicKeyController.text = next;
      }
    });
    ref.listen(rsaVerifyPublicKeyProvider, (previous, next) {
      if (_rsaVerifyPublicKeyController.text != next) {
        _rsaVerifyPublicKeyController.text = next;
      }
    });
    ref.listen(verifyMlDsaPublicKeyProvider, (previous, next) {
      if (_dsaPublicKeyController.text != next) {
        _dsaPublicKeyController.text = next;
      }
    });
    void persistIfRemembered() {
      if (_isSwitchingMode) return;
      if (!ref.read(rememberLastUsedOptionsProvider)) return;
      if (ref.read(appModeProvider) == AppMode.encrypt) {
        final snapshot = captureCurrentEncryptOptionsFromWidget(ref);
        SettingsStorageService.saveLastUsedEncryptOptions(snapshot);
      } else {
        final snapshot = captureCurrentDecryptOptionsFromWidget(ref);
        SettingsStorageService.saveLastUsedDecryptOptions(snapshot);
      }
    }

    ref.listen(defaultEncryptionProvider, (_, _) => persistIfRemembered());
    ref.listen(autoDetectTagProvider, (_, _) => persistIfRemembered());
    ref.listen(useTagProvider, (_, _) => persistIfRemembered());
    ref.listen(selectedEncryptionProvider, (_, _) => persistIfRemembered());
    ref.listen(selectedCompressionProvider, (_, _) => persistIfRemembered());
    ref.listen(selectedSignProvider, (_, _) => persistIfRemembered());
    ref.listen(selectedObfuscationProvider, (_, _) => persistIfRemembered());
    ref.listen(selectedCustomMapProvider, (_, _) => persistIfRemembered());
  }

  @override
  Widget build(BuildContext context) {
    final appMode = ref.watch(appModeProvider);
    final isEncryptMode = appMode == AppMode.encrypt;
    final primaryColor = ref.watch(primaryColorProvider);
    final defaultEncryption = ref.watch(defaultEncryptionProvider);
    final defaultPreset = ref.watch(defaultPresetProvider);
    final selectedEncryption = ref.watch(selectedEncryptionProvider);
    final fullScreenSwipe = ref.watch(fullScreenSwipeProvider);
    final effectiveEncryptMethod = defaultEncryption
        ? defaultPreset.encryption
        : selectedEncryption;
    final isMLKemMode = isEncryptMode
        ? effectiveEncryptMethod == EncryptionMethod.mlKem
        : selectedEncryption == EncryptionMethod.mlKem;
    final shouldShowKemSecret = isEncryptMode
        ? (isMLKemMode && _mlKemSharedSecret.isNotEmpty)
        : (_mlKemSharedSecret.isNotEmpty &&
              ref.watch(processedDecryptProvider).encryption ==
                  EncryptionMethod.mlKem);

    _registerListeners();

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.enter, control: true):
            _onShortcutTriggerProcess,
        const SingleActivator(LogicalKeyboardKey.enter, meta: true):
            _onShortcutTriggerProcess,
        const SingleActivator(
          LogicalKeyboardKey.keyC,
          control: true,
          shift: true,
        ): _onShortcutCopyOutput,
        const SingleActivator(
          LogicalKeyboardKey.keyC,
          meta: true,
          shift: true,
        ): _onShortcutCopyOutput,
        const SingleActivator(LogicalKeyboardKey.keyL, control: true):
            _onShortcutClearInput,
        const SingleActivator(LogicalKeyboardKey.keyL, meta: true):
            _onShortcutClearInput,
        const SingleActivator(LogicalKeyboardKey.keyM, control: true):
            _onShortcutToggleMode,
        const SingleActivator(LogicalKeyboardKey.keyM, meta: true):
            _onShortcutToggleMode,
      },
      child: Focus(
        autofocus: true,
        child: SafeArea(
          child: Scaffold(
            body: LayoutBuilder(
              builder: (context, constraints) {
                final horizontalMargin = constraints.maxWidth > 840
                    ? (constraints.maxWidth - 840) / 2 +
                          AppConstants.smallPadding
                    : AppConstants.smallPadding;
                return GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onHorizontalDragEnd: fullScreenSwipe
                      ? _handleHorizontalSwipe
                      : null,
                  child: ListView(
                    padding: EdgeInsets.symmetric(
                      horizontal: horizontalMargin,
                      vertical: AppConstants.smallPadding,
                    ),
                    children: [
                      // Header with mode switch and settings
                      GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onHorizontalDragEnd: fullScreenSwipe
                            ? null
                            : _handleHorizontalSwipe,
                        child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppConstants.smallPadding,
                          vertical: AppConstants.smallPadding,
                        ),
                        child: Row(
                          children: [
                            IconButton(
                              tooltip: 'Key Management',
                              onPressed: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (context) =>
                                        const KeyManagementPage(),
                                  ),
                                );
                              },
                              icon: const Icon(Icons.vpn_key_outlined),
                            ),
                            Expanded(
                              child: Center(
                                child: modeSwitch(
                                  context,
                                  appMode,
                                  primaryColor,
                                  ref,
                                  _encryptTextController,
                                  _decryptTextController,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Settings',
                              onPressed: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (context) => const SettingsPage(),
                                  ),
                                );
                              },
                              icon: const Icon(Icons.settings),
                            ),
                          ],
                        ),
                      ),
                    ),

                    const WebStorageNoticeBanner(),

                    if (isMLKemMode) ...[
                      const SizedBox(height: AppConstants.defaultPadding),
                      buildMLKemInfoContainer(
                        context: context,
                        primaryColor: primaryColor,
                      ),
                    ],

                    const SizedBox(height: AppConstants.defaultPadding),

                    buildSectionHeader(
                      title: _getInputFieldLabel(isEncryptMode, isMLKemMode),
                      characterCount:
                          ref.watch(inputTextProvider).length.toString(),
                      actions: [
                        buildActionButton(
                          icon: Icons.clear,
                          color: primaryColor,
                          onTap: () => _clearCurrentInput(isEncryptMode),
                          semanticLabel: 'Clear text',
                          tooltip: 'Clear input (Ctrl+L)',
                        ),
                        buildActionButton(
                          icon: Icons.content_paste,
                          color: primaryColor,
                          onTap: () async {
                            final pastedText = await pasteFromClipboard(
                              context,
                            );
                            if (pastedText != null) {
                              if (isEncryptMode) {
                                _encryptTextController.text = pastedText;
                                ref.read(inputTextProvider.notifier).state =
                                    _encryptTextController.text;
                              } else {
                                _decryptTextController.text = pastedText;
                                ref.read(inputTextProvider.notifier).state =
                                    _decryptTextController.text;
                                if (_lastDecryptSummary != null) {
                                  setState(() {
                                    _lastDecryptSummary = null;
                                  });
                                }
                              }
                            }
                          },
                          semanticLabel: 'Paste from clipboard',
                          tooltip: 'Paste from clipboard',
                        ),
                      ],
                    ),

                    const SizedBox(height: AppConstants.smallPadding),

                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppConstants.defaultPadding,
                      ),
                      child: TextField(
                        onChanged: (text) {
                          ref.read(inputTextProvider.notifier).state = text;
                          if (!isEncryptMode && _lastDecryptSummary != null) {
                            setState(() {
                              _lastDecryptSummary = null;
                            });
                          }
                        },
                        controller: isEncryptMode
                            ? _encryptTextController
                            : _decryptTextController,
                        undoController: isEncryptMode
                            ? _encryptUndoController
                            : _decryptUndoController,
                        enableIMEPersonalizedLearning: false,
                        maxLines: AppConstants.maxInputLines,
                        readOnly: isMLKemMode && isEncryptMode,
                        decoration: buildInputDecoration(
                          context: context,
                          primaryColor: primaryColor,
                          hintText: _getInputFieldHint(
                            isEncryptMode,
                            isMLKemMode,
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(height: AppConstants.defaultPadding),

                    if (isEncryptMode)
                      EncryptConfigSection(
                        primaryColor: primaryColor,
                        customAesKeyController: _customAesKeyController,
                        customAesKeyUndoController:
                            _customEncryptAesUndoController,
                        mlKemPublicKeyController: _mlKemPublicKeyController,
                        encryptPublicKeyController: _encryptPublicKeyController,
                        onEncryptPressed: () {
                          final defaultEncryption = ref.read(
                            defaultEncryptionProvider,
                          );
                          final enc = ref.read(selectedEncryptionProvider);
                          final obf = ref
                              .read(selectedObfuscationProvider)
                              .v2Equivalent;
                          final comp = ref.read(selectedCompressionProvider);
                          final useTag = ref.read(useTagProvider);
                          _encrypt(defaultEncryption, enc, obf, comp, useTag);
                        },
                      )
                    else
                      DecryptConfigSection(
                        primaryColor: primaryColor,
                        customDecryptAesKeyController:
                            _customDecryptAesKeyController,
                        customDecryptAesKeyUndoController:
                            _customDecryptAesUndoController,
                        decryptPublicKeyController: _decryptPublicKeyController,
                        rsaVerifyPublicKeyController:
                            _rsaVerifyPublicKeyController,
                        dsaPublicKeyController: _dsaPublicKeyController,
                        onDecryptPressed: () {
                          final autoDetect = ref.read(autoDetectTagProvider);
                          final enc = ref.read(selectedEncryptionProvider);
                          final obf = ref.read(selectedObfuscationProvider);
                          final comp = ref.read(selectedCompressionProvider);
                          _decrypt(autoDetect, enc, obf, comp);
                        },
                      ),

                    EncryptionOutputPanel(
                      primaryColor: primaryColor,
                      isEncryptMode: isEncryptMode,
                      isMLKemMode: isMLKemMode,
                      shouldShowKemSecret: shouldShowKemSecret,
                      mlKemSharedSecret: _mlKemSharedSecret,
                      lastDecryptSummary: _lastDecryptSummary,
                      onClearOutput: () => _clearCurrentOutput(isEncryptMode),
                      onKemKeySaved: () => setState(() {}),
                    ),
                  ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _encrypt(
    bool defaultEncryption,
    EncryptionMethod selectedEncryption,
    ObfuscationMethod selectedObfuscation,
    CompressionMethod selectedCompression,
    bool useTagManually,
  ) async {
    if (_isKeyPromptActive || ref.read(isProcessingProvider)) return;

    final coordinator = _createCoordinator();
    final profiles = CustomMapStorageService.instance.profiles;
    final resolvedDefaultPreset = ref
        .read(defaultPresetProvider)
        .resolveAgainstProfiles(profiles);
    final effectiveEncryption = defaultEncryption
        ? resolvedDefaultPreset.encryption
        : selectedEncryption;
    final effectiveCustomMap = defaultEncryption
        ? resolvedDefaultPreset.findCustomProfile(profiles)
        : ref.read(selectedCustomMapProvider);

    if (effectiveEncryption != EncryptionMethod.mlKem &&
        _encryptTextController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter text to encrypt')),
      );
      return;
    }

    final isAes = EncryptionCoordinator.isAesMethod(effectiveEncryption);
    String aesKeyToUse = '';
    AESKey? activeAesKey = ref.read(selectedAESEncryptKeyProvider);

    if (isAes) {
      _isKeyPromptActive = true;
      try {
        final resolution = await coordinator.resolveEncryptAesKey(
          selectedKey: activeAesKey,
          typedKey: _customAesKeyController.text,
        );
        if (!mounted) return;

        if (resolution.selectedKeyWasDeleted) {
          ref.read(selectedAESEncryptKeyProvider.notifier).state = null;
        }
        activeAesKey = resolution.validatedSavedKey;
        aesKeyToUse = resolution.aesKeyToUse;

        if (resolution.needsUserPrompt) {
          AESKey? chosenKey;
          if (resolution.hasSavedKeys) {
            await showDialog(
              context: context,
              builder: (ctx) => AESKeyManagementDialog(
                primaryColor: ref.read(primaryColorProvider),
                onKeySelected: (k) {
                  chosenKey = k;
                },
              ),
            );
          } else {
            chosenKey = await showDialog<AESKey>(
              context: context,
              builder: (ctx) => CreateAESKeyDialog(
                primaryColor: ref.read(primaryColorProvider),
              ),
            );
          }

          if (!mounted) return;
          if (chosenKey == null) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Encryption cancelled: AES key required.'),
              ),
            );
            return;
          }

          if (EncryptionCoordinator.isAes192Key(chosenKey!.key)) {
            final messenger = ScaffoldMessenger.of(context);
            messenger.clearSnackBars();
            messenger.showSnackBar(
              SnackBar(
                content: Text(
                  'AES-192 key "${chosenKey!.name}" is decrypt-only and wasn\'t selected for encryption. Choose or create a 128-bit or 256-bit key.',
                ),
              ),
            );
            return;
          }

          activeAesKey = chosenKey;
          ref.read(selectedAESEncryptKeyProvider.notifier).state = chosenKey;
          _customAesKeyController.text = chosenKey!.key;
          ref.read(customEncryptAesKeyProvider.notifier).state = chosenKey!.key;
          aesKeyToUse = chosenKey!.key;
        }

        final validationError = validateAesKey(aesKeyToUse);
        if (validationError != null) {
          if (mounted) {
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(SnackBar(content: Text(validationError)));
          }
          return;
        }
        if (EncryptionCoordinator.isAes192Key(aesKeyToUse)) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'AES-192 is decrypt-only (legacy compatibility). Use a 128-bit or 256-bit key for new messages.',
                ),
              ),
            );
          }
          return;
        }
      } finally {
        _isKeyPromptActive = false;
      }
    }

    final container = ProviderScope.containerOf(context, listen: false);
    _inFlightContainer = container;
    ref.read(isProcessingProvider.notifier).state = true;
    Qrypt? inFlightInput;

    try {
      if (effectiveEncryption != EncryptionMethod.mlKem &&
          _mlKemSharedSecret.isNotEmpty) {
        setState(() {
          _mlKemSharedSecret = '';
        });
      }

      final payload = coordinator.buildEncryptPayload(
        EncryptPayloadRequest(
          inputText: _encryptTextController.text,
          defaultEncryption: defaultEncryption,
          defaultPreset: resolvedDefaultPreset,
          selectedEncryption: selectedEncryption,
          selectedObfuscation: selectedObfuscation,
          selectedCompression: selectedCompression,
          selectedSign: ref.read(selectedSignProvider),
          useTagManually: useTagManually,
          aesKeyToUse: aesKeyToUse,
          selectedCustomMap: effectiveCustomMap,
          kemReceiverPublicKey: _mlKemPublicKeyController.text,
          selectedRsaEncryptKeyPair: ref.read(
            selectedRSAEncryptKeyPairProvider,
          ),
          rsaReceiverPublicKey: ref.read(publicKeyProvider),
          selectedRsaSignKeyPair: ref.read(selectedRSASignKeyPairProvider),
          selectedMlDsaSignKeyPair: ref.read(selectedMlDsaSignKeyPairProvider),
        ),
      );

      final prevEncrypt = ref.read(processedEncryptProvider);
      inFlightInput = payload;
      _activeInFlightInput = payload;
      ref.read(inputQryptProvider.notifier).state = payload;

      final result = await coordinator.executeEncrypt(
        payload,
        captureKemSharedSecret: effectiveEncryption == EncryptionMethod.mlKem,
      );

      if (!mounted) {
        _safeCleanupContainer(container, inFlightInput: result.processed);
        return;
      }

      ref.read(processedEncryptProvider.notifier).state = result.processed;
      _activeInFlightInput = null;
      if (!identical(prevEncrypt, result.processed) &&
          !identical(prevEncrypt, ref.read(processedDecryptProvider))) {
        MemoryWiper.wipeQrypt(prevEncrypt);
      }

      if (result.encodedKemSharedSecret.isNotEmpty) {
        setState(() {
          _mlKemSharedSecret = result.encodedKemSharedSecret;
        });
      } else if (_mlKemSharedSecret.isNotEmpty) {
        setState(() {
          _mlKemSharedSecret = '';
        });
      }

      if (isAes && activeAesKey != null) {
        await coordinator.recordLastUsedAesKey(activeAesKey.id);
        if (!mounted) return;
        if (ref.read(selectedAESDecryptKeyProvider) == null) {
          ref.read(selectedAESDecryptKeyProvider.notifier).state = activeAesKey;
          _customDecryptAesKeyController.text = activeAesKey.key;
          ref.read(customDecryptAesKeyProvider.notifier).state =
              activeAesKey.key;
        }
      }
    } catch (e) {
      _safeCleanupContainer(
        container,
        inFlightInput:
            inFlightInput ?? (mounted ? ref.read(inputQryptProvider) : null),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Encryption failed: ${e.toString()}')),
        );
      }
    } finally {
      _inFlightContainer = null;
      _activeInFlightInput = null;
      if (!_isDisposed) {
        _safeCleanupContainer(container, resetProcessing: true);
      }
    }
  }

  Future<void> _decrypt(
    bool autoDetectTag,
    EncryptionMethod selectedEncryption,
    ObfuscationMethod selectedObfuscation,
    CompressionMethod selectedCompression,
  ) async {
    if (ref.read(isProcessingProvider)) return;

    final cleanDecryptText = _decryptTextController.text.trim();
    if (cleanDecryptText.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter text to decrypt')),
      );
      return;
    }

    final storage = ref.read(aesKeyStorageServiceProvider);
    final coordinator = EncryptionCoordinator(aesKeyStorage: storage);
    final container = ProviderScope.containerOf(context, listen: false);
    _inFlightContainer = container;
    ref.read(isProcessingProvider.notifier).state = true;
    Qrypt? inFlightInput;

    if (_lastDecryptSummary != null) {
      setState(() {
        _lastDecryptSummary = null;
      });
    }

    try {
      final keyResolution = await coordinator.resolveDecryptAesKey(
        selectedDecryptKey: ref.read(selectedAESDecryptKeyProvider),
        typedDecryptKey: _customDecryptAesKeyController.text,
        activeEncryptKey: ref.read(selectedAESEncryptKeyProvider),
      );
      if (!mounted) return;

      if (keyResolution.selectedDecryptKeyWasDeleted) {
        ref.read(selectedAESDecryptKeyProvider.notifier).state = null;
      }

      final payload = coordinator.buildDecryptPayload(
        DecryptPayloadRequest(
          ciphertext: cleanDecryptText,
          autoDetectTag: autoDetectTag,
          selectedEncryption: selectedEncryption,
          selectedObfuscation: selectedObfuscation,
          selectedCompression: selectedCompression,
          selectedSign: ref.read(selectedSignProvider),
          aesKeyToUse: keyResolution.aesKeyToUse,
          selectedCustomMap: ref.read(selectedCustomMapProvider),
          selectedKemDecryptKeyPair: ref.read(
            selectedKemDecryptKeyPairProvider,
          ),
          selectedRsaDecryptKeyPair: ref.read(
            selectedRSADecryptKeyPairProvider,
          ),
          rsaDecryptPublicKey: ref.read(rsaDecryptPublicKeyProvider),
          rsaVerifyPublicKey: ref.read(rsaVerifyPublicKeyProvider),
          mlDsaVerifyPublicKey: ref.read(verifyMlDsaPublicKeyProvider),
        ),
      );

      final prevDecrypt = ref.read(processedDecryptProvider);
      inFlightInput = payload;
      _activeInFlightInput = payload;
      ref.read(inputQryptProvider.notifier).state = payload;
      if (!mounted) {
        _safeCleanupContainer(container, inFlightInput: payload);
        return;
      }

      final result = await coordinator.executeDecrypt(
        payload,
        useTag: autoDetectTag,
        promptDelegate: FlutterPipelinePromptDelegate(
          context,
          aesKeyStorage: storage,
        ),
      );

      if (!mounted) {
        _safeCleanupContainer(container, inFlightInput: result.processed);
        return;
      }

      ref.read(processedDecryptProvider.notifier).state = result.processed;
      _activeInFlightInput = null;
      if (!identical(prevDecrypt, result.processed) &&
          !identical(prevDecrypt, ref.read(processedEncryptProvider))) {
        MemoryWiper.wipeQrypt(prevDecrypt);
      }

      setState(() {
        _lastDecryptSummary = result.summary;
        _mlKemSharedSecret = result.encodedKemSharedSecret;
      });
    } catch (e) {
      _safeCleanupContainer(
        container,
        inFlightInput:
            inFlightInput ?? (mounted ? ref.read(inputQryptProvider) : null),
      );
      if (mounted) {
        setState(() {
          _lastDecryptSummary = null;
        });
        if (autoDetectTag &&
            e is FormatException &&
            e.message == 'Invalid tag format') {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text(
                'No tag found. Turn off Auto-detect to decrypt with manual options.',
              ),
              action: SnackBarAction(
                label: 'Manual',
                onPressed: () {
                  final profiles = CustomMapStorageService.instance.profiles;
                  final preset = ref
                      .read(defaultDecryptPresetProvider)
                      .resolveAgainstProfiles(profiles);
                  ref.read(autoDetectTagProvider.notifier).state = false;
                  ref.read(selectedCompressionProvider.notifier).state =
                      preset.compression;
                  ref.read(selectedEncryptionProvider.notifier).state =
                      preset.encryption;
                  ref.read(selectedObfuscationProvider.notifier).state =
                      preset.obfuscation;
                  ref.read(selectedSignProvider.notifier).state = preset.sign;
                  ref.read(selectedCustomMapProvider.notifier).state = preset
                      .findCustomProfile(profiles);
                  ref.read(decryptSessionOptionsProvider.notifier).state =
                      preset.copyWith(autoDetectTag: false);
                },
              ),
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Decryption failed: ${e.toString()}')),
          );
        }
      }
    } finally {
      _inFlightContainer = null;
      _activeInFlightInput = null;
      if (!_isDisposed) {
        _safeCleanupContainer(container, resetProcessing: true);
      }
    }
  }
}
