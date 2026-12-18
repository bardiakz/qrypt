// Copyright (c) 2026 bardiakz
// SPDX-License-Identifier: MPL-2.0
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import 'package:flutter/material.dart';

import 'package:qrypt_core/qrypt_core.dart';
import '../../services/aes/aes_key_storage_service.dart';
import 'aes/custom_aes_key_prompt_dialog.dart';
import 'custom_map_picker_dialog.dart';
import 'ml_dsa/ml_dsa_key_selection_dialog.dart';
import 'ml_kem/kem_key_selection_dialog.dart';
import 'rsa/RSA_key_selection_dialog.dart';
import 'rsa/rsa_public_key_input_dialog.dart';

/// Flutter Material implementation of [PipelinePromptDelegate] that renders
/// modal dialogs and [ScaffoldMessenger] status banners using a [BuildContext].
class FlutterPipelinePromptDelegate implements PipelinePromptDelegate {
  final BuildContext _context;
  final Color primaryColor;
  final AesKeyStorageService _aesKeyStorage;

  const FlutterPipelinePromptDelegate(
    this._context, {
    this.primaryColor = Colors.blue,
    AesKeyStorageService aesKeyStorage = const AesKeyStorageService(),
  }) : _aesKeyStorage = aesKeyStorage;

  @override
  bool get isAvailable => _context.mounted;

  @override
  Future<CustomObfuscationProfile?> promptCustomMap({
    required String title,
    required String message,
  }) {
    if (!_context.mounted) return Future.value(null);
    return showCustomMapPickerDialog(
      _context,
      title: title,
      message: message,
    );
  }

  @override
  Future<String?> promptAesKey() {
    if (!_context.mounted) return Future.value(null);
    return showCustomAesKeyPromptDialog(
      _context,
      aesKeyStorage: _aesKeyStorage,
    );
  }

  @override
  Future<String?> promptRsaVerifyPublicKey({
    required String title,
    required String message,
  }) {
    if (!_context.mounted) return Future.value(null);
    return showRSAPublicKeyInputDialog(
      context: _context,
      primaryColor: primaryColor,
      title: title,
      message: message,
    );
  }

  @override
  Future<String?> promptMlDsaVerifyPublicKey({
    required String title,
    required String message,
  }) {
    if (!_context.mounted) return Future.value(null);
    return showMlDsaPublicKeyInputDialog(
      context: _context,
      primaryColor: primaryColor,
      title: title,
      message: message,
    );
  }

  @override
  Future<RsaDecryptKeySelection?> promptRsaDecryptKeyPair({
    required String title,
    required String message,
    required bool publicKeyRequired,
  }) async {
    if (!_context.mounted) return null;
    String? capturedSenderPublicKey;
    final selectedKeyPair = await showRSAKeySelectionDialog(
      context: _context,
      primaryColor: primaryColor,
      title: title,
      message: message,
      publicKeyRequired: publicKeyRequired,
      onPublicKeySelected: (key) {
        capturedSenderPublicKey = key;
      },
    );
    if (selectedKeyPair == null) return null;
    return RsaDecryptKeySelection(
      keyPair: selectedKeyPair,
      senderPublicKey: capturedSenderPublicKey,
    );
  }

  @override
  Future<QryptKEMKeyPair?> promptKemDecryptKeyPair({
    required String title,
    required String message,
  }) {
    if (!_context.mounted) return Future.value(null);
    return showKemKeySelectionDialog(
      context: _context,
      primaryColor: primaryColor,
      title: title,
      message: message,
      publicKeyRequired: false,
    );
  }

  @override
  void showStatusMessage(String message, {bool isError = false}) {
    if (!_context.mounted) return;
    ScaffoldMessenger.of(_context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red : Colors.green,
      ),
    );
  }
}
