// Copyright (c) 2026 bardiakz
// SPDX-License-Identifier: MPL-2.0
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import 'package:flutter/material.dart';
import 'package:qrypt_core/qrypt_core.dart';

import '../../../services/obfuscation/obfuscation_method_ui.dart';

/// Opens a grouped, preview-backed picker sheet for choosing an
/// [ObfuscationMethod].
Future<ObfuscationMethod?> showObfuscationMethodPicker(
  BuildContext context, {
  required ObfuscationMethod selected,
  required List<ObfuscationMethod> available,
  required bool isDecryptMode,
  required Color primaryColor,
}) {
  return showModalBottomSheet<ObfuscationMethod>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    constraints: const BoxConstraints(maxWidth: 520),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => _ObfuscationMethodPickerSheet(
      selected: selected,
      available: available,
      isDecryptMode: isDecryptMode,
      primaryColor: primaryColor,
    ),
  );
}

class _ObfuscationMethodPickerSheet extends StatefulWidget {
  const _ObfuscationMethodPickerSheet({
    required this.selected,
    required this.available,
    required this.isDecryptMode,
    required this.primaryColor,
  });

  final ObfuscationMethod selected;
  final List<ObfuscationMethod> available;
  final bool isDecryptMode;
  final Color primaryColor;

  @override
  State<_ObfuscationMethodPickerSheet> createState() =>
      _ObfuscationMethodPickerSheetState();
}

class _ObfuscationMethodPickerSheetState
    extends State<_ObfuscationMethodPickerSheet> {
  late ObfuscationUiCategory _activeTab;
  late bool _showBasicAndLegacy;
  late final Set<ObfuscationMethod> _availableSet;
  late final Map<ObfuscationMethod, String?> _previews;

  @override
  void initState() {
    super.initState();
    _availableSet = widget.available.toSet();
    final selectedCategory = obfuscationMethodUiInfo(widget.selected).category;
    if (selectedCategory == ObfuscationUiCategory.basicAndLegacy) {
      _activeTab = ObfuscationUiCategory.english;
      _showBasicAndLegacy = true;
    } else {
      _activeTab = selectedCategory;
      _showBasicAndLegacy = false;
    }
    _previews = {
      for (final m in widget.available) m: buildObfuscationPreview(m),
    };
  }

  List<ObfuscationMethod> _methodsFor(ObfuscationUiCategory category) => [
    for (final m in obfuscationCategoryOrder[category] ?? const [])
      if (_availableSet.contains(m)) m,
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primaryMethods = _methodsFor(_activeTab);
    final basicAndLegacyMethods = _methodsFor(
      ObfuscationUiCategory.basicAndLegacy,
    );

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.85,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 12, 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    widget.isDecryptMode
                        ? 'Obfuscation Method (Decrypt)'
                        : 'Obfuscation Method',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Changes how ciphertext looks — encryption protects its secrecy.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<ObfuscationUiCategory>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: ObfuscationUiCategory.english,
                    label: Text('English'),
                  ),
                  ButtonSegment(
                    value: ObfuscationUiCategory.persian,
                    label: Text('Persian'),
                  ),
                  ButtonSegment(
                    value: ObfuscationUiCategory.other,
                    label: Text('Other'),
                  ),
                ],
                selected: {_activeTab},
                onSelectionChanged: (selection) {
                  setState(() => _activeTab = selection.first);
                },
              ),
            ),
          ),
          const SizedBox(height: 12),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final method in primaryMethods)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: _ObfuscationOptionCard(
                        method: method,
                        isSelected: method == widget.selected,
                        preview: _previews[method],
                        primaryColor: widget.primaryColor,
                        onTap: () => Navigator.of(context).pop(method),
                      ),
                    ),
                  if (basicAndLegacyMethods.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Card(
                      margin: EdgeInsets.zero,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(
                          color: theme.colorScheme.outlineVariant,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: ExpansionTile(
                        initiallyExpanded: _showBasicAndLegacy,
                        onExpansionChanged: (expanded) {
                          setState(() => _showBasicAndLegacy = expanded);
                        },
                        title: Text(
                          'Basic & Legacy',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          widget.isDecryptMode
                              ? 'Older v1/v2 formats & Base64, ROT13, XOR'
                              : 'Classic v2 (Qrypt ≤ 5.11) & Base64, ROT13, XOR',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        childrenPadding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                        children: [
                          for (final method in basicAndLegacyMethods)
                            _CompactObfuscationTile(
                              method: method,
                              isSelected: method == widget.selected,
                              preview: _previews[method],
                              primaryColor: widget.primaryColor,
                              onTap: () => Navigator.of(context).pop(method),
                            ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ObfuscationOptionCard extends StatelessWidget {
  const _ObfuscationOptionCard({
    required this.method,
    required this.isSelected,
    required this.preview,
    required this.primaryColor,
    required this.onTap,
  });

  final ObfuscationMethod method;
  final bool isSelected;
  final String? preview;
  final Color primaryColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final info = obfuscationMethodUiInfo(method);
    final borderColor = isSelected
        ? primaryColor
        : theme.colorScheme.outlineVariant;
    final bgColor = isSelected
        ? primaryColor.withValues(alpha: 0.08)
        : theme.colorScheme.surface;

    return Material(
      color: bgColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: borderColor, width: isSelected ? 1.5 : 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ValueKey('obfs-option-${method.name}'),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(
                  isSelected
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  size: 20,
                  color: isSelected
                      ? primaryColor
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          info.title,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (info.isRecommended)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: primaryColor.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              'Recommended',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: primaryColor,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      info.subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (preview != null) ...[
                      const SizedBox(height: 8),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surfaceContainerHighest
                              .withValues(alpha: 0.6),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          preview!,
                          textDirection: info.isRtlPreview
                              ? TextDirection.rtl
                              : TextDirection.ltr,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontFamily: info.isRtlPreview ? null : 'monospace',
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CompactObfuscationTile extends StatelessWidget {
  const _CompactObfuscationTile({
    required this.method,
    required this.isSelected,
    required this.preview,
    required this.primaryColor,
    required this.onTap,
  });

  final ObfuscationMethod method;
  final bool isSelected;
  final String? preview;
  final Color primaryColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final info = obfuscationMethodUiInfo(method);

    return ListTile(
      key: ValueKey('obfs-option-${method.name}'),
      dense: true,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      selected: isSelected,
      selectedTileColor: primaryColor.withValues(alpha: 0.08),
      leading: Icon(
        isSelected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
        size: 18,
        color: isSelected ? primaryColor : theme.colorScheme.onSurfaceVariant,
      ),
      title: Text(info.title),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(info.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
          if (preview != null)
            Text(
              preview!,
              textDirection: info.isRtlPreview
                  ? TextDirection.rtl
                  : TextDirection.ltr,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                fontFamily: info.isRtlPreview ? null : 'monospace',
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
      onTap: onTap,
    );
  }
}
