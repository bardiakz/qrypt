// Copyright (c) 2026 bardiakz
// SPDX-License-Identifier: MPL-2.0
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:qrypt_core/qrypt_core.dart';
import '../../../providers/kem_providers.dart';
import '../../../providers/ml_dsa_providers.dart';
import '../../../providers/rsa_providers.dart';
import '../../../resources/constants.dart';
import '../asymmetric_selector_header.dart';
import '../ml_dsa/ml_dsa_key_management_dialog.dart';
import '../ml_kem/kem_key_management_dialog.dart';
import '../qr/qr_share_dialog.dart';
import '../rsa/rsa_key_management_dialog.dart';

({List<RSAKeyPair> items, RSAKeyPair? selected, bool defaultedToFirst})
_resolveRsaKeys(WidgetRef ref, List<RSAKeyPair> keys) {
  final preferred =
      ref.watch(selectedRSADecryptKeyPairProvider) ??
      ref.watch(selectedRSAEncryptKeyPairProvider);
  return resolveSelectedKeyPair<RSAKeyPair>(keys, preferred, (kp) => kp.id);
}

({
  List<QryptKEMKeyPair> items,
  QryptKEMKeyPair? selected,
  bool defaultedToFirst,
})
_resolveKemKeys(WidgetRef ref, List<QryptKEMKeyPair> keys) {
  final preferred =
      ref.watch(selectedKemDecryptKeyPairProvider) ??
      ref.watch(selectedKemEncryptKeyPairProvider);
  return resolveSelectedKeyPair<QryptKEMKeyPair>(
    keys,
    preferred,
    (kp) => kp.id,
  );
}

({
  List<QryptMLDSAKeyPair> items,
  QryptMLDSAKeyPair? selected,
  bool defaultedToFirst,
})
_resolveMlDsaKeys(WidgetRef ref, List<QryptMLDSAKeyPair> keys) {
  final preferred =
      ref.watch(selectedMlDsaSignKeyPairProvider) ??
      ref.watch(selectedMlDsaVerifyKeyPairProvider);
  return resolveSelectedKeyPair<QryptMLDSAKeyPair>(
    keys,
    preferred,
    (kp) => kp.id,
  );
}

String _rsaKeySubtitle(RSAKeyPair kp) =>
    'RSA • Created ${formatPublicKeyCreatedDate(kp.createdAt)}';

String _kemKeySubtitle(QryptKEMKeyPair kp) {
  final alg =
      kp.algorithm ??
      MLKemKeySizeExtension.fromPublicKeyLength(
        kp.publicKey.length,
      )?.displayName ??
      'ML-KEM';
  return '$alg • Created ${formatPublicKeyCreatedDate(kp.createdAt)}';
}

String _mlDsaKeySubtitle(QryptMLDSAKeyPair kp) =>
    '${kp.algorithm} • Created ${formatPublicKeyCreatedDate(kp.createdAt)}';

void _openRsaPublicKeyShare(
  BuildContext context,
  Color primaryColor,
  RSAKeyPair kp,
) {
  showQrShareDialog(
    context: context,
    title: 'RSA Public Key: ${kp.name}',
    data: kp.publicKey,
    kind: QrPayloadKind.publicKey,
    subtitle: 'Share this public key with senders',
    primaryColor: primaryColor,
  );
}

void _openKemPublicKeyShare(
  BuildContext context,
  Color primaryColor,
  QryptKEMKeyPair kp,
) {
  showQrShareDialog(
    context: context,
    title: 'ML-KEM Public Key: ${kp.name}',
    data: base64Encode(kp.kemKeyPair.publicKey),
    kind: QrPayloadKind.publicKey,
    subtitle: 'Share this public key for encapsulation',
    primaryColor: primaryColor,
  );
}

void _openMlDsaPublicKeyShare(
  BuildContext context,
  Color primaryColor,
  QryptMLDSAKeyPair kp,
) {
  showQrShareDialog(
    context: context,
    title: 'ML-DSA Public Key: ${kp.name}',
    data: base64Encode(kp.publicKey),
    kind: QrPayloadKind.publicKey,
    subtitle: 'Share this verification key with recipients',
    primaryColor: primaryColor,
  );
}

