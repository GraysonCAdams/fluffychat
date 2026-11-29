// SPDX-FileCopyrightText: 2019-Present Contributors to FluffyChat
//
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:fluffychat/config/themes.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher_string.dart';

/// The website page that describes each option in full. Every row of the
/// sheet opens its anchor there rather than the provider, so the app names
/// no provider's extras and the page can change without an app release.
const getServerPageUrl = 'https://seam.312.dev/get-a-server';

/// Opens "Get a Matrix server": a modal bottom sheet on a phone, a dialog
/// in column mode. It lists three independent ways to get an account; Seam
/// runs none of them.
Future<void> showGetServerSheet(BuildContext context) {
  if (FluffyThemes.isColumnMode(context)) {
    return showDialog<void>(
      context: context,
      builder: (context) => const _GetServerDialog(),
    );
  }
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => const GetServerOptions(),
  );
}

class _GetServerDialog extends StatelessWidget {
  const _GetServerDialog();

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return Dialog(
      child: ConstrainedBox(
        // Basic dialogs are 280 to 560 dp wide.
        constraints: const BoxConstraints(maxWidth: 560, minWidth: 280),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Flexible(child: GetServerOptions(inDialog: true)),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton(
                  onPressed: Navigator.of(context).pop,
                  child: Text(l10n.close),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The body shared by the sheet and the dialog: a title, a line on why a
/// server is needed, one list item per option, and the footnotes.
class GetServerOptions extends StatelessWidget {
  final bool inDialog;
  const GetServerOptions({this.inDialog = false, super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    void open(String anchor) => launchUrlString('$getServerPageUrl#$anchor');

    final options = [
      (
        icon: Icons.cloud_outlined,
        title: l10n.getServerManagedTitle,
        body: l10n.getServerManagedBody,
        price: l10n.getServerManagedPrice,
        anchor: 'managed',
      ),
      (
        icon: Icons.public_outlined,
        title: l10n.getServerFreeTitle,
        body: l10n.getServerFreeBody,
        price: l10n.getServerFreePrice,
        anchor: 'free',
      ),
      (
        icon: Icons.terminal_outlined,
        title: l10n.getServerDiyTitle,
        body: l10n.getServerDiyBody,
        price: l10n.getServerDiyPrice,
        anchor: 'diy',
      ),
    ];

    return SingleChildScrollView(
      padding: EdgeInsets.only(top: inDialog ? 24 : 0, bottom: 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Text(
              l10n.getServerTitle,
              style: theme.textTheme.headlineSmall?.copyWith(
                color: colorScheme.onSurface,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Text(
              l10n.getServerIntro,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: 8),
          for (final option in options)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 24),
              isThreeLine: true,
              leading: CircleAvatar(
                backgroundColor: colorScheme.secondaryContainer,
                foregroundColor: colorScheme.onSecondaryContainer,
                child: Icon(option.icon),
              ),
              title: Text(option.title),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(option.body),
                  const SizedBox(height: 2),
                  Text(
                    option.price,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: colorScheme.primary,
                    ),
                  ),
                ],
              ),
              trailing: const Icon(Icons.open_in_new_outlined),
              onTap: () => open(option.anchor),
            ),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: () => open('networks'),
                icon: const Icon(Icons.forum_outlined),
                label: Text(l10n.getServerOtherChats),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 4, 24, 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.info_outline,
                  size: 16,
                  color: colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n.getServerIndependent,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
