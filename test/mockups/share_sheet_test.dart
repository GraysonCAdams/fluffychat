// SPDX-FileCopyrightText: 2019-Present Contributors to FluffyChat
//
// SPDX-License-Identifier: AGPL-3.0-or-later

// ignore_for_file: depend_on_referenced_packages, implementation_imports

// Renders a share sheet mockup from the app's own widgets and theme: the
// sheet sliding up over the app that shared, with New chat's To field, the
// recent chats as the chat list draws them, the shared link as a link
// preview card (or a photo staged in the composer) and the chat composer;
// then the snack bar after sending. As in New chat, a name typed into the
// To field brings its suggestions, a second person makes a new group (the
// title names it, the network switcher fades the networks that cannot take
// everyone), and a group chat picked is locked in as the recipient. Group
// chats show their members as the chat list does. Phone size, to
// build/share_sheet/:
//
//   A.png  dark, Mia Chen in the To field, a shared link
//   B.png  dark, nobody in the To field yet
//   C.png  dark, after sending: the sheet gone, a snack bar
//   D.png  light, as A
//   E.png  dark, a shared photo staged in the composer
//   F.png  dark, "ja" typed into the To field: New chat's suggestions
//   G.png  dark, Mia Chen and Jamie Park in the To field: a new group
//   H.png  dark, the Family group picked from the recent chats
//   sheet.png   A to E side by side
//   sheet2.png  F to H side by side
//
//   flutter test test/mockups/share_sheet_test.dart
//
// The page behind the sheet is build/share_sheet/host.png when there is
// one, else a plain stand-in.

import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:cross_file/cross_file.dart';
import 'package:fluffychat/config/app_config.dart';
import 'package:fluffychat/config/themes.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/pages/chat/chat.dart';
import 'package:fluffychat/pages/chat/chat_input_row.dart';
import 'package:fluffychat/pages/chat/events/link_preview_card.dart';
import 'package:fluffychat/pages/new_private_chat/compose_widgets.dart';
import 'package:fluffychat/pages/new_private_chat/new_private_chat.dart';
import 'package:fluffychat/pages/new_private_chat/new_private_chat_view.dart';
import 'package:fluffychat/utils/adaptive_bottom_sheet.dart';
import 'package:fluffychat/utils/bridge_provisioning.dart';
import 'package:fluffychat/utils/link_preview.dart';
import 'package:fluffychat/utils/new_chat/new_chat_people.dart';
import 'package:fluffychat/utils/new_chat/new_chat_search.dart';
import 'package:fluffychat/utils/new_chat/new_group.dart';
import 'package:fluffychat/widgets/avatar.dart';
import 'package:fluffychat/widgets/group_avatar.dart';
import 'package:fluffychat/widgets/matrix.dart';
import 'package:fluffychat/widgets/read_only_conversation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:matrix/src/models/timeline_chunk.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../pages/chat_list/chat_list_fakes.dart';

const _width = 412.0;
const _height = 915.0;
const _dpr = 2.625;

/// The height of the keyboard the system shows below the sheet.
const _keyboard = 300.0;

const _mia = '!mia:x';
const _family = '!family:x';

const _imessageBridge = BridgeInfo(
  name: 'imessage',
  networkId: 'imessage',
  displayName: 'iMessage',
  icon: null,
  loginId: 'login-imessage',
  spaceRoomId: '!imessage-space:x',
  bridgeBot: '@imessagebot:x',
);

const _gmessagesBridge = BridgeInfo(
  name: 'gmessages',
  networkId: 'gmessages',
  displayName: 'Google Messages',
  icon: null,
  loginId: 'login-gmessages',
  spaceRoomId: '!gmessages-space:x',
  bridgeBot: '@gmessagesbot:x',
);

const _whatsappBridge = BridgeInfo(
  name: 'whatsapp',
  networkId: 'whatsapp',
  displayName: 'WhatsApp',
  icon: null,
  loginId: 'login-whatsapp',
  spaceRoomId: '!whatsapp-space:x',
  bridgeBot: '@whatsappbot:x',
);