Widget _buildPublicKeyShareRow<T>({
  required BuildContext context,
  required Color primaryColor,
  required String algorithmLabel,
  required List<T> items,
  required T? activeKey,
  required String Function(T) getId,
  required String Function(T) getName,
  required String Function(T) getSubtitle,
  required ValueChanged<T> onSelected,
  required void Function(T) onShare,
  required VoidCallback onManage,
}) {
  return PublicKeyShareRow(
    primaryColor: primaryColor,
    algorithmLabel: algorithmLabel,
    selectedKeyName: activeKey != null ? getName(activeKey) : null,
    canSwitch: items.length > 1,
    onChooseKey: items.length > 1
        ? () async {
            final chosen = await showPublicKeyChoiceDialog<T>(
              context: context,
              primaryColor: primaryColor,
              title: 'Select $algorithmLabel Key',
              keyPairs: items,
              getId: getId,
              getName: getName,
              getSubtitle: getSubtitle,
              selectedKeyPair: activeKey,
              onManageKeys: onManage,
            );
            if (chosen != null && context.mounted) {
              onSelected(chosen);
            }
          }
        : null,
    onSharePublicKey: activeKey != null ? () => onShare(activeKey) : null,
    onCreateKey: onManage,
  );
}

Widget _buildRsaPublicKeyRow({
  required BuildContext context,
  required WidgetRef ref,
  required Color primaryColor,
  required List<RSAKeyPair> items,
  required RSAKeyPair? activeKey,
}) {
  return _buildPublicKeyShareRow<RSAKeyPair>(
    context: context,
    primaryColor: primaryColor,
    algorithmLabel: 'RSA',
    items: items,
    activeKey: activeKey,
    getId: (kp) => kp.id,
    getName: (kp) => kp.name,
    getSubtitle: _rsaKeySubtitle,
    onSelected: (kp) {
      ref.read(selectedRSADecryptKeyPairProvider.notifier).state = kp;
    },
    onShare: (kp) => _openRsaPublicKeyShare(context, primaryColor, kp),
    onManage: () => showDialog(
      context: context,
      builder: (ctx) => RSAKeyManagementDialog(primaryColor: primaryColor),
    ),
  );
}

Widget _buildKemPublicKeyRow({
  required BuildContext context,
  required WidgetRef ref,
  required Color primaryColor,
  required List<QryptKEMKeyPair> items,
  required QryptKEMKeyPair? activeKey,
}) {
  return _buildPublicKeyShareRow<QryptKEMKeyPair>(
    context: context,
    primaryColor: primaryColor,
    algorithmLabel: 'ML-KEM',
    items: items,
    activeKey: activeKey,
    getId: (kp) => kp.id,
    getName: (kp) => kp.name,
    getSubtitle: _kemKeySubtitle,
    onSelected: (kp) {
      ref.read(selectedKemDecryptKeyPairProvider.notifier).state = kp;
    },
    onShare: (kp) => _openKemPublicKeyShare(context, primaryColor, kp),
    onManage: () => showDialog(
      context: context,
      builder: (ctx) => KemKeyManagementDialog(primaryColor: primaryColor),
    ),
  );
}

Widget _buildMlDsaPublicKeyRow({
  required BuildContext context,
  required WidgetRef ref,
  required Color primaryColor,
  required List<QryptMLDSAKeyPair> items,
  required QryptMLDSAKeyPair? activeKey,
}) {
  return _buildPublicKeyShareRow<QryptMLDSAKeyPair>(
    context: context,
    primaryColor: primaryColor,
    algorithmLabel: 'ML-DSA',
    items: items,
    activeKey: activeKey,
    getId: (kp) => kp.id,
    getName: (kp) => kp.name,
    getSubtitle: _mlDsaKeySubtitle,
    onSelected: (kp) {
      ref.read(selectedMlDsaSignKeyPairProvider.notifier).state = kp;
    },
    onShare: (kp) => _openMlDsaPublicKeyShare(context, primaryColor, kp),
    onManage: () => showDialog(
      context: context,
      builder: (ctx) => MlDsaKeyManagementDialog(primaryColor: primaryColor),
    ),
  );
}

/// Expandable public-key shortcut card shown in Manual Encrypt mode for
/// ML-KEM and RSA encryption methods.
class EncryptPublicKeyShareSection extends ConsumerWidget {
  final Color primaryColor;
  final EncryptionMethod method;

