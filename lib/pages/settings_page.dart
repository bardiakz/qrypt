// Copyright (c) 2026 bardiakz
// SPDX-License-Identifier: MPL-2.0
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import 'package:flutter/material.dart';

import 'widgets/settings/about_settings_section.dart';
import 'widgets/settings/appearance_settings_section.dart';
import 'widgets/settings/danger_zone_section.dart';
import 'widgets/settings/encryption_defaults_section.dart';
import 'widgets/settings/obfuscation_map_settings_section.dart';
import 'widgets/settings/security_settings_section.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
        elevation: 0,
        backgroundColor: Theme.of(context).colorScheme.surface,
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final horizontalPadding = constraints.maxWidth > 840
              ? (constraints.maxWidth - 840) / 2 + 16.0
              : 16.0;
          return ListView(
            padding: EdgeInsets.symmetric(
              horizontal: horizontalPadding,
              vertical: 16.0,
            ),
            children: const [
              _SettingsSectionHeader('Appearance'),
              AppearanceSettingsSection(),
              SizedBox(height: 24),
              _SettingsSectionHeader('Encryption Defaults'),
              EncryptionDefaultsSection(),
              SizedBox(height: 24),
              _SettingsSectionHeader('Obfuscation Maps'),
              ObfuscationMapSettingsSection(),
              SizedBox(height: 24),
              _SettingsSectionHeader('Security'),
              SecuritySettingsSection(),
              SizedBox(height: 24),
              _SettingsSectionHeader('About'),
              AboutSettingsSection(),
              SizedBox(height: 24),
              _SettingsSectionHeader('Danger Zone'),
              DangerZoneSection(),
            ],
          );
        },
      ),
    );
  }
}

class _SettingsSectionHeader extends StatelessWidget {
  final String title;

  const _SettingsSectionHeader(this.title);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0, left: 4.0),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          color: Colors.grey,
        ),
      ),
    );
  }
}
