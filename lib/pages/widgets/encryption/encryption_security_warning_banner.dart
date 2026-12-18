// Copyright (c) 2026 bardiakz
// SPDX-License-Identifier: MPL-2.0
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import 'package:flutter/material.dart';

import '../../../resources/constants.dart';

/// Prominent security warning banner shown when encryption is disabled (either
/// obfuscation-only or double-None Base64 fallback).
class EncryptionSecurityWarningBanner extends StatelessWidget {
  final String message;

  const EncryptionSecurityWarningBanner({
    super.key,
    required this.message,
  });

  @override
  Widget build(BuildContext context) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    final warningColor = isDarkMode ? Colors.red.shade300 : Colors.red.shade800;
    final warningBackground = isDarkMode
        ? Colors.red.shade900.withValues(alpha: 0.22)
        : Colors.red.shade50;
    final warningBorder = isDarkMode
        ? Colors.red.shade300.withValues(alpha: 0.55)
        : Colors.red.shade700.withValues(alpha: 0.35);

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppConstants.defaultPadding,
      ),
      child: Container(
        padding: const EdgeInsets.all(AppConstants.defaultPadding),
        decoration: BoxDecoration(
          color: warningBackground,
          borderRadius: BorderRadius.circular(AppConstants.borderRadius),
          border: Border.all(color: warningBorder),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 0),
              child: Icon(
                Icons.warning_amber_rounded,
                color: warningColor,
                size: 18,
              ),
            ),
            const SizedBox(width: AppConstants.smallPadding),
            Expanded(
              child: Text(
                message,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  height: 1.35,
                  color: warningColor,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