/// The people the user's bridges list: Mia's and Jamie's iMessage ghosts
/// (the same accounts as their chats), and two people the user has no chat
/// with yet.
const _bridgeContacts = [
  BridgeContactInput(
    _imessageBridge,
    BridgeUser(
      id: 'tel:+13125550101',
      name: 'Mia Chen',
      identifiers: ['tel:+13125550101'],
      mxid: '@imessage_mia:x',
    ),
  ),
  BridgeContactInput(
    _imessageBridge,
    BridgeUser(
      id: 'tel:+13125550134',
      name: 'Jamie Park',
      identifiers: ['tel:+13125550134'],
      mxid: '@imessage_jamie:x',
    ),
  ),
  BridgeContactInput(
    _gmessagesBridge,
    BridgeUser(
      id: '1.42',
      name: 'Jasmine Wu',
      identifiers: ['tel:+13125550142'],
    ),
  ),
  BridgeContactInput(
    _whatsappBridge,
    BridgeUser(
      id: '13125550177',
      name: 'Jake Morales',
      identifiers: ['tel:+13125550177'],
      mxid: '@whatsapp_13125550177:x',
    ),
  ),
];

/// A client for pictures only: it is logged in, so [MxcImage] loads, and
/// serves [media] by media ID.
class _MediaClient extends Client {
  final Map<String, Uint8List> media;

  _MediaClient(this.media, DatabaseApi database)
    : super(
        'share sheet media',
        database: database,
        httpClient: MockClient((request) async {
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
        }),
      ) {
    homeserver = Uri.parse('https://x.example');
  }

  @override
  bool isLogged() => true;
}

class _Matrix extends FakeMatrix {
  _Matrix(super.fakeClient, super.prefs);

  @override
  bool get isMultiAccount => false;
}

/// New chat with nothing to load or ask: the user's three networks, the
/// people they list and one phone contact. Every network reaches the people
/// it lists; Google Messages also reaches Mia by her number.
class _Delivery extends NewChatDelivery {
  @override
  Future<void> loadSources(Client client, NewChatSources sources) async {
    sources.bridges = const [
      _imessageBridge,
      _gmessagesBridge,
      _whatsappBridge,
    ];
    sources.bridgeContacts = _bridgeContacts;
    sources.phoneBook = const [
      PhoneBookEntry(name: 'Jada Brooks', phones: ['(312) 555-0188']),
    ];
    sources.onChanged();
  }

  @override
  Future<bool> hasBridges(Client client) async => true;

  @override
  Future<BridgeLookups> lookupsOn(Client client, BridgeInfo bridge) async =>
      BridgeLookups.knownFor(bridge);

  @override
  Future<BridgeGroupType?> groupTypeOn(
    Client client,
    BridgeInfo bridge,
  ) async => switch (bridge.name) {
    'imessage' => const BridgeGroupType(id: 'group', nameAllowed: true),
    'gmessages' => const BridgeGroupType(id: 'group', minParticipants: 2),
    _ => const BridgeGroupType(
      id: 'group',
      nameAllowed: true,
      nameRequired: true,
    ),
  };

  @override
  Future<BridgeUser?> resolveOnNetwork(
    Client client,
    BridgeInfo bridge,
    String identifier,
  ) async => bridge.name == 'gmessages' && identifier.contains('3125550101')
      ? const BridgeUser(
          id: '1.17',
          name: 'Mia Chen',
          identifiers: ['tel:+13125550101'],
        )
      : null;

  @override
  Future<Timeline> openTimeline(
    ExistingChat chat, {
    void Function()? onUpdate,
  }) async => Timeline(
    room: chat.room,
    chunk: TimelineChunk(events: []),
  );
}

/// A network as the chat list badges it: its space's name and picture.
typedef _Network = (String name, String mediaId);

const _imessage = ('iMessage', 'imessage');
const _gmessages = ('Google Messages', 'gmessages');
const _whatsapp = ('WhatsApp', 'whatsapp');

/// A recent chat: [Avatar] (for a group without a picture, [GroupAvatar]'s
/// collage of its members) with its network's badge in the corner, laid
/// out as ChatListItem draws them, and the name below.
class _RecentChat extends StatelessWidget {
  final String name;
  final _Network network;
  final Client media;
  final Room? room;

