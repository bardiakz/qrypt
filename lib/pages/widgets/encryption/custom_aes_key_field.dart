// Copyright (c) 2026 bardiakz
// SPDX-License-Identifier: MPL-2.0
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:qrypt_core/qrypt_core.dart';
import '../../../providers/aes_providers.dart';
import '../../../providers/encryption_providers.dart';
import '../../../resources/constants.dart';
import '../../../resources/global_resources.dart';
import '../../../services/encryption_coordinator.dart';
import '../aes/create_aes_key_dialog.dart';

/// Custom AES key text field with visibility toggle, paste, random generation
/// (encrypt mode), and quick-save to secure storage.
class CustomAesKeyField extends ConsumerStatefulWidget {
  final TextEditingController controller;
  final UndoHistoryController undoController;
  final Color primaryColor;
  final bool isEncryptMode;

  const CustomAesKeyField({
    super.key,
    required this.controller,
    required this.undoController,
    required this.primaryColor,
    required this.isEncryptMode,
  });

  @override
  ConsumerState<CustomAesKeyField> createState() => _CustomAesKeyFieldState();
}

class _CustomAesKeyFieldState extends ConsumerState<CustomAesKeyField> {
  bool _isObscured = true;

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final keyProvider = widget.isEncryptMode
        ? customEncryptAesKeyProvider
        : customDecryptAesKeyProvider;

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppConstants.defaultPadding,
      ),
      child: TextField(
        controller: controller,
        undoController: widget.undoController,
        obscureText: _isObscured,
        enableIMEPersonalizedLearning: false,
        onChanged: (value) {
          ref.read(keyProvider.notifier).state = value;
          setState(() {});
        },
        decoration: buildInputDecoration(
          context: context,
          primaryColor: widget.primaryColor,
          labelText: 'Custom AES Key',
          hintText: widget.isEncryptMode
              ? '16 or 32 bytes (24/44 Base64 or 64 Hex)'
              : '16, 24, or 32 characters',
          errorText: controller.text.isEmpty
              ? null
              : (validateAesKey(controller.text) ??
                    (widget.isEncryptMode &&
                            EncryptionCoordinator.isAes192Key(controller.text)
                        ? 'AES-192 is decrypt-only. Use a 128-bit or 256-bit key for encryption.'
                        : null)),
          suffixIcon: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                icon: Icon(
                  _isObscured
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  size: 20,
                  color: Colors.blueGrey,
                ),
                tooltip: _isObscured ? 'Show key' : 'Hide key',
                visualDensity: VisualDensity.compact,
                onPressed: () {
                  setState(() {
                    _isObscured = !_isObscured;
                  });
                },
              ),
              IconButton(
                icon: const Icon(
                  Icons.content_paste_go,
                  size: 20,
                  color: Colors.blueGrey,
                ),
                tooltip: 'Paste from clipboard',
                visualDensity: VisualDensity.compact,
                onPressed: () async {
                  final pastedText = await pasteFromClipboard(context);
                  if (pastedText != null) {
                    controller.text = pastedText;
                    ref.read(keyProvider.notifier).state = pastedText;
                    if (mounted) setState(() {});
                  }
                },
              ),
              if (widget.isEncryptMode) ...[
                IconButton(
                  icon: const Icon(
                    Icons.casino_outlined,
                    size: 20,
                    color: Colors.blueGrey,
                  ),
                  tooltip: 'Generate random key',
                  visualDensity: VisualDensity.compact,
                  onPressed: () {
                    final randomKey = generateRandomAesKey();
                    controller.text = randomKey;
                    ref.read(keyProvider.notifier).state = randomKey;
                    setState(() {});
                  },
                ),
              ],
              IconButton(
                icon: const Icon(
                  Icons.bookmark_add_outlined,
                  size: 20,
                  color: Colors.blueGrey,
                ),
                tooltip: 'Save key',
                visualDensity: VisualDensity.compact,
                onPressed: () async {
                  final keyText = controller.text.trim();
                  if (keyText.isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Enter a key before saving'),
                      ),
                    );
                    return;
                  }
                  final error = validateAesKey(keyText);
                  if (error != null) {
                    ScaffoldMessenger.of(
                      context,
                    ).showSnackBar(SnackBar(content: Text(error)));
                    return;
                  }
                  final savedKey = await showDialog<AESKey>(
                    context: context,
                    builder: (ctx) => CreateAESKeyDialog(
                      primaryColor: widget.primaryColor,
                      initialKey: keyText,
                    ),
                  );
                  if (savedKey != null && mounted) {
                    controller.text = savedKey.key;
                    ref.read(keyProvider.notifier).state = savedKey.key;
                    final selProvider = widget.isEncryptMode
                        ? selectedAESEncryptKeyProvider
                        : selectedAESDecryptKeyProvider;
                    ref.read(selProvider.notifier).state = savedKey;
                    setState(() {});
                  }
                },
              ),
            ],
          ),
        ),
        maxLines: 1,
      ),
    );
  }
}
