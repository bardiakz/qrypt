// Copyright (c) 2026 bardiakz
// SPDX-License-Identifier: MPL-2.0
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import 'dart:convert';

import 'package:flutter/material.dart';

import 'package:qrypt_core/qrypt_core.dart';
import '../../../services/aes/aes_key_storage_service.dart';
import '../flutter_memory_wiper.dart';

/// Prompts the user to choose a saved AES key (preselecting the last-used key
/// or the sole saved key when available) or enter a custom AES key manually.
Future<String?> showCustomAesKeyPromptDialog(
  BuildContext context, {
  AesKeyStorageService aesKeyStorage = const AesKeyStorageService(),
}) async {
  final List<AESKey> savedKeys = await aesKeyStorage.getKeys();
  final lastUsedId = await aesKeyStorage.getLastUsedKeyId();
  if (!context.mounted) return null;

  AESKey? initialSavedKey;
  if (lastUsedId != null) {
    final matches = savedKeys.where((k) => k.id == lastUsedId);
    if (matches.isNotEmpty) {
      initialSavedKey = matches.first;
    }
  } else if (savedKeys.length == 1) {
    initialSavedKey = savedKeys.first;
  }

  return showDialog<String>(
    context: context,
    barrierDismissible: false, // Force user to make a choice
    builder: (BuildContext dialogContext) {
      return CustomAesKeyPromptDialog(
        savedKeys: savedKeys,
        initialSavedKey: initialSavedKey,
      );
    },
  );
}

/// Dialog allowing the user to pick a saved AES key or enter a raw/encoded
/// AES key manually during decryption. Wipes controller buffers on dispose.
class CustomAesKeyPromptDialog extends StatefulWidget {
  final List<AESKey> savedKeys;
  final AESKey? initialSavedKey;

  const CustomAesKeyPromptDialog({
    super.key,
    required this.savedKeys,
    required this.initialSavedKey,
  });

  @override
  State<CustomAesKeyPromptDialog> createState() =>
      _CustomAesKeyPromptDialogState();
}

class _CustomAesKeyPromptDialogState extends State<CustomAesKeyPromptDialog> {
  final TextEditingController _keyController = TextEditingController();
  final UndoHistoryController _undoController = UndoHistoryController();
  AESKey? _selectedSavedKey;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _selectedSavedKey = widget.initialSavedKey;
    if (_selectedSavedKey != null) {
      _keyController.text = _selectedSavedKey!.key;
      _errorText = validateAesKey(_selectedSavedKey!.key);
    }
  }

  @override
  void dispose() {
    FlutterMemoryWiper.wipeTextController(_keyController);
    _keyController.dispose();
    _undoController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.key, color: Colors.orange, size: 24),
          SizedBox(width: 8),
          Text('AES Key Required'),
        ],
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'An AES key is required to decrypt this content. Select a saved key or enter one manually.\n\nNote: Messages encrypted with Qrypt v4\'s built-in default key cannot be decrypted in v5+. Please use a v4.x release for those messages.',
                style: TextStyle(fontSize: 14),
              ),
              const SizedBox(height: 16),
              if (widget.savedKeys.isNotEmpty) ...[
                DropdownButtonFormField<AESKey>(
                  initialValue: _selectedSavedKey,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Choose Saved Key',
                    prefixIcon: Icon(Icons.bookmark_outline),
                    border: OutlineInputBorder(),
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                  ),
                  hint: const Text('Select a saved key...'),
                  items: widget.savedKeys.map((k) {
                    return DropdownMenuItem<AESKey>(
                      value: k,
                      child: Text('${k.name} (${k.bitLength}-bit)'),
                    );
                  }).toList(),
                  onChanged: (k) {
                    if (k != null) {
                      setState(() {
                        _selectedSavedKey = k;
                        _keyController.text = k.key;
                        _errorText = validateAesKey(k.key);
                      });
                    }
                  },
                ),
                const SizedBox(height: 12),
                const Row(
                  children: [
                    Expanded(child: Divider()),
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: 8),
                      child: Text(
                        'OR ENTER MANUALLY',
                        style: TextStyle(
                          fontSize: 10,
                          color: Colors.grey,
                        ),
                      ),
                    ),
                    Expanded(child: Divider()),
                  ],
                ),
                const SizedBox(height: 12),
              ],
              TextField(
                controller: _keyController,
                undoController: _undoController,
                enableIMEPersonalizedLearning: false,
                decoration: InputDecoration(
                  labelText: 'Enter Custom AES Key',
                  hintText: '16/24/32 chars, or 24/44 Base64, 48/64 Hex',
                  prefixIcon: const Icon(Icons.vpn_key),
                  border: const OutlineInputBorder(),
                  errorText: _errorText,
                  helperText: _keyController.text.isEmpty ||
                          validateAesKey(_keyController.text) != null
                      ? null
                      : () {
                          final t = _keyController.text.trim();
                          if (t.length == 24 && t.endsWith('==')) {
                            return 'Valid AES key (128-bit Base64)';
                          }
                          if (t.length == 48) {
                            return 'Valid AES key (192-bit Hex)';
                          }
                          if (t.length == 44) {
                            return 'Valid AES key (256-bit Base64)';
                          }
                          if (t.length == 64) {
                            return 'Valid AES key (256-bit Hex)';
                          }
                          return 'Valid AES key (${utf8.encode(t).length * 8}-bit)';
                        }(),
                ),
                obscureText: true, // Obscure input for security
                maxLines: 1,
                autofocus: widget.savedKeys.isEmpty,
                onChanged: (value) {
                  setState(() {
                    _selectedSavedKey = null;
                    _errorText = validateAesKey(value);
                  });
                },
              ),
              const SizedBox(height: 8),
              Text(
                '• AES-128: 16 bytes (or 24-char Base64)\n• AES-192: 24 bytes (or 48-char Hex)\n• AES-256: 32 bytes (or 44-char Base64 / 64-char Hex)',
                style: TextStyle(fontSize: 12, color: Colors.grey[600]),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(null),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _errorText != null ||
                  _keyController.text.trim().isEmpty ||
                  validateAesKey(_keyController.text.trim()) != null
              ? null
              : () {
                  final key = _keyController.text.trim();
                  if (validateAesKey(key) == null) {
                    Navigator.of(context).pop(key);
                  }
                },
          child: const Text('Decrypt'),
        ),
      ],
    );
  }
}