  const _RecentChat(this.name, this.network, this.media, this.room);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final background = theme.colorScheme.surfaceContainerLow;
    final room = this.room;
    return SizedBox(
      width: 72,
      child: Column(
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              room != null && GroupAvatar.shows(room)
                  ? GroupAvatar(room: room, name: name)
                  : Avatar(name: name, size: Avatar.defaultSize),
              Positioned(
                right: -4,
                bottom: -4,
                child: Avatar(
                  shapeBorder: RoundedSuperellipseBorder(
                    side: BorderSide(width: 2, color: background),
                    borderRadius: BorderRadius.circular(
                      AppConfig.spaceBorderRadius * 0.5,
                    ),
                  ),
                  borderRadius: BorderRadius.circular(
                    AppConfig.spaceBorderRadius * 0.5,
                  ),
                  mxContent: Uri.parse('mxc://x/${network.$2}'),
                  client: media,
                  size: Avatar.defaultSize * 0.42,
                  name: network.$1,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            name.split(' ').first,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelMedium,
          ),
        ],
      ),
    );
  }
}

/// The sheet: To field, recent chats, what is shared, composer. The rest
/// is New chat's, shown when New chat shows it: its group title and network
/// switcher in the header, its suggestions over the recent chats and what
/// is shared while a name is typed, and the line that the first message
/// creates the group in place of the recent chats.
class _ShareSheet extends StatelessWidget {
  final NewPrivateChatController newChat;
  final ChatController chat;
  final LinkPreviewData? link;
  final Client media;

  /// The app's state with [media] as its client, for New chat's network
  /// logos, which load through the app's client.
  final MatrixState withMedia;

  const _ShareSheet({
    required this.newChat,
    required this.chat,
    required this.link,
    required this.media,
    required this.withMedia,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = L10n.of(context);
    final client = Matrix.of(context).client;
    final link = this.link;
    final typing = newChat.controller.text.isNotEmpty;
    final newGroup = newChat.group.isGroup && newChat.conversation == null;
    Widget withLogos(Widget child) =>
        Provider<MatrixState>.value(value: withMedia, child: child);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            // The group title's own padding lines its text up with the
            // plain title's, as in New chat's app bar.
            padding: EdgeInsets.fromLTRB(
              newChat.showGroupName ? 16 : 24,
              0,
              12,
              0,
            ),
            child: Row(
              children: [
                Expanded(
                  child: newChat.showGroupName
                      ? Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: DefaultTextStyle.merge(
                            style: theme.textTheme.titleLarge,
                            child: GroupTitleButton(newChat),
                          ),
                        )
                      : Text('Send to', style: theme.textTheme.titleLarge),
                ),
                if (newChat.showNetworkSwitcher)
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: withLogos(ComposeNetworkSwitcher(newChat)),
                  ),
                IconButton(icon: const Icon(Icons.close), onPressed: () {}),
              ],
            ),
          ),
          if (newChat.groupLocked)
            _LockedGroupTo(newChat)
          else
            RecipientField(newChat),
          ComposeNetworkCheckFailed(newChat),
          Stack(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (newGroup)
                    ConversationEmptyHistory(text: l10n.composeNewGroupHint)
                  else
                    SizedBox(
                      height: 92,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        children: [
                          for (final (id, name, network) in [
                            (_mia, 'Mia Chen', _imessage),
                            ('!jordan:x', 'Jordan Lee', _gmessages),
                            ('!sam:x', 'Sam Rivera', _imessage),
                            (_family, 'Family', _imessage),
                            ('!payton:x', 'Payton Hill', _whatsapp),
                          ])
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: _RecentChat(
                                name,
                                network,
                                media,
                                client.getRoomById(id),
                              ),
                            ),
                        ],
                      ),
                    ),
                  if (link != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: LinkPreviewCard(
                          preview: link,
                          client: media,
                          textColor: theme.colorScheme.onSurface,
                        ),
                      ),
                    ),
                ],
              ),
              // While a name is typed, New chat's suggestions cover what is
              // under the To field, as they cover its conversation.
              if (typing)
                Positioned.fill(
                  child: Material(
                    color:
                        theme.bottomSheetTheme.modalBackgroundColor ??
                        theme.bottomSheetTheme.backgroundColor ??
                        theme.colorScheme.surfaceContainerLow,
                    child: withLogos(_Suggestions(newChat)),
                  ),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
            child: ChatComposer(chat),
          ),
        ],
      ),
    );
  }
}

