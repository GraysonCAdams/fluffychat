// SPDX-FileCopyrightText: 2019-Present Contributors to FluffyChat
//
// SPDX-License-Identifier: AGPL-3.0-or-later

// ignore_for_file: depend_on_referenced_packages

// Mockup of Archive, Delete and Leave for chats, rendered from the real
// chat list, chat page, menus, dialogs and settings widgets in the dark
// theme, to PNG files under OUT (build/archive_delete_leave by default):
//
//   flutter test test/mockups/archive_delete_leave_test.dart [--dart-define=OUT=<dir>]
//
// Archive takes a chat out of the list, history kept, until a new message
// arrives; Delete hides its messages for the user only and takes it out of
// the list the same way; Leave leaves. None of them exists in the app, so
// the proposed parts are drawn with the app's own widgets over the real
// screens: a swiped row is the real tile in a SwipeRowFrame laid over the
// row it stands for, the Archived row covers a stand-in chat at the top of
// the list, the selection bar's actions are laid over the real bar, the
// menus are shown through showMenu with the entries read from the real
// ones plus the new rows, the dialogs are showOkCancelAlertDialog, and the
// swipe settings page is built from the settings page's own widgets. Every
// copy string a proposal adds is in [_Copy]. A phone is 412x915 at a device
// pixel ratio of 2.625, a Windows window 1440x900 at 2. The last test lays
// the frames out as sheet.png.

import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:fluffychat/config/setting_keys.dart';
import 'package:fluffychat/config/themes.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/pages/chat/chat.dart';
import 'package:fluffychat/pages/chat/events/state_event_group.dart';
import 'package:fluffychat/pages/chat/events/timeline_slot.dart';
import 'package:fluffychat/pages/chat_list/chat_list.dart';
import 'package:fluffychat/pages/chat_list/chat_list_item.dart';
import 'package:fluffychat/pages/chat_list/chat_list_selection.dart';
import 'package:fluffychat/pages/chat_list/chat_list_swipe.dart';
import 'package:fluffychat/utils/matrix_features.dart';
import 'package:fluffychat/widgets/adaptive_dialogs/show_ok_cancel_alert_dialog.dart';
import 'package:fluffychat/widgets/avatar.dart';
import 'package:fluffychat/widgets/layouts/max_width_body.dart';
import 'package:fluffychat/widgets/layouts/two_column_layout.dart';
import 'package:fluffychat/widgets/matrix.dart';
import 'package:fluffychat/widgets/settings_list.dart';
import 'package:fluffychat/widgets/settings_switch_list_tile.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../pages/chat_list/chat_list_fakes.dart';

const _out = String.fromEnvironment(
  'OUT',
  defaultValue: 'build/archive_delete_leave',
);
const _phone = Size(412, 915);
const _phoneDpr = 2.625;
const _desktop = Size(1440, 900);
const _desktopDpr = 2.0;

/// The words the proposal adds, in English.
abstract final class _Copy {
  static const archive = 'Archive';
  static const unarchive = 'Unarchive';
  static const archived = 'Archived';
  static const archivedCaption =
      'A new message brings a chat back to your chat list, history and '
      'all.';
  static const delete = 'Delete';
  static const deleteChat = 'Delete chat';
  static const deleteTitle = 'Delete this chat for you?';
  static const deleteMessage =
      'Its messages are hidden on all your devices. Others in the chat keep '
      'theirs.';
  static const earlierDeleted = 'Earlier messages deleted';
  static const leaveTitle = 'Leave this chat?';
  static String leaveBridged(String network) =>
      'You leave it in Seam only. On $network you are still in the chat and '
      'no one is told, and a new message there may add you back here.\n\n'
      'To hide it until then, archive it instead.';
  static const leaveMatrix =
      'Others in the chat will see that you left. You can still read it '
      'under Left chats.';
  static const swipeArchive = 'Hides the chat until a new message';
  static const swipeDelete = 'Asks first. Clears it for you only';
}

/// A chat of the fake account: (room ID, name, partner of a one-to-one
/// chat, bridged network, unread count, newest message, minutes ago).
typedef _Chat = (String, String, String?, String?, int, String, int);

class _Matrix extends FakeMatrix {
  _Matrix(super.fakeClient, super.prefs);

  @override
  bool get isMultiAccount => false;
}

Finder _popupItems() => find.byWidgetPredicate((w) => w is PopupMenuItem);

Finder _menuPanel() => find.byWidgetPredicate(
  (w) => w.runtimeType.toString().startsWith('_PopupMenu<'),
);

/// The PopupMenuButton around [inside].
Finder _menuButton(Finder inside) => find
    .ancestor(
      of: inside,
      matching: find.byWidgetPredicate((w) => w is PopupMenuButton),
    )
    .first;

