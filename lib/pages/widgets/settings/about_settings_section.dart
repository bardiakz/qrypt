// Copyright (c) 2026 bardiakz
// SPDX-License-Identifier: MPL-2.0
//
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../disclaimer_dialog.dart';

/// Settings card displaying app version, repository links, disclaimer, and
/// offline privacy policy.
class AboutSettingsSection extends StatelessWidget {
  const AboutSettingsSection({super.key});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<PackageInfo>(
      future: PackageInfo.fromPlatform(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(16.0),
              child: CircularProgressIndicator(),
            ),
          );
        }

        final info = snapshot.data!;
        final version = info.version;
        final build = info.buildNumber;

        return Card(
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.info_outline),
                title: const Text('Version'),
                subtitle: Text('v$version (Build $build)'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _showVersionDialog(context, version, build),
              ),
              ListTile(
                leading: const Icon(Icons.code),
                title: const Text('GitHub Repository'),
                subtitle: const Text('View source code and contribute'),
                trailing: const Icon(Icons.open_in_new),
                onTap: () => _launchURL(
                  context,
                  'https://github.com/bardiakz/qrypt',
                  'Could not open GitHub repository',
                ),
              ),
              ListTile(
                leading: const Icon(Icons.bug_report_outlined),
                title: const Text('Report Issue'),
                subtitle: const Text('Report bugs or request features'),
                trailing: const Icon(Icons.open_in_new),
                onTap: () => _launchURL(
                  context,
                  'https://github.com/bardiakz/qrypt/issues',
                  'Could not open issues page',
                ),
              ),
              ListTile(
                leading: const Icon(Icons.gavel_outlined),
                title: const Text('Disclaimer & Terms'),
                subtitle: const Text('No-warranty and compatibility terms'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  DisclaimerDialog.show(context, isFirstTime: false);
                },
              ),
              ListTile(
                leading: const Icon(Icons.description_outlined),
                title: const Text('License'),
                subtitle: const Text('Mozilla Public License 2.0 (MPL-2.0)'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _showLicenseDialog(context, version, build),
              ),
              ListTile(
                leading: const Icon(Icons.privacy_tip_outlined),
                title: const Text('Privacy Policy'),
                subtitle: const Text('Offline and data storage policy'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _showPrivacyDialog(context),
              ),
            ],
          ),
        );
      },
    );
  }

  void _showVersionDialog(BuildContext context, String version, String build) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('About Qrypt'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [Text('Version: $version'), Text('Build: $build')],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  void _showLicenseDialog(BuildContext context, String version, String build) {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('License (MPL-2.0)'),
        content: const Text(
          'Qrypt is open-source software licensed under the Mozilla Public License 2.0 (MPL-2.0).\n\n'
          'Source code: https://github.com/bardiakz/qrypt',
        ),
        actions: [
          TextButton(
            onPressed: () => _launchURL(
              context,
              'https://github.com/bardiakz/qrypt/blob/main/LICENSE',
              'Could not open license page',
            ),
            child: const Text('View MPL-2.0'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              showLicensePage(
                context: context,
                applicationName: 'Qrypt',
                applicationVersion: '$version (Build $build)',
              );
            },
            child: const Text('Third-Party Licenses'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  void _showPrivacyDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Privacy Policy'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: const SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '100% Offline & Private',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                SizedBox(height: 4),
                Text(
                  'Qrypt does not collect, monitor, track, or transmit any user data or telemetry. The application functions entirely offline without internet dependencies.',
                  style: TextStyle(fontSize: 13),
                ),
                SizedBox(height: 12),
                Text(
                  'Local Secure Storage',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                SizedBox(height: 4),
                Text(
                  'Cryptographic keys (AES, RSA, ML-KEM, ML-DSA), custom obfuscation maps, and user preferences are stored exclusively on your device using OS-backed secure storage. No data is ever uploaded or shared.',
                  style: TextStyle(fontSize: 13),
                ),
                SizedBox(height: 12),
                Text(
                  'User Data Sovereignty',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                SizedBox(height: 4),
                Text(
                  'You have total control over your data. You can permanently erase all stored keys and application settings at any time via "Clear All Saved Data" below or by uninstalling the app.',
                  style: TextStyle(fontSize: 13),
                ),
                SizedBox(height: 12),
                Text(
                  'No Warranty & Compatibility',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                SizedBox(height: 4),
                Text(
                  'The software is provided "AS IS". Backward compatibility is not guaranteed across future algorithm or format updates. See Disclaimer & Terms for full legal details.',
                  style: TextStyle(fontSize: 13),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => _launchURL(
              context,
              'https://github.com/bardiakz/qrypt/blob/main/PRIVACY_POLICY.md',
              'Could not open Privacy Policy online',
            ),
            child: const Text('View Online'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _launchURL(
    BuildContext context,
    String url,
    String errorMessage,
  ) async {
    try {
      final uri = Uri.parse(url);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else {
        if (context.mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(errorMessage)));
        }
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error opening URL: $e')));
      }
    }
  }
}