/// New chat's suggestions for the To field's text, as its view lists the
/// people: one [NewChatPersonTile] each, ticked when in the To field and
/// greyed out with the reason when they cannot join the people picked. The
/// directory's Matrix users would follow them; the test's directory has
/// none.
class _Suggestions extends StatelessWidget {
  final NewPrivateChatController controller;

  const _Suggestions(this.controller);

  @override
  Widget build(BuildContext context) {
    final people = controller.suggestedPeople;
    return ListView.builder(
      itemCount: people.length,
      itemBuilder: (context, i) {
        final person = people[i];
        return NewChatPersonTile(
          person: person,
          onTap: () => controller.pickPerson(person),
          picked: controller.isRecipient(person),
          blockedReason: controller.groupBlockOf(person),
        );
      },
    );
  }
}

/// [RecipientField]'s row for a group chat picked as the recipient, with
/// the chat list's [GroupAvatar] where RecipientField draws the group's
/// initials.
class _LockedGroupTo extends StatelessWidget {
  final NewPrivateChatController controller;

  const _LockedGroupTo(this.controller);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = L10n.of(context);
    final chat = controller.recipients.single;
    final existing = chat.chat;
    final room = existing != null && existing.contact == null
        ? existing.room
        : null;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
        child: Row(
          spacing: 8,
          children: [
            Text(
              l10n.composeTo,
              style: theme.textTheme.bodyLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            room != null && GroupAvatar.shows(room)
                ? GroupAvatar(room: room, name: chat.name, size: 28)
                : Avatar(mxContent: chat.avatar, name: chat.name, size: 28),
            Flexible(
              child: Text(
                chat.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.close),
              iconSize: 18,
              visualDensity: VisualDensity.compact,
              tooltip: l10n.remove,
              onPressed: () => controller.removeRecipient(groupMemberKey(chat)),
            ),
          ],
        ),
      ),
    );
  }
}

/// The page of the app that shared, with the offstage pages the sheet
/// borrows its controllers from.
class _Host extends StatelessWidget {
  final ImageProvider? page;
  final Widget sources;

  const _Host({required this.page, required this.sources});

  @override
  Widget build(BuildContext context) {
    final page = this.page;
    return Scaffold(
      backgroundColor: Colors.white,
      body: Stack(
        fit: StackFit.expand,
        children: [
          Offstage(child: sources),
          Positioned.fill(
            child: page == null
                ? const _PlainPage()
                : Image(
                    image: page,
                    fit: BoxFit.fitWidth,
                    alignment: Alignment.topCenter,
                  ),
          ),
        ],
      ),
    );
  }
}

class _PlainPage extends StatelessWidget {
  const _PlainPage();

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Colors.white,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 56, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 16,
        children: [
          Container(
            height: 40,
            decoration: BoxDecoration(
              color: const Color(0xFFEEF0F3),
              borderRadius: BorderRadius.circular(20),
            ),
          ),
          Container(
            height: 200,
            decoration: BoxDecoration(
              color: const Color(0xFFB07040),
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          for (final width in [1.0, 0.9, 0.95, 0.6])
            FractionallySizedBox(
              widthFactor: width,
              child: Container(height: 14, color: const Color(0xFFE2E4E8)),
            ),
        ],
      ),
    ),
  );
}

/// The system keyboard below the sheet, as plain keys.
class _Keyboard extends StatelessWidget {
  final Brightness brightness;

  const _Keyboard(this.brightness);