/// The labels of the open menu's items, top to bottom.
List<String> _menuLabels(WidgetTester tester) => [
  for (final element in _popupItems().evaluate())
    tester
        .widget<Text>(
          find
              .descendant(
                of: find.byElementPredicate((e) => identical(e, element)),
                matching: find.byType(Text),
              )
              .first,
        )
        .data!,
];

/// A menu row as the chat's right-click menu draws one: its label, in the
/// error colour when [destructive].
PopupMenuItem<Object?> _menuItem(
  BuildContext context,
  String label, {
  bool destructive = false,
}) => PopupMenuItem<Object?>(
  value: label,
  child: Text(
    label,
    style: TextStyle(
      color: destructive ? Theme.of(context).colorScheme.error : null,
    ),
  ),
);

/// The row at the top of the chat list that opens the archived chats,
/// shaped and spaced like a chat row (see ChatListItem): the archive icon
/// where the avatar goes, the names of the chats in it below its title,
/// and how many there are.
class _ArchivedRow extends StatelessWidget {
  final List<String> names;

  const _ArchivedRow(this.names);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      child: Material(
        type: MaterialType.transparency,
        child: ListTile(
          minVerticalPadding: 9,
          minTileHeight: 0,
          contentPadding: const EdgeInsets.only(left: 8, right: 16),
          leading: SizedBox.square(
            dimension: Avatar.defaultSize,
            child: Icon(Icons.archive_outlined, color: scheme.onSurfaceVariant),
          ),
          title: Text(
            _Copy.archived,
            style: TextStyle(color: scheme.onSurface),
          ),
          subtitle: Text(
            names.join(', '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
          trailing: Text(
            '${names.length}',
            style: theme.textTheme.labelLarge?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          onTap: () {},
        ),
      ),
    );
  }
}

/// The Archived page: the archived chats as chat rows, the second one held
/// mid-swipe on its Unarchive action.
class _ArchivedPage extends StatelessWidget {
  final List<Room> rooms;

  const _ArchivedPage(this.rooms);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        leading: const Center(child: BackButton()),
        title: const Text(_Copy.archived),
      ),
      body: MaxWidthBody(
        withScrolling: false,
        child: ListView(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 4, 24, 12),
              child: Text(
                _Copy.archivedCaption,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            for (final (i, room) in rooms.indexed)
              if (i == 1)
                LayoutBuilder(
                  builder: (context, constraints) => SwipeRowFrame(
                    offset:
                        -ChatListSwipe.thresholdFor(constraints.maxWidth) - 30,
                    action: SwipeAction(
                      ChatSwipeAction.lowPriority,
                      _Copy.unarchive,
                      Icons.unarchive_outlined,
                      () {},
                    ),
                    armed: true,
                    child: ChatListItem(room, onTap: () {}),
                  ),
                )
              else
                ChatListItem(room, onTap: () {}),
          ],
        ),
      ),
    );
  }
}

/// One option of the swipe action picker as proposed.
typedef _SwipeOption = ({
  String label,
  IconData icon,
  String? subtitle,
  bool destructive,
});

/// Settings > Chat > Swipe actions as proposed, built from the page's own
/// widgets: a swipe left archives by default, and Archive and Delete join
/// the actions either way can run.
class _SwipeSettingsPage extends StatelessWidget {
  const _SwipeSettingsPage();

  static const right = (
    label: 'Mark as read',
    setting: 'Mark as read or unread',
    icon: Icons.mark_email_read_outlined,
    kind: ChatSwipeAction.markRead,
  );
  static const left = (
    label: _Copy.archive,
    setting: _Copy.archive,
    icon: Icons.archive_outlined,
    kind: ChatSwipeAction.lowPriority,
  );

  /// Every action a direction can run, in the picker's order.
  static List<_SwipeOption> options(L10n l10n) => [
    (
      label: l10n.swipeMarkReadOrUnread,
      icon: Icons.mark_email_read_outlined,
      subtitle: null,
      destructive: false,
    ),
    (
      label: _Copy.archive,
      icon: Icons.archive_outlined,
      subtitle: _Copy.swipeArchive,
      destructive: false,
    ),
    (
      label: _Copy.delete,
      icon: Icons.delete_outlined,
      subtitle: _Copy.swipeDelete,
      destructive: true,
    ),
    (
      label: l10n.swipePinOrUnpin,
      icon: Icons.push_pin_outlined,
      subtitle: null,
      destructive: false,
    ),
    (
      label: l10n.swipeMuteOrUnmute,
      icon: Icons.notifications_off_outlined,
      subtitle: null,
      destructive: false,
    ),
    (
      label: l10n.lowPriority,
      icon: Icons.low_priority,
      subtitle: null,
      destructive: false,
    ),
    (
      label: l10n.leave,
      icon: Icons.logout,
      subtitle: l10n.swipeLeaveDescription,
      destructive: true,
    ),
    (
      label: l10n.swipeNone,
      icon: Icons.do_not_disturb_on_outlined,
      subtitle: null,
      destructive: false,
    ),
  ];

