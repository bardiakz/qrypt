// Copyright (c) 2026 bardiakz
// SPDX-License-Identifier: MPL-2.0
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qrypt/services/clipboard_security_service.dart';
import 'constants.dart';

export 'package:qrypt_core/qrypt_core.dart' show validateAesKey, generateRandomAesKey;

Color getTextFieldBackgroundColor(BuildContext context) {
  final brightness = Theme.of(context).brightness;
  return brightness == Brightness.dark ? Colors.grey[800]! : Colors.grey[50]!;
}

Color getContainerBackgroundColor(BuildContext context) {
  final brightness = Theme.of(context).brightness;
  return brightness == Brightness.dark ? Colors.grey[850]! : Colors.grey[50]!;
}

Color getBorderColor(BuildContext context) {
  final brightness = Theme.of(context).brightness;
  return brightness == Brightness.dark ? Colors.grey[700]! : Colors.grey[300]!;
}

InputDecoration buildInputDecoration({
  required BuildContext context,
  required Color primaryColor,
  String? hintText,
  String? labelText,
  String? errorText,
  String? helperText,
  Widget? suffixIcon,
  Widget? prefixIcon,
}) {
  return InputDecoration(
    hintText: hintText,
    labelText: labelText,
    errorText: errorText,
    helperText: helperText,
    suffixIcon: suffixIcon,
    prefixIcon: prefixIcon,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppConstants.borderRadius),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppConstants.borderRadius),
      borderSide: BorderSide(
        color: primaryColor,
        width: AppConstants.borderWidth,
      ),
    ),
    filled: true,
    fillColor: getTextFieldBackgroundColor(context),
  );
}

Future<void> copyToClipboard(
  String text,
  BuildContext context, {
  bool isSensitive = false,
}) async {
  try {
    final result = await ClipboardSecurityService.copyText(
      text,
      isSensitive: isSensitive,
    );
    if (context.mounted) {
      final message = result.autoClearScheduled
          ? 'Copied to clipboard (auto-clears in ${result.clearAfter?.inSeconds ?? 60}s)'
          : 'Copied to clipboard!';
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to copy: ${e.toString()}')),
      );
    }
  }
}

Future<String?> pasteFromClipboard(BuildContext context) async {
  try {
    final clipboardData = await Clipboard.getData('text/plain');
    return clipboardData?.text;
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to paste: ${e.toString()}')),
      );
    }
    return null;
  }
}

Widget buildActionButton({
  required IconData icon,
  required Color color,
  required VoidCallback onTap,
  required String semanticLabel,
  String? tooltip,
}) {
  return Tooltip(
    message: tooltip ?? semanticLabel,
    child: Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppConstants.switchBorderRadius),
        child: Padding(
          padding: const EdgeInsets.all(AppConstants.smallPadding),
          child: Icon(
            icon,
            color: color,
            size: AppConstants.iconSize,
            semanticLabel: semanticLabel,
          ),
        ),
      ),
    ),
  );
}

Widget buildSectionHeader({
  required String title,
  required String characterCount,
  required List<Widget> actions,
}) {
  final countDisplay = RegExp(r'^\d+$').hasMatch(characterCount)
      ? '$characterCount chars'
      : characterCount;

  return Padding(
    padding: const EdgeInsets.only(
      left: AppConstants.defaultPadding + 2,
      top: 18,
      right: AppConstants.defaultPadding,
    ),
    child: Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 8),
        Text(
          countDisplay,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w400,
            color: Colors.blueGrey,
          ),
        ),
        const SizedBox(width: 10),
        ...actions,
      ],
    ),
  );
}

Widget buildSwitchContainer({
  required BuildContext context,
  required String title,
  String? badgeLabel,
  String? subtitle,
  required bool value,
  required ValueChanged<bool> onChanged,
  required Color primaryColor,
}) {
  return Padding(
    padding: const EdgeInsets.symmetric(
      horizontal: AppConstants.defaultPadding,
    ),
    child: Container(
      padding: const EdgeInsets.all(AppConstants.defaultPadding),
      decoration: BoxDecoration(
        color: getContainerBackgroundColor(context),
        borderRadius: BorderRadius.circular(AppConstants.borderRadius),
        border: Border.all(color: getBorderColor(context)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(fontWeight: FontWeight.w500),
                    ),
                    if (badgeLabel != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: primaryColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: primaryColor.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Text(
                          badgeLabel,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: primaryColor,
                          ),
                        ),
                      ),
                  ],
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
          Switch(
            thumbColor: WidgetStateProperty.all(Colors.white),
            trackColor: WidgetStateProperty.resolveWith((states) {
              if (states.contains(WidgetState.selected)) {
                return primaryColor;
              }
              return Theme.of(context).brightness == Brightness.dark
                  ? Colors.grey.shade700
                  : Colors.grey.shade300;
            }),
            value: value,
            onChanged: onChanged,
          ),
        ],
      ),
    ),
  );
}

Widget buildPublicKeyField({
  required BuildContext context,
  required TextEditingController controller,
  required Color primaryColor,
  required ValueChanged<String> onChanged,
  required String validationPattern,
  required bool isEncryptMode,
  String? labelText,
}) {
  return Padding(
    padding: const EdgeInsets.symmetric(
      horizontal: AppConstants.defaultPadding,
    ),
    child: TextField(
      controller: controller,
      onChanged: onChanged,
      decoration: buildInputDecoration(
        context: context,
        primaryColor: primaryColor,
        labelText: labelText ?? 'Public Key',
        errorText: controller.text.isEmpty
            ? null
            : (RegExp(validationPattern).hasMatch(controller.text)
                  ? null
                  : 'Invalid key format'),
        suffixIcon: IconButton(
          icon: const Icon(
            Icons.content_paste_go,
            color: Colors.blueGrey,
            size: AppConstants.iconSize + 2,
          ),
          tooltip: 'Paste from clipboard',
          onPressed: () async {
            final pastedText = await pasteFromClipboard(context);
            if (pastedText != null) {
              controller.text = pastedText;
              onChanged(pastedText);
            }
          },
        ),
      ),
      maxLines: 3,
    ),
  );
}
