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
                  style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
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
/// server is needed, one list item per option, and the footnotes. An option
/// that can bring chats from other chat apps into the account carries a
/// [_ConnectsBadge]; the sheet names none of those apps.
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
        anchor: 'managed',
        connectsOtherChats: true,
      ),
      (
        icon: Icons.public_outlined,
        title: l10n.getServerFreeTitle,
        body: l10n.getServerFreeBody,
        anchor: 'free',
        connectsOtherChats: false,
      ),
      (
        icon: Icons.terminal_outlined,
        title: l10n.getServerDiyTitle,
        body: l10n.getServerDiyBody,
        anchor: 'diy',
        connectsOtherChats: true,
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
            child: Semantics(
              header: true,
              child: Text(
                l10n.getServerTitle,
                style: theme.textTheme.headlineSmall?.copyWith(
                  color: colorScheme.onSurface,
                ),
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
            // Each row leaves the app for the website, so it reads as a link.
            Semantics(
              link: true,
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                isThreeLine: option.connectsOtherChats,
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
                    if (option.connectsOtherChats) ...[
                      const SizedBox(height: 8),
                      _ConnectsBadge(label: l10n.getServerConnectsBadge),
                    ],
                  ],
                ),
                trailing: const Icon(Icons.open_in_new_outlined),
                onTap: () => open(option.anchor),
              ),
            ),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                style: TextButton.styleFrom(
                  // A touch target of 48 dp even where taps are padded out
                  // less, as on desktop.
                  minimumSize: const Size(48, 48),
                ),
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

/// "Connects other chats": a static label under an option's description. It is
/// not a chip, which Material keeps for actions and filters, and takes no
/// tap of its own: the whole list item is the target. The container is a
/// tonal fill with the chip corner (8 dp), the text is label medium, and an
/// icon carries the meaning alongside the color.
class _ConnectsBadge extends StatelessWidget {
  final String label;
  const _ConnectsBadge({required this.label});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.secondaryContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(6, 4, 8, 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.forum_outlined,
              size: 14,
              color: colorScheme.onSecondaryContainer,
            ),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                label,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: colorScheme.onSecondaryContainer,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