  /// Opens the picker of the left swipe, with Archive picked, as the
  /// settings page's own picker does.
  static void showPicker(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final l10n = L10n.of(context);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 512),
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                title: Text(l10n.swipeLeft, style: theme.textTheme.labelSmall),
              ),
              const Divider(height: 1),
              for (final option in options(l10n))
                ListTile(
                  leading: Icon(
                    option.icon,
                    color: option.destructive ? scheme.error : null,
                  ),
                  title: Text(
                    option.label,
                    style: option.destructive
                        ? TextStyle(color: scheme.error)
                        : null,
                  ),
                  subtitle: option.subtitle == null
                      ? null
                      : Text(option.subtitle!),
                  trailing: option.label == _Copy.archive
                      ? Icon(Icons.check, color: scheme.primary)
                      : null,
                  selected: option.label == _Copy.archive,
                  onTap: () {},
                ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final l10n = L10n.of(context);
    final previewColor = SettingsMetrics.rowColor(theme);

    Widget preview(
      String title,
      ({String label, String setting, IconData icon, ChatSwipeAction kind})
      action,
      bool toRight,
    ) => LayoutBuilder(
      builder: (context, constraints) {
        final offset = ChatListSwipe.thresholdFor(constraints.maxWidth) + 30;
        return SwipeRowFrame(
          offset: toRight ? offset : -offset,
          action: SwipeAction(action.kind, action.label, action.icon, () {}),
          armed: true,
          background: previewColor,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: scheme.secondaryContainer,
                foregroundColor: scheme.onSecondaryContainer,
                child: const Icon(Icons.person_outlined),
              ),
              title: Text(title),
              subtitle: Text(action.setting),
            ),
          ),
        );
      },
    );

    Widget direction(
      String title,
      IconData icon,
      ({String label, String setting, IconData icon, ChatSwipeAction kind})
      action,
    ) => SettingsTile(
      leading: Icon(icon),
      title: Text(title),
      subtitle: Text(action.setting),
      trailing: Icon(action.icon, color: scheme.primary),
      onTap: () {},
    );

    return SettingsPage(
      title: l10n.swipeActions,
      nested: true,
      children: [
        SettingsGroup(
          children: [
            SettingsSwitchListTile.adaptive(
              title: l10n.swipeOnChats,
              subtitle: l10n.swipeOnChatsDescription,
              setting: AppSettings.chatListSwipe,
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            SettingsMetrics.pageMargin,
            16,
            SettingsMetrics.pageMargin,
            0,
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(SettingsMetrics.groupRadius),
            child: ColoredBox(
              color: previewColor,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  children: [
                    preview(l10n.swipeRight, right, true),
                    preview(l10n.swipeLeft, left, false),
                  ],
                ),
              ),
            ),
          ),
        ),
        SettingsSectionHeader(l10n.swipeActionsHeading),
        SettingsGroup(
          children: [
            direction(l10n.swipeRight, Icons.swipe_right_outlined, right),
            direction(l10n.swipeLeft, Icons.swipe_left_outlined, left),
          ],
        ),
        SettingsCaption(l10n.swipeActionsFootnote),
      ],
    );
  }
}

