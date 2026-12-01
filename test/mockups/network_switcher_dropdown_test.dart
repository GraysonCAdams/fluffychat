// SPDX-FileCopyrightText: 2019-Present Contributors to FluffyChat
//
// SPDX-License-Identifier: AGPL-3.0-or-later

// ignore_for_file: depend_on_referenced_packages

// Renders a redesign of the chat app bar's network switcher from the app's
// own widgets and theme: the real chat page, with a stand-in app bar laid
// over its own that has the same leading, title and overflow menu but, in
// place of the row of network buttons and the dashed plus, one compact
// button showing only the network the next message goes out on. A tap opens
// the app's popup menu under it: each network of the chat with its logo,
// name and the address it reaches the person at, the current one checked,
// then "Add network". Dark theme, to build/network_switcher/:
//
//   before.png     the bar as the app draws it today (phone, two networks)
//   collapsed.png  the compact button (phone, two networks)
//   expanded.png   its menu open
//   single.png     a chat on one network, menu open
//   group.png      a bridged group, menu open
//   desktop.png    the column layout, collapsed above and expanded below
//   sheet.png      all of them side by side
//
//   flutter test test/mockups/network_switcher_dropdown_test.dart

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:fluffychat/config/themes.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/pages/chat/chat.dart';
import 'package:fluffychat/pages/chat/chat_app_bar_title.dart';
import 'package:fluffychat/pages/chat/merged_network_menu.dart';
import 'package:fluffychat/pages/chat_list/chat_list.dart';
import 'package:fluffychat/utils/matrix_features.dart';
import 'package:fluffychat/utils/matrix_sdk_extensions/matrix_locals.dart';
import 'package:fluffychat/utils/merged_contacts/networks.dart';
import 'package:fluffychat/utils/room_kind.dart';
import 'package:fluffychat/widgets/avatar.dart';
import 'package:fluffychat/widgets/chat_settings_popup_menu.dart';
import 'package:fluffychat/widgets/group_online_status_scope.dart';
import 'package:fluffychat/widgets/layouts/two_column_layout.dart';
import 'package:fluffychat/widgets/matrix.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../pages/chat_list/chat_list_fakes.dart';
import '../utils/merged_contacts/fake_rooms.dart' show setMergedContacts;
import '../widgets/online_status_harness.dart';

const _phone = Size(412, 915);
const _phoneDpr = 2.625;
const _desktop = Size(1280, 800);
const _desktopDpr = 1.5;

const _name = 'Maria Fernanda Castillo';
const _imGhost = '@imessage_tel=3a+13125550123:x';
const _gmGhost = '@gmessages_tel=3a+13125550123:x';
const _waGhost = '@whatsapp_tel=3a+13125550188:x';

/// A client that serves the network logos by media ID, so the spaces'
/// avatars load as they do in the app. Anything else is not found.
class _Client extends OnlineStatusClient {
  _Client(super.clientName, {required super.database});

  @override
  bool isLogged() => true;