  @override
  Widget build(BuildContext context) {
    final dark = brightness == Brightness.dark;
    final key = dark ? const Color(0xFF3C3F44) : Colors.white;
    Widget row(int keys, {double inset = 0}) => Padding(
      padding: EdgeInsets.symmetric(horizontal: 6 + inset),
      child: Row(
        children: [
          for (var i = 0; i < keys; i++)
            Expanded(
              child: Container(
                height: 46,
                margin: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: key,
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
            ),
        ],
      ),
    );
    return Container(
      height: _keyboard,
      color: dark ? const Color(0xFF1F2024) : const Color(0xFFE8EAED),
      padding: const EdgeInsets.only(top: 12),
      child: Column(children: [row(10), row(9, inset: 16), row(9), row(5)]),
    );
  }
}

/// A warm photo-like gradient, for the shared link's picture and photo.
Uint8List _photo() {
  final image = img.Image(width: 1200, height: 630);
  for (var y = 0; y < image.height; y++) {
    for (var x = 0; x < image.width; x++) {
      final t = (x / image.width + y / image.height) / 2;
      final glow = max(
        0.0,
        1 - (Point(x, y).distanceTo(Point(380, 200)) / 700),
      );
      image.setPixelRgb(
        x,
        y,
        (206 - 120 * t + 30 * glow).clamp(0, 255).toInt(),
        (140 - 100 * t + 20 * glow).clamp(0, 255).toInt(),
        (90 - 70 * t + 10 * glow).clamp(0, 255).toInt(),
      );
    }
  }
  return img.encodePng(image);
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

/// An iMessage group chat named [name] without a picture, as the bridge
/// sets one up: the user and [members], the first of them the newest
/// sender, at [last].
void _addGroup(
  Client client,
  String id,
  String name,
  List<(String, String)> members,
  DateTime last,
) {
  final room = FakeChatListRoom(
    id: id,
    client: client,
    membership: Membership.join,
  );
  room.setState(
    StrippedStateEvent(
      type: EventTypes.RoomName,
      content: {'name': name},
      senderId: _imessageBridge.bridgeBot!,
      stateKey: '',
    ),
  );
  for (final (userId, displayname) in [(client.userID!, 'Me'), ...members]) {
    room.setState(
      StrippedStateEvent(
        type: EventTypes.RoomMember,
        content: {'membership': 'join', 'displayname': displayname},
        senderId: userId,
        stateKey: userId,
      ),
    );
  }
  addFakeBridge(room, bot: _imessageBridge.bridgeBot!);
  room.lastEvent = Event(
    content: {'msgtype': 'm.text', 'body': 'hello from $name'},
    type: EventTypes.Message,
    eventId: '\$$id-last',
    senderId: members.first.$1,
    originServerTs: last,
    room: room,
  );
  client.rooms.add(room);
}

void main() {
  late FakeChatListClient client;
  late _MediaClient media;
  final out = Directory('build/share_sheet');

  setUpAll(() async {
    final loader = FontLoader('GoogleSansFlex');
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      loader.addFont(
        Future.value(
          ByteData.sublistView(
            File(
              'assets/fonts/google_sans_flex/GoogleSansFlex-$weight.ttf',
            ).readAsBytesSync(),
          ),
        ),
      );
    }
    await loader.load();
    final icons = File(
      '${File(Platform.resolvedExecutable).parent.parent.parent.path}'
      '/material_fonts/MaterialIcons-Regular.otf',
    );
    expect(icons.existsSync(), isTrue, reason: icons.path);
    final iconLoader = FontLoader('MaterialIcons')
      ..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync())));
    await iconLoader.load();
    out.createSync(recursive: true);
  });

  setUp(() async {
    client = await setUpFakeChatList('share sheet');
    final now = DateTime.now();
    final mia = addFakeChat(
      client,
      _mia,
      'Mia Chen',
      partner: '@imessage_mia:x',
      lastMessageTime: now,
    );
    mia.setState(
      StrippedStateEvent(
        type: 'm.bridge',
        content: {
          'bridgebot': '@imessagebot:x',
          'protocol': {'id': 'imessage', 'displayname': 'iMessage'},
        },
        senderId: '@imessagebot:x',
        stateKey: 'net/$_mia',
      ),
    );
    for (final (i, (id, name, partner)) in [
      ('!jordan:x', 'Jordan Lee', '@gmessages_jordan:x'),
      ('!sam:x', 'Sam Rivera', '@imessage_sam:x'),
      ('!payton:x', 'Payton Hill', '@whatsapp_payton:x'),
    ].indexed) {
      addFakeChat(
        client,
        id,
        name,
        partner: partner,
        lastMessageTime: now.subtract(Duration(hours: i + 1)),
      );
    }
    _addGroup(client, _family, 'Family', [
      ('@imessage_mom:x', 'Mom'),
      ('@imessage_dad:x', 'Dad'),
      ('@imessage_ellie:x', 'Ellie Chen'),
    ], now.subtract(const Duration(hours: 4)));
    addFakeChat(
      client,
      '!jamie:x',
      'Jamie Park',
      partner: '@imessage_jamie:x',
      lastMessageTime: now.subtract(const Duration(days: 2)),
    );
    _addGroup(client, '!japan:x', 'Japan trip', [
      ('@imessage_kenji:x', 'Kenji Sato'),
      ('@imessage_jamie:x', 'Jamie Park'),
      ('@imessage_sofia:x', 'Sofia Reyes'),
    ], now.subtract(const Duration(days: 3)));
    // Each network's chats in its bridge's space, whose picture is the
    // network's logo.
    for (final (bridge, network, chats) in [
      (
        _imessageBridge,
        _imessage,
        [_mia, '!sam:x', _family, '!jamie:x', '!japan:x'],
      ),
      (_gmessagesBridge, _gmessages, ['!jordan:x']),
      (_whatsappBridge, _whatsapp, ['!payton:x']),
    ]) {
      addFakeSpace(client, bridge.spaceRoomId!, network.$1, chats).setState(
        StrippedStateEvent(
          type: EventTypes.RoomAvatar,
          content: {'url': 'mxc://x/${network.$2}'},
          senderId: bridge.bridgeBot!,
          stateKey: '',
        ),
      );
    }
    media = _MediaClient(
      {
        'imessage': _logo(img.ColorRgb8(0x34, 0xC7, 0x59)),
        'gmessages': _logo(img.ColorRgb8(0x1A, 0x73, 0xE8)),
        'whatsapp': _logo(img.ColorRgb8(0x25, 0xD3, 0x66)),
        'ramen': _photo(),
      },
      await MatrixSdkDatabase.init(
        'share sheet media',
        database: await databaseFactoryFfi.openDatabase(':memory:'),
        sqfliteFactory: databaseFactoryFfi,
      ),
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler(
          'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle',
          (_) async =>
              const StandardMessageCodec().encodeMessage(<Object?>[null]),
        );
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

  final link = LinkPreviewData(
    url: Uri.parse('https://chicago.eater.com/ramen'),
    title: 'The 14 best bowls of ramen in Chicago',
    siteName: 'chicago.eater.com',
    image: Uri.parse('mxc://x/ramen'),
    imageWidth: 1200,
    imageHeight: 630,
  );

  Future<void> render(
    WidgetTester tester,
    String name, {
    Brightness brightness = Brightness.dark,
    bool recipient = true,
    bool photo = false,
    bool sent = false,
    String? typed,
    ({String query, String name})? second,
    String? group,
  }) async {
    tester.view.physicalSize = const Size(_width * _dpr, _height * _dpr);
    tester.view.devicePixelRatio = _dpr;
    if (!sent) {
      tester.view.viewInsets = const FakeViewPadding(bottom: _keyboard * _dpr);
    }
    addTearDown(tester.view.reset);
    // Real shadows: tests otherwise draw each one as a black outline. Put
    // back before the test ends, which checks it.
    debugDisableShadows = false;
    final prefs = await SharedPreferences.getInstance();
    final hostFile = File('${out.path}/host.png');
    final page = hostFile.existsSync()
        ? MemoryImage(hostFile.readAsBytesSync())
        : null;
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => _Host(
            page: page,
            sources: Column(
              children: [
                Expanded(child: ChatPage(roomId: _mia)),
                Expanded(
                  child: NewPrivateChat(deeplink: null, delivery: _Delivery()),
                ),
              ],
            ),
          ),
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
            builder: (context, child) => Theme(
              data: FluffyThemes.buildTheme(context, brightness),
              // The keyboard is the system's, over everything of the app.
              child: Stack(
                children: [
                  child!,
                  if (!sent)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: _Keyboard(brightness),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await settle(tester);
    if (page != null) {
      await tester.runAsync(
        () => precacheImage(page, tester.element(find.byType(_Host))),
      );
    }
    final chat = tester.state<ChatController>(
      find.byType(ChatPageWithRoom, skipOffstage: false),
    );
    final newChat = tester.state<NewPrivateChatController>(
      find.byType(NewPrivateChat, skipOffstage: false),
    );
    if (group != null) {
      await newChat.pickPerson(
        newChat.recentPeople.firstWhere((p) => p.name == group),
      );
    } else if (recipient) {
      await newChat.pickPerson(
        newChat.recentPeople.firstWhere((p) => p.name == 'Mia Chen'),
      );
    }
    // The networks answer about the people in the To field.
    await settle(tester);
    Future<void> type(String text) async {
      newChat.controller.text = text;
      unawaited(newChat.searchUsers(text));
      await settle(tester);
    }

    if (second != null) {
      await type(second.query);
      // As a tap on the suggestion: the group is made on the network
      // selected for the first person, behind a loading dialog.
      unawaited(
        newChat.pickPerson(
          newChat.suggestedPeople.firstWhere((p) => p.name == second.name),
        ),
      );
      await settle(tester);
    }
    if (typed != null) await type(typed);
    if (photo) {
      chat.addPendingAttachments([
        XFile.fromData(_photo(), name: 'ramen.png', mimeType: 'image/png'),
      ]);
    }
    final hostContext = tester.element(find.byType(_Host));
    if (sent) {
      ScaffoldMessenger.of(hostContext).showSnackBar(
        SnackBar(
          content: const Text('Sent to Mia Chen'),
          action: SnackBarAction(label: 'View', onPressed: () {}),
        ),
      );
    } else {
      showAdaptiveBottomSheet(
        context: hostContext,
        showDragHandle: true,
        builder: (_) => _ShareSheet(
          newChat: newChat,
          chat: chat,
          link: photo ? null : link,
          media: media,
          withMedia: _Matrix(media, prefs),
        ),
      );
    }
    await settle(tester);
    await settle(tester);
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(const ValueKey('shot')),
    );
    await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: _dpr);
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

  testWidgets('A: dark, Mia Chen, a link', (tester) => render(tester, 'A'));
  testWidgets(
    'B: dark, nobody yet',
    (tester) => render(tester, 'B', recipient: false),
  );
  testWidgets('C: after sending', (tester) => render(tester, 'C', sent: true));
  testWidgets(
    'D: light, as A',
    (tester) => render(tester, 'D', brightness: Brightness.light),
  );
  testWidgets('E: a photo', (tester) => render(tester, 'E', photo: true));
  testWidgets(
    'F: "ja" typed, New chat\'s suggestions',
    (tester) => render(tester, 'F', recipient: false, typed: 'ja'),
  );
  testWidgets(
    'G: Jamie Park added to Mia Chen, a new group',
    (tester) => render(tester, 'G', second: (query: 'ja', name: 'Jamie Park')),
  );
  testWidgets(
    'H: the Family group from the recent chats',
    (tester) => render(tester, 'H', group: 'Family'),
  );

  /// [names]' frames side by side in [sheet].
  void sideBySide(List<String> names, String sheet) {
    final frames = [
      for (final name in names)
        img.decodePng(File('${out.path}/$name.png').readAsBytesSync())!,
    ];
    const gap = 40;
    final image = img.Image(
      width: frames.fold(0, (w, f) => w + f.width + gap) + gap,
      height: frames.first.height + 2 * gap,
    );
    img.fill(image, color: img.ColorRgb8(18, 18, 20));
    var x = gap;
    for (final frame in frames) {
      img.compositeImage(image, frame, dstX: x, dstY: gap);
      x += frame.width + gap;
    }
    File('${out.path}/$sheet.png').writeAsBytesSync(img.encodePng(image));
  }

  test(
    'A to E side by side',
    () => sideBySide(['A', 'B', 'C', 'D', 'E'], 'sheet'),
  );
  test('F to H side by side', () => sideBySide(['F', 'G', 'H'], 'sheet2'));
}