void main() {
  late FakeChatListClient client;

  setUpAll(() async {
    final loader = FontLoader('GoogleSansFlex');
    for (final weight in ['Regular', 'Medium']) {
      final file = File(
        'assets/fonts/google_sans_flex/GoogleSansFlex-$weight.ttf',
      );
      loader.addFont(
        Future.value(ByteData.sublistView(file.readAsBytesSync())),
      );
    }
    await loader.load();
    // The icon font ships with the Flutter SDK, beside the test engine.
    final icons = File(
      '${File(Platform.resolvedExecutable).parent.parent.parent.path}'
      '/material_fonts/MaterialIcons-Regular.otf',
    );
    expect(icons.existsSync(), isTrue, reason: icons.path);
    await (FontLoader(
          'MaterialIcons',
        )..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync()))))
        .load();
    final emoji = File(r'C:\Windows\Fonts\seguiemj.ttf');
    if (emoji.existsSync()) {
      await (FontLoader('SegoeEmoji')..addFont(
            Future.value(ByteData.sublistView(emoji.readAsBytesSync())),
          ))
          .load();
    }
  });

  setUp(() async {
    client = await setUpFakeChatList('archive delete leave');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler(
          'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle',
          (_) async =>
              const StandardMessageCodec().encodeMessage(<Object?>[null]),
        );
  });

  tearDown(() => tearDownFakeChatList(client));

  final now = DateTime.now();

  /// The chats of the list, newest first.
  final listChats = <_Chat>[
    (
      '!parla:x',
      'Parla Hoelter',
      '@parla:x',
      'iMessage',
      1,
      'Already in the car',
      2,
    ),
    (
      '!squad:x',
      'Squad Goals',
      null,
      null,
      3,
      'Harrison: Yeah you have to come',
      14,
    ),
    (
      '!harrison:x',
      'Harrison Young',
      '@harrison:x',
      'Telegram',
      0,
      'See you Saturday',
      38,
    ),
    ('!mom:x', 'Mom', '@mom:x', null, 0, 'Call me when you land', 65),
    (
      '!book:x',
      'Book Club',
      null,
      null,
      0,
      'Maya: Chapter 9 by Thursday?',
      190,
    ),
    ('!gray:x', 'Gray Adams', '@gray:x', null, 0, 'Video 0:47', 300),
    (
      '!jordan:x',
      'Jordan Lee',
      '@jordan:x',
      'WhatsApp',
      0,
      'Sounds good, see you there',
      1500,
    ),
    (
      '!climb:x',
      'Climbing Crew',
      null,
      null,
      0,
      'Sam: Tuesday 7pm at Movement',
      2900,
    ),
    (
      '!priya:x',
      'Priya Nair',
      '@priya:x',
      'Google Messages',
      0,
      'Thanks again!',
      4400,
    ),
  ];

  /// The archived chats, newest first.
  final archivedChats = <_Chat>[
    (
      '!dentist:x',
      'Dentist Office',
      '@dentist:x',
      'Google Messages',
      0,
      'Reminder: cleaning Tue 3 PM. Reply C to confirm',
      600,
    ),
    (
      '!lease:x',
      'Lease Renewal',
      null,
      null,
      0,
      'Leasing Office: Your renewal offer is attached',
      3000,
    ),
    (
      '!fantasy:x',
      'Fantasy League',
      null,
      null,
      0,
      'Commissioner: Trade deadline is Friday',
      8000,
    ),
  ];

  /// Adds [chats] to the account. A group's newest message names its
  /// sender before a colon.
  void seed(List<_Chat> chats) {
    for (final (id, name, partner, network, unread, last, ago) in chats) {
      final room = addFakeChat(
        client,
        id,
        name,
        partner: partner,
        notificationCount: unread,
      );
      var sender = partner ?? '@someone:x';
      var body = last;
      if (partner == null && last.contains(': ')) {
        final senderName = last.substring(0, last.indexOf(': '));
        body = last.substring(senderName.length + 2);
        sender = '@${senderName.toLowerCase().replaceAll(' ', '')}:x';
        room.setState(
          StrippedStateEvent(
            type: EventTypes.RoomMember,
            content: {'membership': 'join', 'displayname': senderName},
            senderId: sender,
            stateKey: sender,
          ),
        );
      }
      room.setMessages(
        [body],
        partner: sender,
        end: now.subtract(Duration(minutes: ago)),
      );
      if (network != null) {
        addFakeBridge(
          room,
          bot: '@${network.toLowerCase().replaceAll(' ', '')}bot:x',
          network: network,
        );
      }
    }
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pump(const Duration(seconds: 1));
  }

  Future<GoRouter> pumpApp(
    WidgetTester tester, {
    Size size = _phone,
    double dpr = _phoneDpr,
    String? twoPaneChat,
  }) async {
    tester.view.physicalSize = size * dpr;
    tester.view.devicePixelRatio = dpr;
    addTearDown(tester.view.reset);
    final prefs = await SharedPreferences.getInstance();
    final router = GoRouter(
      initialLocation: '/rooms',
      routes: [
        GoRoute(
          path: '/rooms',
          builder: (_, _) => twoPaneChat != null
              ? TwoColumnLayout(
                  mainView: ChatList(
                    activeChat: twoPaneChat,
                    displayNavigationRail: true,
                  ),
                  sideView: ChatPage(roomId: twoPaneChat),
                )
              : const ChatList(activeChat: null),
          routes: [
            GoRoute(
              path: 'archived',
              builder: (_, _) => _ArchivedPage([
                for (final chat in archivedChats) client.getRoomById(chat.$1)!,
              ]),
            ),
            GoRoute(
              path: 'swipe-settings',
              builder: (_, _) => const _SwipeSettingsPage(),
            ),
            GoRoute(
              path: ':roomid',
              builder: (_, state) =>
                  ChatPage(roomId: state.pathParameters['roomid']!),
            ),
          ],
        ),
      ],
    );
    await tester.pumpWidget(
      RepaintBoundary(
        key: const ValueKey('shot'),
        child: Provider<MatrixState>.value(
          value: _Matrix(client, prefs),
          child: MaterialApp.router(
            debugShowCheckedModeBanner: false,
            localizationsDelegates: L10n.localizationsDelegates,
            supportedLocales: L10n.supportedLocales,
            routerConfig: router,
            builder: (context, child) {
              final theme = FluffyThemes.buildTheme(context, Brightness.dark);
              return Theme(
                data: theme.copyWith(
                  textTheme: theme.textTheme.apply(
                    fontFamilyFallback: const ['SegoeEmoji'],
                  ),
                ),
                child: child!,
              );
            },
          ),
        ),
      ),
    );
    await settle(tester);
    return router;
  }

  /// Saves the window, or [crop] of it, to `<_out>/<name>.png`.
  Future<void> shot(
    WidgetTester tester,
    String name, {
    double dpr = _phoneDpr,
    Rect? crop,
  }) async {
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(const ValueKey('shot')),
    );
    await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: dpr);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      var full = img.decodePng(bytes!.buffer.asUint8List())!;
      if (crop != null) {
        final px = Rect.fromLTRB(
          (crop.left * dpr).clamp(0, full.width).toDouble(),
          (crop.top * dpr).clamp(0, full.height).toDouble(),
          (crop.right * dpr).clamp(0, full.width).toDouble(),
          (crop.bottom * dpr).clamp(0, full.height).toDouble(),
        );
        full = img.copyCrop(
          full,
          x: px.left.round(),
          y: px.top.round(),
          width: px.width.round(),
          height: px.height.round(),
        );
      }
      File('$_out/$name.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(img.encodePng(full));
    });
  }

  /// The chat list row (swipe area and all) that shows [name].
  Rect rowOf(WidgetTester tester, String name) => tester.getRect(
    find
        .ancestor(of: find.text(name), matching: find.byType(ChatListSwipe))
        .first,
  );

  /// Lays [child] over [rect] of the list in [context], on the list's
  /// background so the row under it does not show.
  OverlayEntry cover(BuildContext context, Rect rect, Widget child) {
    final entry = OverlayEntry(
      builder: (context) => Positioned.fromRect(
        rect: rect,
        child: Material(
          type: MaterialType.transparency,
          child: ColoredBox(
            color: Theme.of(context).scaffoldBackgroundColor,
            child: child,
          ),
        ),
      ),
    );
    Overlay.of(context).insert(entry);
    return entry;
  }

  /// Holds the row of [roomId] (named [name]) swiped [offset] past the
  /// threshold on [action], as ChatListSwipe draws it mid-gesture.
  Future<OverlayEntry> swiped(
    WidgetTester tester,
    String roomId,
    String name, {
    required bool toRight,
    required SwipeAction action,
  }) async {
    final list = tester.state<ChatListController>(find.byType(ChatList));
    final rect = rowOf(tester, name);
    final offset = ChatListSwipe.thresholdFor(rect.width) + 40;
    final entry = cover(
      list.context,
      rect,
      SwipeRowFrame(
        offset: toRight ? offset : -offset,
        action: action,
        armed: true,
        child: list.chatListTile(client.getRoomById(roomId)!, null),
      ),
    );
    await settle(tester);
    return entry;
  }

  /// Moves [entry] under the route [inTopRoute] is in. A route pushed after
  /// the entry went in leaves it on top; this puts it back under the dialog
  /// or menu, beneath its scrim, as the row it stands for would be.
  Future<void> sinkUnder(
    WidgetTester tester,
    OverlayEntry entry,
    Finder inTopRoute,
  ) async {
    final context = tester.element(inTopRoute);
    final route = ModalRoute.of(context)!;
    final overlay = Overlay.of(context);
    entry.remove();
    overlay.insert(entry, below: route.overlayEntries.first);
    await settle(tester);
  }

  Future<void> finish(
    WidgetTester tester, [
    List<OverlayEntry> entries = const [],
  ]) async {
    for (final entry in entries) {
      entry
        ..remove()
        ..dispose();
    }
    await finishFakeChatList(tester, client);
  }

  testWidgets('1: swipe left to archive', (tester) async {
    seed(listChats);
    await pumpApp(tester);
    final entry = await swiped(
      tester,
      '!book:x',
      'Book Club',
      toRight: false,
      action: SwipeAction(
        ChatSwipeAction.lowPriority,
        _Copy.archive,
        Icons.archive_outlined,
        () {},
      ),
    );
    await shot(tester, '1_swipe_archive');
    await finish(tester, [entry]);
  });

  testWidgets('2: the chat list with the Archived row', (tester) async {
    // A stand-in chat, newest, whose row the Archived row covers.
    seed([('!slot:x', 'Slot', null, null, 0, 'slot', 0), ...listChats]);
    await pumpApp(tester);
    final list = tester.state<ChatListController>(find.byType(ChatList));
    final entry = cover(
      list.context,
      rowOf(tester, 'Slot'),
      _ArchivedRow([for (final chat in archivedChats) chat.$2]),
    );
    await settle(tester);
    await shot(tester, '2_list_archived_row');
    await finish(tester, [entry]);
  });

  testWidgets('3: the Archived page', (tester) async {
    seed(listChats);
    seed(archivedChats);
    final router = await pumpApp(tester);
    router.push('/rooms/archived');
    await settle(tester);
    await shot(tester, '3_archived_list');
    await finish(tester);
  });

  testWidgets('4: swipe right to delete, and its confirmation', (tester) async {
    seed(listChats);
    await pumpApp(tester);
    final list = tester.state<ChatListController>(find.byType(ChatList));
    final l10n = L10n.of(list.context);
    final entry = await swiped(
      tester,
      '!harrison:x',
      'Harrison Young',
      toRight: true,
      action: SwipeAction(
        ChatSwipeAction.leave,
        _Copy.delete,
        Icons.delete_outlined,
        () {},
      ),
    );
    showOkCancelAlertDialog(
      context: list.context,
      title: _Copy.deleteTitle,
      message: _Copy.deleteMessage,
      okLabel: _Copy.delete,
      cancelLabel: l10n.cancel,
      isDestructive: true,
    );
    await settle(tester);
    await sinkUnder(tester, entry, find.text(_Copy.deleteTitle));
    await shot(tester, '4_swipe_delete_confirm');
    Navigator.of(list.context, rootNavigator: true).pop();
    await settle(tester);
    await finish(tester, [entry]);
  });

  testWidgets('5: a deleted chat back with a new message', (tester) async {
    const _Chat back = (
      '!harrison:x',
      'Harrison Young',
      '@harrison:x',
      'Telegram',
      1,
      'Are you around this weekend?',
      1,
    );
    seed([
      back,
      for (final chat in listChats)
        if (chat.$1 != back.$1) chat,
    ]);
    final router = await pumpApp(tester);
    await shot(tester, '5a_deleted_back_list');
    router.push('/rooms/${back.$1}');
    await settle(tester);
    // Above the first message's date line, the top of what is left.
    final separator = find.byType(TimelineDateSeparator);
    final first = separator.evaluate().isNotEmpty
        ? tester.getRect(separator.first)
        : tester.getRect(find.text(back.$6));
    final context = tester.element(find.text(back.$6));
    final theme = Theme.of(context);
    const height = 2 * StateEventGroup.rhythm + 20;
    final entry = OverlayEntry(
      builder: (context) => Positioned(
        left: first.left,
        width: first.width,
        top: first.top - height,
        height: height,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: StateEventGroup.rhythm,
          ),
          child: Center(
            child: Text(
              _Copy.earlierDeleted,
              style: theme.textTheme.bodySmall!.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ),
    );
    Overlay.of(context, rootOverlay: true).insert(entry);
    await settle(tester);
    await shot(tester, '5b_deleted_back_chat');
    await finish(tester, [entry]);
  });

  testWidgets('6: phone, the chat selected and its menu', (tester) async {
    seed(listChats);
    await pumpApp(tester);
    final list = tester.state<ChatListController>(find.byType(ChatList));
    final l10n = L10n.of(list.context);
    await tester.longPress(chatRowAvatar('Harrison Young'));
    await settle(tester);
    final bar = find.byType(ChatListSelectionBar);
    Finder button(String tooltip) =>
        find.descendant(of: bar, matching: find.byTooltip(tooltip)).first;
    final pin = tester.getRect(button(l10n.pin));
    final more = _menuButton(button(l10n.more));
    final moreRect = tester.getRect(more);
    // Read the overflow menu as the app opens it, to show it again with
    // Leave added.
    await tester.tap(more);
    await settle(tester);
    final overflow = _menuLabels(tester);
    Navigator.of(tester.element(_popupItems().first)).pop();
    await settle(tester);

    // The bar's actions: pin, mute and read as they are, then Archive and
    // Delete in the place of Leave, which moves into the overflow.
    final inBar = tester.element(
      find.descendant(of: button(l10n.pin), matching: find.byType(Icon)),
    );
    final iconTheme = IconTheme.of(inBar);
    final buttonTheme = IconButtonTheme.of(inBar);
    final width = pin.width;
    final scheme = Theme.of(inBar).colorScheme;
    Widget action(IconData icon, String tooltip) => SizedBox(
      width: width,
      child: IconButton(tooltip: tooltip, icon: Icon(icon), onPressed: () {}),
    );
    final entry = OverlayEntry(
      builder: (context) => Positioned.fromRect(
        rect: Rect.fromLTRB(
          moreRect.right - 6 * width,
          pin.top,
          moreRect.right,
          pin.bottom,
        ),
        child: Material(
          color: scheme.surfaceContainer,
          child: IconTheme(
            data: iconTheme,
            child: IconButtonTheme(
              data: buttonTheme,
              child: Row(
                children: [
                  action(Icons.push_pin_outlined, l10n.pin),
                  action(Icons.notifications_off_outlined, l10n.muteChat),
                  action(Icons.mark_email_unread_outlined, l10n.markAsUnread),
                  action(Icons.archive_outlined, _Copy.archive),
                  action(Icons.delete_outlined, _Copy.deleteChat),
                  action(Icons.more_vert, l10n.more),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    Overlay.of(list.context).insert(entry);
    await settle(tester);
    await shot(tester, '6a_phone_selected');
    final menuContext = tester.element(more);
    showMenu<Object?>(
      context: menuContext,
      position: RelativeRect.fromRect(
        moreRect.shift(Offset(0, moreRect.height - 8)),
        Offset.zero & _phone,
      ),
      items: [
        for (final label in overflow) _menuItem(menuContext, label),
        const PopupMenuDivider(),
        _menuItem(menuContext, l10n.leave, destructive: true),
      ],
    );
    await settle(tester);
    await shot(tester, '6b_phone_overflow');
    Navigator.of(tester.element(_popupItems().first)).pop();
    await settle(tester);
    await finish(tester, [entry]);
  });

  testWidgets(
    '7: desktop, the right-click menu of a chat',
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
    (tester) async {
      seed(listChats);
      (client.getRoomById('!parla:x')! as FakeChatListRoom).setMessages(
        [
          'Are we still on for tonight?',
          'Yes! 7 at the usual place',
          'Can you bring the board games?',
          'Already in the car',
        ],
        partner: '@parla:x',
        end: now.subtract(const Duration(minutes: 2)),
      );
      await pumpApp(
        tester,
        size: _desktop,
        dpr: _desktopDpr,
        twoPaneChat: '!parla:x',
      );
      final list = tester.state<ChatListController>(find.byType(ChatList));
      final l10n = L10n.of(list.context);
      final row = tester.getRect(
        find
            .ancestor(
              of: find.text('Harrison Young'),
              matching: find.byType(InkWell),
            )
            .first,
      );
      final click = tester.getCenter(find.text('Harrison Young'));
      await tester.tapAt(
        click,
        buttons: kSecondaryButton,
        kind: PointerDeviceKind.mouse,
      );
      await settle(tester);
      final current = _menuLabels(tester);
      // From the top of the row above, rows being 6 apart, to past the menu.
      final panel = tester.getRect(_menuPanel());
      final crop = Rect.fromLTRB(
        row.left - 32,
        row.top - row.height - 9,
        panel.right + 32,
        panel.bottom + 32,
      );
      // Room below the current menu for the two rows the proposal adds.
      final tall = Rect.fromLTRB(
        crop.left,
        crop.top,
        crop.right,
        crop.bottom + 3 * 48,
      );
      await shot(
        tester,
        '7a_desktop_menu_current',
        dpr: _desktopDpr,
        crop: tall,
      );
      Navigator.of(tester.element(_popupItems().first)).pop();
      await settle(tester);

      // Archive after the read toggle; Delete chat and Leave last, apart.
      final read = {l10n.markAsRead, l10n.markAsUnread};
      showMenu<Object?>(
        context: list.context,
        position: RelativeRect.fromRect(
          click & Size.zero,
          Offset.zero & _desktop,
        ),
        items: [
          for (final label in current)
            if (label != l10n.leave) ...[
              _menuItem(list.context, label),
              if (read.contains(label)) _menuItem(list.context, _Copy.archive),
            ],
          const PopupMenuDivider(),
          _menuItem(list.context, _Copy.deleteChat, destructive: true),
          _menuItem(list.context, l10n.leave, destructive: true),
        ],
      );
      await settle(tester);
      await shot(
        tester,
        '7b_desktop_menu_proposed',
        dpr: _desktopDpr,
        crop: tall,
      );
      Navigator.of(tester.element(_popupItems().first)).pop();
      await settle(tester);
      await finish(tester);
    },
  );

  testWidgets('8: the Leave confirmations', (tester) async {
    seed(listChats);
    await pumpApp(tester);
    final list = tester.state<ChatListController>(find.byType(ChatList));
    final l10n = L10n.of(list.context);
    final harrison = client.getRoomById('!harrison:x')!;
    final network = RoomBridge.fromState(harrison)?.network;
    expect(network, 'Telegram');
    for (final (name, message) in [
      ('8a_leave_bridged', _Copy.leaveBridged(network!)),
      ('8b_leave_matrix', _Copy.leaveMatrix),
    ]) {
      showOkCancelAlertDialog(
        context: list.context,
        title: _Copy.leaveTitle,
        message: message,
        okLabel: l10n.leave,
        cancelLabel: l10n.cancel,
        isDestructive: true,
      );
      await settle(tester);
      await shot(tester, name);
      Navigator.of(list.context, rootNavigator: true).pop();
      await settle(tester);
    }
    await finish(tester);
  });

  testWidgets('9: Settings > Chat > Swipe actions', (tester) async {
    seed(listChats);
    final router = await pumpApp(tester);
    router.push('/rooms/swipe-settings');
    await settle(tester);
    await shot(tester, '9a_settings_swipe');
    _SwipeSettingsPage.showPicker(
      tester.element(find.byType(_SwipeSettingsPage)),
    );
    await settle(tester);
    await shot(tester, '9b_settings_swipe_picker');
    Navigator.of(tester.element(find.text(_Copy.swipeArchive))).pop();
    await settle(tester);
    await finish(tester);
  });

  test('sheet', () {
    img.Image load(String name) =>
        img.decodePng(File('$_out/$name.png').readAsBytesSync())!;
    final background = img.ColorRgb8(24, 24, 28);
    final ink = img.ColorRgb8(235, 235, 240);
    const gap = 32;
    const caption = 40;

    img.Image half(img.Image image) =>
        img.copyResize(image, width: image.width ~/ 2);

    /// [panels] side by side, each under its caption.
    img.Image row(List<(String, img.Image)> panels, String title) {
      const top = 56;
      final width = panels.fold(gap, (sum, p) => sum + p.$2.width + gap);
      final height =
          top + caption + panels.map((p) => p.$2.height).reduce(math.max) + gap;
      final sheet = img.Image(width: width, height: height);
      img.fill(sheet, color: background);
      img.drawString(sheet, title, font: img.arial48, x: gap, y: 4, color: ink);
      var x = gap;
      for (final (label, panel) in panels) {
        img.drawString(
          sheet,
          label,
          font: img.arial24,
          x: x,
          y: top + 4,
          color: ink,
        );
        img.compositeImage(sheet, panel, dstX: x, dstY: top + caption);
        x += panel.width + gap;
      }
      return sheet;
    }

    final rows = [
      row([
        ('1. Swipe left: Archive', half(load('1_swipe_archive'))),
        ('2. Archived row on top', half(load('2_list_archived_row'))),
        ('3. Archived page', half(load('3_archived_list'))),
        ('Settings: Swipe actions', half(load('9a_settings_swipe'))),
        ('Settings: left swipe picker', half(load('9b_settings_swipe_picker'))),
      ], 'Archive: hidden until a new message, history kept'),
      row([
        ('4. Swipe right: Delete', half(load('4_swipe_delete_confirm'))),
        ('5. Back on a new message', half(load('5a_deleted_back_list'))),
        ('5. Only what came after', half(load('5b_deleted_back_chat'))),
      ], 'Delete: cleared for you, back on a new message'),
      row([
        ('6. Long press: bar', half(load('6a_phone_selected'))),
        ('6. Long press: overflow', half(load('6b_phone_overflow'))),
        ('8. Leave, bridged chat', half(load('8a_leave_bridged'))),
        ('8. Leave, Matrix room', half(load('8b_leave_matrix'))),
      ], 'Menus and Leave'),
      row([
        ('Current', load('7a_desktop_menu_current')),
        ('Proposed', load('7b_desktop_menu_proposed')),
      ], 'Desktop right-click'),
    ];
    final sheet = img.Image(
      width: rows.map((r) => r.width).reduce(math.max),
      height: rows.fold(0, (sum, r) => sum + r.height),
    );
    img.fill(sheet, color: background);
    var y = 0;
    for (final r in rows) {
      img.compositeImage(sheet, r, dstY: y);
      y += r.height;
    }
    File('$_out/sheet.png').writeAsBytesSync(img.encodePng(sheet));
  });
}
