import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:quax/constants.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/settings/_settings_block.dart';
import 'package:quax/utils/urls.dart';

class SettingsAboutFragment extends StatelessWidget {
  final String appVersion;

  const SettingsAboutFragment({super.key, required this.appVersion});

  Future<void> _appInfo(BuildContext context) async {
    var packageInfo = await PackageInfo.fromPlatform();
    Map<String, Object>? metadata;

    if (Platform.isAndroid && context.mounted) {
      if (context.mounted) {
        metadata = {
          'locale': Localizations.localeOf(context).languageCode,
          'os': 'android',
        };
      }
    } else {
      if (context.mounted) {
        metadata = {
          'abis': [],
          'locale': Localizations.localeOf(context).languageCode,
          'os': 'ios',
          'version': packageInfo.buildNumber,
        };
      }

      if (context.mounted) {
        showDialog(
            context: context,
            builder: (context) {
              var content = JsonEncoder.withIndent(' ' * 2).convert(metadata);

              return AlertDialog(
                  actions: [
                    TextButton(
                        onPressed: () {
                          Navigator.pop(context);
                        },
                        child: Text(L10n.of(context).ok)),
                  ],
                  title: Text(L10n.of(context).app_info),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 16),
                      Text(content, style: const TextStyle(fontFamily: 'monospace'))
                    ],
                  ));
            });
      }
    }
  }

  Future<void> _copyVersion(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: appVersion));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(L10n.of(context).copied_version_to_clipboard)));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return SettingsBlock(children: [
      SettingsRow(
        icon: Icons.info_outline,
        title: l10n.version,
        detail: appVersion,
        onTap: () => _copyVersion(context),
        onLongPress: () => _appInfo(context),
      ),
      SettingsRow(
        icon: Icons.favorite_border,
        title: l10n.contribute,
        detail: l10n.help_make_fritter_even_better,
        onTap: () => openUri(context, 'https://github.com/teskann/quax'),
      ),
      SettingsRow(
        icon: Icons.bug_report_outlined,
        title: l10n.report_a_bug,
        detail: l10n.let_the_developers_know_if_something_is_broken,
        onTap: () => openUri(context, 'https://github.com/teskann/quax/issues'),
      ),
      SettingsRow(
        icon: Icons.forum_outlined,
        title: l10n.join_our_discord,
        detail: l10n.chat_with_the_community,
        onTap: () => openUri(context, discordInviteUrl),
      ),
      SettingsRow(
        icon: Icons.copyright,
        title: l10n.licenses,
        detail: l10n.all_the_great_software_used_by_fritter,
        onTap: () => showLicensePage(
            context: context,
            applicationName: L10n.of(context).fritter,
            applicationVersion: appVersion,
            applicationLegalese: L10n.of(context).released_under_the_mit_license,
            applicationIcon: Container(
              margin: const EdgeInsets.all(12),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(48.0),
                child: Image.asset(
                  'assets/icon.png',
                  height: 48.0,
                  width: 48.0,
                ),
              ),
            )),
      ),
    ]);
  }
}