  void serve(Map<String, Uint8List> media) {
    homeserver = Uri.parse('https://x.example');
    httpClient = MockClient((request) async {
      final path = request.url.path;
      if (path.endsWith('/versions')) {
        return http.Response(
          '{"versions":["v1.11"]}',
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      for (final entry in media.entries) {
        if (path.endsWith('/x/${entry.key}')) {
          return http.Response.bytes(entry.value, 200);
        }
      }
      return http.Response('{"errcode":"M_NOT_FOUND"}', 404);
    });
  }
}

/// A stand-in network logo: a white speech bubble on [color].
Uint8List _logo(img.Color color) {
  final image = img.Image(width: 96, height: 96);
  img.fill(image, color: color);
  final white = img.ColorRgb8(255, 255, 255);
  img.fillCircle(image, x: 48, y: 44, radius: 26, color: white);
  img.fillPolygon(
    image,
    vertices: [img.Point(30, 56), img.Point(24, 76), img.Point(46, 64)],
    color: white,
  );
  return img.encodePng(image);
}

/// One network of the menu: the room a message goes to on it, its bridge
/// space (logo and name) and the address it reaches the person at.
typedef _Network = ({String roomId, Room space, String name, String address});

/// The networks of [controller]'s chat, picked as the app bar's buttons pick
/// them today (ChatNetworkIcons): a merged contact's, one per bridge space,
/// else the one space of the chat.
List<_Network> _networksOf(ChatController controller, BuildContext context) {
  final room = controller.room;
  final l10n = L10n.of(context);
  final locals = MatrixLocals(l10n);
  // The phone number, email address or name the chat reaches the person
  // at, as Chat details shows it (NetworkIdentity.ofChat); a group's size.
  String address(Room chat) {
    if (!chat.isDirectChat) {
      final people = chat.getParticipants().where(
        (u) =>
            MatrixFeatures.forClient(chat.client).bridgeOf(chat)?.bot != u.id,
      );
      return l10n.countParticipants(people.length);
    }
    return MatrixFeatures.handleOf(chat.directChatMatrixID ?? '') ??
        chat.chatDisplayname(locals);
  }

  _Network of(Room space, Room chat) => (
    roomId: chat.id,
    space: space,
    name: space.chatDisplayname(locals),
    address: address(chat),
  );
  final merged = controller.mergedContact != null && controller.isMerged;
  if (merged) {
    final target = controller.composerTarget.roomId;
    final bySpace = <String, _Network>{};
    for (final network
        in controller.mergedNetworks(locals) ?? const <MergedNetwork>[]) {
      final space = network.space;
      if (space == null) continue;
      if (!bySpace.containsKey(space.id) || network.room.id == target) {
        bySpace[space.id] = of(space, network.room);
      }
    }
    return bySpace.values.toList();
  }
  final space = spacesByChild(room.client)[room.id];
  return [if (space != null) of(space, room)];
}

/// The proposed switcher: one extra-small tonal button, 32 high and fully
/// round, with the current network's logo (20, corners 5) and an expand
/// chevron (18). Tapping it opens [_showNetworkMenu] under it; while the
/// menu is open the button takes the selected fill and the chevron turns
/// over.
class _NetworkMenuButton extends StatefulWidget {
  final ChatController controller;

  const _NetworkMenuButton(this.controller);

  static const height = 32.0;

  @override
  State<_NetworkMenuButton> createState() => _NetworkMenuButtonState();
}

class _NetworkMenuButtonState extends State<_NetworkMenuButton> {
  bool _open = false;

  Future<void> _openMenu(List<_Network> networks, String selected) async {
    setState(() => _open = true);
    final controller = widget.controller;
    final locked = controller.isMerged && controller.composerTarget.locked;
    final picked = await _showNetworkMenu(
      context,
      networks: networks,
      selectedRoomId: selected,
      locked: locked,
    );
    if (!mounted) return;
    setState(() => _open = false);
    if (picked == null || picked == selected) return;
    if (picked == _addNetwork) {
      // Today's dashed plus: AddMergedChatButton._open.
      return;
    }
    controller.setMergedSendVia(picked);
    controller.pickSendViaRoom(picked);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final controller = widget.controller;
    final networks = _networksOf(controller, context);
    if (networks.isEmpty) return const SizedBox.shrink();
    final merged = controller.mergedContact != null && controller.isMerged;
    final selected = merged
        ? controller.composerTarget.roomId
        : controller.room.id;
    final current = networks.firstWhere(
      (n) => n.roomId == selected,
      orElse: () => networks.first,
    );
    return Tooltip(
      message: current.name,
      child: Material(
        key: const ValueKey('network-menu-button'),
        color: _open
            ? theme.colorScheme.secondaryContainer
            : theme.colorScheme.surfaceContainerHigh,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _openMenu(networks, current.roomId),
          child: SizedBox(
            height: _NetworkMenuButton.height,
            child: Padding(
              padding: const EdgeInsetsDirectional.only(start: 6, end: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 2,
                children: [
                  Avatar(
                    mxContent: current.space.avatar,
                    name: current.name,
                    size: 20,
                    borderRadius: BorderRadius.circular(5),
                  ),
                  AnimatedRotation(
                    turns: _open ? 0.5 : 0,
                    duration: FluffyThemes.animationDuration,
                    curve: FluffyThemes.animationCurve,
                    child: Icon(
                      Icons.expand_more,
                      size: 18,
                      color: _open
                          ? theme.colorScheme.onSecondaryContainer
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

const _addNetwork = '+add';

/// The menu of [networks] under [anchorContext]'s button, end-aligned with
/// it, as showMergedNetworkMenu places its menu: logo 24 (corners 6), 12,
/// name over address, 12, a 24 slot with the check on [selectedRoomId]; then
/// a divider and "Add network" behind the dashed plus. Rows 56 high, the
/// menu 200 to 280 wide. With [locked] (replying, editing, in a thread) the
/// other networks are shown but cannot be picked.
Future<String?> _showNetworkMenu(
  BuildContext anchorContext, {
  required List<_Network> networks,
  required String selectedRoomId,
  required bool locked,
}) {
  final theme = Theme.of(anchorContext);
  final box = anchorContext.findRenderObject()! as RenderBox;
  final overlay =
      Overlay.of(anchorContext).context.findRenderObject()! as RenderBox;
  final topLeft = box.localToGlobal(Offset.zero, ancestor: overlay);
  const gap = 4.0;
  return showMenu<String>(
    context: anchorContext,
    requestFocus: false,
    position: RelativeRect.fromLTRB(
      topLeft.dx,
      topLeft.dy + box.size.height + gap,
      overlay.size.width - topLeft.dx - box.size.width,
      0,
    ),
    constraints: const BoxConstraints(minWidth: 200, maxWidth: 280),
    items: [
      for (final network in networks)
        PopupMenuItem(
          value: network.roomId,
          height: 56,
          enabled: !locked || network.roomId == selectedRoomId,
          child: Row(
            children: [
              Avatar(
                mxContent: network.space.avatar,
                name: network.name,
                size: 24,
                borderRadius: BorderRadius.circular(6),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      network.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      network.address,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 24,
                child: network.roomId == selectedRoomId
                    ? Icon(
                        Icons.check,
                        size: 20,
                        color: theme.colorScheme.primary,
                      )
                    : null,
              ),
            ],
          ),
        ),
      const PopupMenuDivider(),
      PopupMenuItem(
        value: _addNetwork,
        height: 48,
        child: Row(
          children: [
            SizedBox.square(
              dimension: 24,
              child: CustomPaint(
                painter: _DashedBorderPainter(
                  color: theme.colorScheme.outline,
                  radius: BorderRadius.circular(6),
                ),
                child: Icon(
                  Icons.add,
                  size: 18,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(width: 12),
            const Text('Add network'),
          ],
        ),
      ),
    ],
  );
}

/// AddMergedChatButton's dashed outline (private there), for the menu's
/// "Add network" icon.
class _DashedBorderPainter extends CustomPainter {
  final Color color;
  final BorderRadius radius;

  const _DashedBorderPainter({required this.color, required this.radius});

  static const double _dash = 4;
  static const double _gap = 3;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final outline = Path()
      ..addRRect(radius.toRRect((Offset.zero & size).deflate(0.6)));
    for (final metric in outline.computeMetrics()) {
      for (var at = 0.0; at < metric.length; at += _dash + _gap) {
        canvas.drawPath(metric.extractPath(at, at + _dash), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter old) =>
      old.color != color || old.radius != radius;
}

/// The chat's app bar as ChatView builds it at rest, with the proposed
/// button in place of ChatNetworkIcons.
class _ProposedAppBar extends StatelessWidget {
  final ChatController controller;

  const _ProposedAppBar(this.controller);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final column = FluffyThemes.isColumnMode(context);
    final contact = controller.mergedContact;
    final linked = contact != null && controller.isMerged;
    return GroupOnlineStatusScope(
      client: controller.room.client,
      rooms: linked
          ? [if (contact.isGroup) ...contact.rooms]
          : [if (controller.room.isGroupChat) controller.room],
      child: HeroMode(
        // The real bar under this one has the avatar's hero.
        enabled: false,
        child: AppBar(
          backgroundColor: theme.colorScheme.surface,
          automaticallyImplyLeading: false,
          leading: column ? null : const Center(child: BackButton()),
          titleSpacing: column ? 24 : 0,
          title: ChatAppBarTitle(controller),
          actions: [
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: _NetworkMenuButton(controller),
            ),
            ChatSettingsPopupMenu(
              controller.room,
              true,
              onChatDetails: controller.isMerged
                  ? controller.openDetails
                  : null,
              mergedContactId: controller.isMerged
                  ? controller.mergedContact?.id
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}

/// The real chat page, and the proposed app bar over its own once
/// [proposed] holds the page's controller.
class _Stage extends StatelessWidget {
  final Widget page;
  final ValueNotifier<ChatController?> proposed;

  const _Stage({required this.page, required this.proposed});

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned.fill(child: page),
      ValueListenableBuilder(
        valueListenable: proposed,
        builder: (context, controller, _) => controller == null
            ? const SizedBox.shrink()
            : Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: _ProposedAppBar(controller),
              ),
      ),
    ],
  );
}

void main() {
  late _Client client;
  final out = Directory('build/network_switcher');

  setUpAll(() async {
    await loadAppFonts();
    out.createSync(recursive: true);
  });

  setUp(() async {
    client = await setUpFakeChatList(
      'network switcher mockup',
      create: (name, database) => _Client(name, database: database),
    );
    client.serve({
      'imessage': _logo(img.ColorRgb8(0x34, 0xC7, 0x59)),
      'gmessages': _logo(img.ColorRgb8(0x1A, 0x73, 0xE8)),
      'whatsapp': _logo(img.ColorRgb8(0x25, 0xD3, 0x66)),
    });
    final now = DateTime(2026, 11, 30, 18, 40);
    FakeChatListRoom chat(
      String id,
      String name,
      String ghost,
      String network,
      String bot,
      List<String> messages,
      DateTime end,
    ) {
      final room = addFakeChat(client, id, name, partner: ghost);
      addFakeBridge(room, bot: bot, network: network);
      room.setMessages(messages, partner: ghost, end: end);
      return room;
    }

    chat('!im:x', _name, _imGhost, 'iMessage', '@imessagebot:x', const [
      'are we still on for saturday?',
      'yes! 7 at the usual place',
      'perfect, I will bring the board games',
    ], now.subtract(const Duration(minutes: 20)));
    chat('!gm:x', _name, _gmGhost, 'Google Messages', '@gmessagesbot:x', const [
      'running 10 min late',
      'no worries, grabbing a table',
    ], now);
    chat('!wa:x', 'Payton Hill', _waGhost, 'WhatsApp', '@whatsappbot:x', const [
      'did you see the game last night?',
      'unreal ending',
    ], now);
    final grp = FakeChatListRoom(id: '!grp:x', client: client);
    grp.setState(
      StrippedStateEvent(
        type: EventTypes.RoomName,
        content: {'name': 'Game night'},
        senderId: '@imessagebot:x',
        stateKey: '',
      ),
    );
    addFakeBridge(grp);
    for (final (user, name) in [
      ('@me:x', 'Gray'),
      ('@imessagebot:x', 'iMessage bridge bot'),
      (_imGhost, _name),
      ('@imessage_tel=3a+13125550144:x', 'Drew Andersen'),
      ('@imessage_tel=3a+13125550155:x', 'Harrison Young'),
    ]) {
      grp.setState(
        StrippedStateEvent(
          type: EventTypes.RoomMember,
          content: {'membership': 'join', 'displayname': name},
          senderId: user,
          stateKey: user,
        ),
      );
    }
    client.serverMembers['!grp:x'] = [];
    grp.setMessages(
      const ['who is hosting this week?', 'my place, 7pm'],
      partner: '@imessage_tel=3a+13125550144:x',
      end: now,
    );
    client.rooms.add(grp);
    for (final (id, name, media, children) in [
      ('!sp-im:x', 'iMessage', 'imessage', ['!im:x', '!grp:x']),
      ('!sp-gm:x', 'Google Messages', 'gmessages', ['!gm:x']),
      ('!sp-wa:x', 'WhatsApp', 'whatsapp', ['!wa:x']),
    ]) {
      addFakeSpace(client, id, name, children).setState(
        StrippedStateEvent(
          type: EventTypes.RoomAvatar,
          content: {'url': 'mxc://x/$media'},
          senderId: '@bridge:x',
          stateKey: '',
        ),
      );
    }
    // Maria on iMessage and Google Messages, linked; iMessage by default.
    setMergedContacts(client, {
      'c_1': {
        'rooms': ['!im:x', '!gm:x'],
        'send_via': '!im:x',
        'updated': 1,
      },
    });
  });

  tearDown(() => tearDownFakeChatList(client));

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> render(
    WidgetTester tester,
    String name, {
    required ChatPage page,
    bool proposed = true,
    bool open = false,
    bool desktop = false,
  }) async {
    final size = desktop ? _desktop : _phone;
    final dpr = desktop ? _desktopDpr : _phoneDpr;
    tester.view.physicalSize = size * dpr;
    tester.view.devicePixelRatio = dpr;
    addTearDown(tester.view.reset);
    // Real shadows: tests otherwise draw each one as a black outline. Put
    // back before the test ends, which checks it.
    debugDisableShadows = false;
    final prefs = await SharedPreferences.getInstance();
    final controller = ValueNotifier<ChatController?>(null);
    final stage = _Stage(page: page, proposed: controller);
    final router = GoRouter(
      initialLocation: '/rooms/chat',
      routes: [
        GoRoute(
          path: '/rooms',
          builder: (_, _) => const Scaffold(body: Text('chat list')),
          routes: [
            GoRoute(
              path: 'chat',
              builder: (_, _) => desktop
                  ? TwoColumnLayout(
                      mainView: ChatList(
                        activeChat: page.roomId,
                        displayNavigationRail: true,
                      ),
                      sideView: stage,
                    )
                  : stage,
            ),
          ],
        ),
      ],
    );
    await tester.pumpWidget(
      RepaintBoundary(
        key: const ValueKey('shot'),
        child: Provider<MatrixState>.value(
          value: FakeChatMatrix(client, prefs),
          child: MaterialApp.router(
            debugShowCheckedModeBanner: false,
            localizationsDelegates: L10n.localizationsDelegates,
            supportedLocales: L10n.supportedLocales,
            routerConfig: router,
            builder: (context, child) => Theme(
              data: FluffyThemes.buildTheme(context, Brightness.dark),
              child: child!,
            ),
          ),
        ),
      ),
    );
    await settle(tester);
    if (proposed) {
      controller.value = tester.state<ChatController>(
        find.byType(ChatPageWithRoom),
      );
      await settle(tester);
    }
    if (open) {
      await tester.tap(find.byKey(const ValueKey('network-menu-button')));
      await settle(tester);
    }
    await settle(tester);
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(const ValueKey('shot')),
    );
    await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: dpr);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      File(
        '${out.path}/$name.png',
      ).writeAsBytesSync(bytes!.buffer.asUint8List());
      image.dispose();
    });
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 11));
    debugDisableShadows = true;
  }

  const merged = ChatPage(roomId: '!im:x', contactId: 'c_1');

  testWidgets(
    'before: today',
    (tester) => render(tester, 'before', page: merged, proposed: false),
  );
  testWidgets(
    'collapsed',
    (tester) => render(tester, 'collapsed', page: merged),
  );
  testWidgets(
    'expanded',
    (tester) => render(tester, 'expanded', page: merged, open: true),
  );
  testWidgets(
    'single network',
    (tester) => render(
      tester,
      'single',
      page: const ChatPage(roomId: '!wa:x'),
      open: true,
    ),
  );
  testWidgets(
    'group',
    (tester) => render(
      tester,
      'group',
      page: const ChatPage(roomId: '!grp:x'),
      open: true,
    ),
  );
  testWidgets(
    'desktop collapsed',
    (tester) =>
        render(tester, 'desktop_collapsed', page: merged, desktop: true),
  );
  testWidgets(
    'desktop expanded',
    (tester) => render(
      tester,
      'desktop_expanded',
      page: merged,
      desktop: true,
      open: true,
    ),
  );

  img.Image read(String name) =>
      img.decodePng(File('${out.path}/$name.png').readAsBytesSync())!;

  img.Image labelled(List<(String, img.Image)> frames, {int gap = 48}) {
    final width = frames.fold(gap, (w, f) => w + f.$2.width + gap);
    final height =
        frames.fold(0, (h, f) => h > f.$2.height ? h : f.$2.height) + gap * 3;
    final sheet = img.Image(width: width, height: height);
    img.fill(sheet, color: img.ColorRgb8(18, 18, 20));
    var x = gap;
    for (final (label, frame) in frames) {
      img.drawString(
        sheet,
        label,
        font: img.arial48,
        x: x,
        y: gap ~/ 2,
        color: img.ColorRgb8(230, 230, 230),
      );
      img.compositeImage(sheet, frame, dstX: x, dstY: gap * 2);
      x += frame.width + gap;
    }
    return sheet;
  }

  test('desktop.png and sheet.png', () {
    final desktopA = read('desktop_collapsed');
    final desktopB = read('desktop_expanded');
    final desktop = img.Image(
      width: desktopA.width,
      height: desktopA.height * 2 + 24,
    );
    img.fill(desktop, color: img.ColorRgb8(18, 18, 20));
    img.compositeImage(desktop, desktopA);
    img.compositeImage(desktop, desktopB, dstY: desktopA.height + 24);
    File('${out.path}/desktop.png').writeAsBytesSync(img.encodePng(desktop));

    final phones = labelled([
      for (final name in ['before', 'collapsed', 'expanded', 'single', 'group'])
        (name, read(name)),
    ]);
    final desktops = labelled([
      ('desktop collapsed', desktopA),
      ('desktop expanded', desktopB),
    ]);
    final sheet = img.Image(
      width: phones.width > desktops.width ? phones.width : desktops.width,
      height: phones.height + desktops.height,
    );
    img.fill(sheet, color: img.ColorRgb8(18, 18, 20));
    img.compositeImage(sheet, phones);
    img.compositeImage(sheet, desktops, dstY: phones.height);
    File('${out.path}/sheet.png').writeAsBytesSync(img.encodePng(sheet));
  });
}