  const EncryptPublicKeyShareSection({
    super.key,
    required this.primaryColor,
    required this.method,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (method == EncryptionMethod.mlKem) {
      final resolved = ref
          .watch(kemKeyPairsProvider)
          .whenOrNull(data: (keys) => _resolveKemKeys(ref, keys));
      final items = resolved?.items ?? const <QryptKEMKeyPair>[];
      final activeKey = resolved?.selected;

      return PublicKeyShareCard(
        title: 'Your ML-KEM Public Key',
        collapsedSummary: activeKey?.name ?? 'No keys saved',
        trailingAction: IconButton(
          onPressed: () => showDialog(
            context: context,
            builder: (ctx) =>
                KemKeyManagementDialog(primaryColor: primaryColor),
          ),
          icon: Icon(Icons.key, size: 18, color: primaryColor),
          tooltip: 'Manage ML-KEM Keys',
          visualDensity: VisualDensity.compact,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
        ),
        rows: [
          _buildKemPublicKeyRow(
            context: context,
            ref: ref,
            primaryColor: primaryColor,
            items: items,
            activeKey: activeKey,
          ),
        ],
      );
    }

    final resolved = ref
        .watch(rsaKeyPairsProvider)
        .whenOrNull(data: (keys) => _resolveRsaKeys(ref, keys));
    final items = resolved?.items ?? const <RSAKeyPair>[];
    final activeKey = resolved?.selected;

    return PublicKeyShareCard(
      title: 'Your RSA Public Key',
      collapsedSummary: activeKey?.name ?? 'No keys saved',
      trailingAction: IconButton(
        onPressed: () => showDialog(
          context: context,
          builder: (ctx) => RSAKeyManagementDialog(primaryColor: primaryColor),
        ),
        icon: Icon(Icons.key, size: 18, color: primaryColor),
        tooltip: 'Manage RSA Keys',
        visualDensity: VisualDensity.compact,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
      ),
      rows: [
        _buildRsaPublicKeyRow(
          context: context,
          ref: ref,
          primaryColor: primaryColor,
          items: items,
          activeKey: activeKey,
        ),
      ],
    );
  }
}

/// Expandable public-key shortcut card shown in Auto-Detect Decrypt mode when
/// the user has at least one RSA, ML-KEM, or ML-DSA key saved.
class AutoDetectPublicKeyShareSection extends ConsumerWidget {
  final Color primaryColor;

  const AutoDetectPublicKeyShareSection({
    super.key,
    required this.primaryColor,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rsaResolved = ref
        .watch(rsaKeyPairsProvider)
        .whenOrNull(data: (keys) => _resolveRsaKeys(ref, keys));
    final kemResolved = ref
        .watch(kemKeyPairsProvider)
        .whenOrNull(data: (keys) => _resolveKemKeys(ref, keys));
    final dsaResolved = ref
        .watch(mlDsaKeyPairsProvider)
        .whenOrNull(data: (keys) => _resolveMlDsaKeys(ref, keys));

    final rows = <Widget>[];
    final algoLabels = <String>[];

    if (rsaResolved != null &&
        rsaResolved.items.isNotEmpty &&
        rsaResolved.selected != null) {
      algoLabels.add('RSA');
      rows.add(
        _buildRsaPublicKeyRow(
          context: context,
          ref: ref,
          primaryColor: primaryColor,
          items: rsaResolved.items,
          activeKey: rsaResolved.selected,
        ),
      );
    }
    if (kemResolved != null &&
        kemResolved.items.isNotEmpty &&
        kemResolved.selected != null) {
      algoLabels.add('ML-KEM');
      rows.add(
        _buildKemPublicKeyRow(
          context: context,
          ref: ref,
          primaryColor: primaryColor,
          items: kemResolved.items,
          activeKey: kemResolved.selected,
        ),
      );
    }
    if (dsaResolved != null &&
        dsaResolved.items.isNotEmpty &&
        dsaResolved.selected != null) {
      algoLabels.add('ML-DSA');
      rows.add(
        _buildMlDsaPublicKeyRow(
          context: context,
          ref: ref,
          primaryColor: primaryColor,
          items: dsaResolved.items,
          activeKey: dsaResolved.selected,
        ),
      );
    }

    if (rows.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: AppConstants.smallPadding),
      child: PublicKeyShareCard(
        title: 'Share Public Key',
        collapsedSummary: algoLabels.join(' • '),
        rows: rows,
      ),
    );
  }
}
