// SPDX-FileCopyrightText: 2019-Present Contributors to FluffyChat
//
// SPDX-License-Identifier: AGPL-3.0-or-later

// ignore_for_file: depend_on_referenced_packages

// Renders the chat and message menus on the real chat list and chat page,
// dark theme, as they are and as proposed, to PNG files under OUT
// (build/desktop_menus by default):
//
//   flutter test test/mockups/desktop_menus_test.dart [--dart-define=OUT=<dir>]
//
// On a 1440x900 Windows window, the right-click menu of a chat row and of a
// message; on a 412x915 phone, the overflow menus that a long press on a
// chat and on a message lead to. Each is captured as the app opens it
// ("current"), then its entries are read back from that open menu and shown
// again at the same place through showMenu with the proposed rows:
// "proposed", a 44 dp row on the desktop with a 20 dp leading icon, 48 dp
// with a 24 dp icon on the phone, and on the desktop also "dense", a 40 dp
// row with the 20 dp icon. Every row gets a leading icon in
// onSurfaceVariant; a row with none takes its icon from chatMenuEntries, the
// icons the peek and the selection bar use. Destructive rows take the error
// colour. The reaction row and dividers are shown as they are. The open
// menus' measurements are printed. The last test lays the captures out as
// before-*.png, after-*.png and sheet.png.

import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:fluffychat/config/themes.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/pages/chat/chat.dart';
import 'package:fluffychat/pages/chat_list/chat_list.dart';
import 'package:fluffychat/pages/chat_list/chat_list_selection.dart';
import 'package:fluffychat/widgets/layouts/two_column_layout.dart';
import 'package:fluffychat/widgets/matrix.dart';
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

const _out = String.fromEnvironment('OUT', defaultValue: 'build/desktop_menus');
const _pixelRatio = 2.0;

/// A row of a proposed menu: its height and leading icon size.
typedef _Rows = ({double height, double icon});

const _desktopRows = (height: 44.0, icon: 20.0);
const _denseRows = (height: 40.0, icon: 20.0);
const _phoneRows = (height: 48.0, icon: 24.0);

class _Matrix extends FakeMatrix {
  _Matrix(super.fakeClient, super.prefs);

  @override
  bool get isMultiAccount => false;
}

/// One entry of an open menu, as the app shows it.
class _Entry {
  /// Shown again unchanged: a divider, or the message menu's reaction row.
  final PopupMenuEntry<Object?>? asIs;
  final String label;
  final IconData? icon;
  final bool destructive;

  const _Entry.asIs(PopupMenuEntry<Object?> this.asIs)
    : label = '',
      icon = null,
      destructive = false;

  const _Entry(this.label, this.icon, {required this.destructive})
    : asIs = null;
}

/// The PopupMenuButton around [inside]: the box its menu opens under.
Finder _menuButton(Finder inside) => find
    .ancestor(
      of: inside,
      matching: find.byWidgetPredicate((w) => w is PopupMenuButton),
    )
    .first;

Finder _menuEntries() => find.byWidgetPredicate((w) => w is PopupMenuEntry);

Finder _menuPanel() => find.byWidgetPredicate(
  (w) => w.runtimeType.toString().startsWith('_PopupMenu<'),
);

/// The entries of the open menu, top to bottom.
List<_Entry> _readMenu(WidgetTester tester) => [
  for (final element in _menuEntries().evaluate()) _entryOf(tester, element),
];

_Entry _entryOf(WidgetTester tester, Element element) {
  final widget = element.widget as PopupMenuEntry<Object?>;
  Finder within(Finder matching) => find.descendant(
    of: find.byElementPredicate((e) => identical(e, element)),
    matching: matching,
  );
  if (widget is! PopupMenuItem ||
      within(find.byType(IconButton)).evaluate().isNotEmpty) {
    return _Entry.asIs(widget);
  }
  final text = tester.widget<Text>(within(find.byType(Text)).first);
  final icons = within(find.byType(Icon)).evaluate();
  final icon = icons.isEmpty ? null : icons.first.widget as Icon;
  return _Entry(
    text.data!,
    icon?.icon,
    destructive: text.style?.color != null || icon?.color != null,
  );
}

/// Prints the open menu's measurements, in logical pixels.
void _measure(WidgetTester tester, String name) {
  final panel = tester.getRect(_menuPanel());
  final rows = <String>[];
  var trailing = double.infinity;
  double? leading;
  for (final element in _menuEntries().evaluate()) {
    final rect = tester.getRect(find.byElementPredicate((e) => e == element));
    final widget = element.widget;
    final inside = find.descendant(
      of: find.byElementPredicate((e) => identical(e, element)),
      matching: find.byType(Text),
    );
    final hasIcon = find
        .descendant(
          of: find.byElementPredicate((e) => identical(e, element)),
          matching: find.byType(Icon),
        )
        .evaluate()
        .isNotEmpty;
    if (widget is PopupMenuItem &&
        widget.enabled &&
        inside.evaluate().isNotEmpty) {
      final text = tester.getRect(inside.first);
      final first = find
          .descendant(
            of: find.byElementPredicate((e) => identical(e, element)),
            matching: find.byWidgetPredicate((w) => w is Icon || w is Text),
          )
          .first;
      leading ??= tester.getRect(first).left - panel.left;
      trailing = math.min(trailing, panel.right - text.right);
      rows.add(
        '${rect.height.toStringAsFixed(0)}'
        '${hasIcon ? '+icon' : ''} "${tester.widget<Text>(inside.first).data}"',
      );
    } else {
      rows.add(
        '${rect.height.toStringAsFixed(0)} '
        '(${widget is PopupMenuDivider ? 'divider' : 'reactions'})',
      );
    }
  }
  final firstTop = tester.getRect(_menuEntries().first).top;
  final lastBottom = tester.getRect(_menuEntries().last).bottom;
  debugPrint(
    'MENU $name: panel ${panel.width.toStringAsFixed(0)}x'
    '${panel.height.toStringAsFixed(0)}, padding top '
    '${(firstTop - panel.top).toStringAsFixed(0)} bottom '
    '${(panel.bottom - lastBottom).toStringAsFixed(0)}, content inset '
    '${leading?.toStringAsFixed(0)}, least space after a label '
    '${trailing.toStringAsFixed(0)}; rows: ${rows.join(', ')}',
  );
}

/// The proposed row for [entry]: a leading icon in onSurfaceVariant, or the
/// error colour with its label when destructive, then the label.
PopupMenuItem<Object?> _proposedItem(
  BuildContext context,
  _Entry entry,
  IconData icon,
  _Rows rows,
) {
  final colors = Theme.of(context).colorScheme;
  final color = entry.destructive ? colors.error : null;
  return PopupMenuItem<Object?>(
    value: entry.label,
    height: rows.height,
    padding: const EdgeInsets.symmetric(horizontal: 12),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: rows.icon, color: color ?? colors.onSurfaceVariant),
        const SizedBox(width: 12),
        Text(
          entry.label,
          style: color == null ? null : TextStyle(color: color),
        ),
      ],
    ),
  );
}

/// Shows [entries] again at [position] from [context] with [rows], taking
/// the icon of a row that has none from [icons].
void _showProposed(
  BuildContext context,
  RelativeRect position,
  List<_Entry> entries,
  _Rows rows, {
  Map<String, IconData> icons = const {},
  bool useRootNavigator = false,
}) {
  showMenu<Object?>(
    context: context,
    useRootNavigator: useRootNavigator,
    position: position,
    items: [
      for (final entry in entries)
        entry.asIs ??
            _proposedItem(
              context,
              entry,
              entry.icon ??
                  icons[entry.label] ??
                  (throw StateError('no icon for "${entry.label}"')),
              rows,
            ),
    ],
  );
}

/// The icons of [room]'s chat menu, by label.
Map<String, IconData> _chatIcons(ChatListController controller, Room room) => {
  for (final entry in chatMenuEntries(controller, room))
    entry.label: entry.icon,
};

void main() {
  late FakeChatListClient client;
  late FakeChatListRoom parla;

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
    // The reaction row needs a colour emoji font; Windows ships one.
    final emoji = File(r'C:\Windows\Fonts\seguiemj.ttf');
    if (emoji.existsSync()) {
      await (FontLoader('SegoeEmoji')..addFont(
            Future.value(ByteData.sublistView(emoji.readAsBytesSync())),
          ))
          .load();
    }
  });

  setUp(() async {
    client = await setUpFakeChatList('desktop menus');
    final chats = [
      ('!squad:x', 'Squad Goals', null, 'Harrison: Yeah you have to come'),
      ('!parla:x', 'Parla Hoelter', '@parla:x', 'Already in the car'),
      ('!harrison:x', 'Harrison Young', '@harrison:x', 'See you Saturday'),
      ('!gray:x', 'Gray Adams', '@gray:x', 'Video 0:47'),
      ('!book:x', 'Book Club', null, 'Maya: Chapter 9 by Thursday?'),
      ('!mom:x', 'Mom', '@mom:x', 'Call me when you land'),
    ];
    for (final (i, (id, name, partner, last)) in chats.indexed) {
      addFakeChat(
        client,
        id,
        name,
        partner: partner,
        lastMessageTime: DateTime(2026, 1, 6 - i),
      ).setMessages([last], partner: partner ?? '@someone:x');
    }
    parla = client.getRoomById('!parla:x')! as FakeChatListRoom;
    parla.setMessages([
      'Are we still on for tonight?',
      'Yes! 7 at the usual place',
      'Can you bring the board games?',
      'Already in the car',
    ], partner: '@parla:x');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler(
          'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle',
          (_) async =>
              const StandardMessageCodec().encodeMessage(<Object?>[null]),
        );
  });

  tearDown(() => tearDownFakeChatList(client));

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
    WidgetTester tester,
    Size size, {
    required bool twoPane,
  }) async {
    tester.view.physicalSize = size * _pixelRatio;
    tester.view.devicePixelRatio = _pixelRatio;
    addTearDown(tester.view.reset);
    final prefs = await SharedPreferences.getInstance();
    final router = GoRouter(
      initialLocation: '/rooms',
      routes: [
        GoRoute(
          path: '/rooms',
          builder: (_, _) => twoPane
              ? TwoColumnLayout(
                  mainView: ChatList(
                    activeChat: parla.id,
                    displayNavigationRail: true,
                  ),
                  sideView: ChatPage(roomId: parla.id),
                )
              : const ChatList(activeChat: null),
          routes: [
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

  /// Saves [crop] of the window to `<_out>/<name>.png`.
  Future<void> shot(WidgetTester tester, Rect crop, String name) async {
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(const ValueKey('shot')),
    );
    await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: _pixelRatio);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      final full = img.decodePng(bytes!.buffer.asUint8List())!;
      final px = Rect.fromLTRB(
        (crop.left * _pixelRatio).clamp(0, full.width).toDouble(),
        (crop.top * _pixelRatio).clamp(0, full.height).toDouble(),
        (crop.right * _pixelRatio).clamp(0, full.width).toDouble(),
        (crop.bottom * _pixelRatio).clamp(0, full.height).toDouble(),
      );
      File('$_out/$name.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(
          img.encodePng(
            img.copyCrop(
              full,
              x: px.left.round(),
              y: px.top.round(),
              width: px.width.round(),
              height: px.height.round(),
            ),
          ),
        );
    });
  }

  Future<void> closeMenu(WidgetTester tester) async {
    Navigator.of(tester.element(_menuEntries().first)).pop();
    await settle(tester);
    expect(_menuEntries(), findsNothing);
  }

  testWidgets(
    'desktop: right-click menus of a chat and a message',
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
    (tester) async {
      const window = Size(1440, 900);
      await pumpApp(tester, window, twoPane: true);
      final list = tester.state<ChatListController>(find.byType(ChatList));
      final chat = tester.state<ChatController>(find.byType(ChatPageWithRoom));

      // The chat row's menu.
      final harrison = client.getRoomById('!harrison:x')!;
      final row = tester.getRect(
        find
            .ancestor(
              of: find.text('Harrison Young'),
              matching: find.byType(InkWell),
            )
            .first,
      );
      final rowClick = tester.getCenter(find.text('Harrison Young'));
      await tester.tapAt(
        rowClick,
        buttons: kSecondaryButton,
        kind: PointerDeviceKind.mouse,
      );
      await settle(tester);
      _measure(tester, 'desktop chat, current');
      final chatEntries = _readMenu(tester);
      // With the selected row above, for context.
      final chatCrop = tester
          .getRect(_menuPanel())
          .expandToInclude(row.shift(const Offset(0, -72)))
          .inflate(32);
      await shot(tester, chatCrop, 'desktop_chat_current');
      await closeMenu(tester);
      final chatAt = RelativeRect.fromRect(
        rowClick & Size.zero,
        Offset.zero & window,
      );
      for (final (name, rows) in [
        ('proposed', _desktopRows),
        ('dense', _denseRows),
      ]) {
        _showProposed(
          list.context,
          chatAt,
          chatEntries,
          rows,
          icons: _chatIcons(list, harrison),
        );
        await settle(tester);
        _measure(tester, 'desktop chat, $name');
        await shot(tester, chatCrop, 'desktop_chat_$name');
        await closeMenu(tester);
      }

      // The message's menu.
      const body = 'Can you bring the board games?';
      final event = chat.timeline!.events.firstWhere((e) => e.body == body);
      final bubble = tester.getRect(find.text(body));
      final messageClick = tester.getCenter(find.text(body));
      await tester.tapAt(
        messageClick,
        buttons: kSecondaryButton,
        kind: PointerDeviceKind.mouse,
      );
      await settle(tester);
      // The reaction row overflows by a few pixels in the test font.
      tester.takeException();
      _measure(tester, 'desktop message, current');
      final messageEntries = _readMenu(tester);
      final messageCrop = tester
          .getRect(_menuPanel())
          .expandToInclude(bubble)
          .inflate(32);
      await shot(tester, messageCrop, 'desktop_message_current');
      await closeMenu(tester);
      final messageAt = RelativeRect.fromRect(
        messageClick & Size.zero,
        Offset.zero & window,
      );
      for (final (name, rows) in [
        ('proposed', _desktopRows),
        ('dense', _denseRows),
      ]) {
        // As the menu itself does while open.
        chat.selectOnly(event);
        chat.setMessageMenuOpen(true);
        _showProposed(
          chat.context,
          messageAt,
          messageEntries,
          rows,
          useRootNavigator: true,
        );
        await settle(tester);
        tester.takeException();
        _measure(tester, 'desktop message, $name');
        await shot(tester, messageCrop, 'desktop_message_$name');
        await closeMenu(tester);
        chat.setMessageMenuOpen(false);
        chat.clearSelectedEvents();
      }
      await finishFakeChatList(tester, client);
    },
  );

  testWidgets('phone: overflow menus of a chat and a message', (tester) async {
    const window = Size(412, 915);
    final router = await pumpApp(tester, window, twoPane: false);
    final list = tester.state<ChatListController>(find.byType(ChatList));
    final l10n = L10n.of(list.context);

    // A long press selects the chat; its other actions are in the overflow.
    final harrison = client.getRoomById('!harrison:x')!;
    await tester.longPress(chatRowAvatar('Harrison Young'));
    await settle(tester);
    final more = _menuButton(find.byTooltip(l10n.more));
    final moreRect = tester.getRect(more);
    await tester.tap(more);
    await settle(tester);
    _measure(tester, 'phone chat overflow, current');
    final chatEntries = _readMenu(tester);
    final chatCrop = Rect.fromLTRB(
      0,
      0,
      window.width,
      tester.getRect(_menuPanel()).bottom + 96,
    );
    await shot(tester, chatCrop, 'phone_chat_current');
    await closeMenu(tester);
    // Under the button less half its padding, as a PopupMenuButton places
    // its menu under the theme's PopupMenuPosition.under.
    final belowMore = RelativeRect.fromRect(
      moreRect.shift(Offset(0, moreRect.height - 8)),
      Offset.zero & window,
    );
    _showProposed(
      tester.element(more),
      belowMore,
      chatEntries,
      _phoneRows,
      icons: _chatIcons(list, harrison),
    );
    await settle(tester);
    _measure(tester, 'phone chat overflow, proposed');
    await shot(tester, chatCrop, 'phone_chat_proposed');
    await closeMenu(tester);
    list.clearSelection();
    await settle(tester);

    // A long press selects the message; its other actions are in the
    // overflow of the app bar.
    router.push('/rooms/${parla.id}');
    await settle(tester);
    const body = 'Can you bring the board games?';
    await tester.longPress(find.text(body));
    await settle(tester);
    final showMenu = _menuButton(
      find.byTooltip(
        MaterialLocalizations.of(
          tester.element(find.text(body)),
        ).showMenuTooltip,
      ),
    );
    final showMenuRect = tester.getRect(showMenu);
    await tester.tap(showMenu);
    await settle(tester);
    _measure(tester, 'phone message overflow, current');
    final messageEntries = _readMenu(tester);
    final messageCrop = Rect.fromLTRB(
      0,
      0,
      window.width,
      tester.getRect(_menuPanel()).bottom + 96,
    );
    await shot(tester, messageCrop, 'phone_message_current');
    await closeMenu(tester);
    _showProposed(
      tester.element(showMenu),
      RelativeRect.fromRect(
        showMenuRect.shift(Offset(0, showMenuRect.height - 8)),
        Offset.zero & window,
      ),
      messageEntries,
      _phoneRows,
      useRootNavigator: true,
    );
    await settle(tester);
    _measure(tester, 'phone message overflow, proposed');
    await shot(tester, messageCrop, 'phone_message_proposed');
    await closeMenu(tester);
    await finishFakeChatList(tester, client);
  });

  test('sheets', () {
    img.Image load(String name) =>
        img.decodePng(File('$_out/$name.png').readAsBytesSync())!;
    final background = img.ColorRgb8(24, 24, 28);
    final ink = img.ColorRgb8(235, 235, 240);
    const gap = 32;

    /// [panels] side by side, each under its caption, on one background.
    img.Image row(List<(String, img.Image)> panels, {String? title}) {
      const caption = 40;
      final top = title == null ? 0 : 56;
      final width = panels.fold(
        gap,
        (sum, panel) => sum + panel.$2.width + gap,
      );
      final height =
          top + caption + panels.map((p) => p.$2.height).reduce(math.max) + gap;
      final sheet = img.Image(width: width, height: height);
      img.fill(sheet, color: background);
      if (title != null) {
        img.drawString(
          sheet,
          title,
          font: img.arial48,
          x: gap,
          y: 4,
          color: ink,
        );
      }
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

    img.Image column(List<img.Image> rows) {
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
      return sheet;
    }

    void save(String name, img.Image image) =>
        File('$_out/$name.png').writeAsBytesSync(img.encodePng(image));

    const desktopNow = 'Current: 48 dp rows';
    const desktopNew = 'Proposed: 44 dp rows, 20 dp icons';
    const desktopDense = 'Denser option: 40 dp rows';
    const phoneNow = 'Current: 48 dp rows';
    const phoneNew = 'Proposed: 48 dp rows, icons on every row';
    for (final (file, state, label) in [
      ('before-desktop', 'current', desktopNow),
      ('after-desktop', 'proposed', desktopNew),
      ('after-desktop-40', 'dense', desktopDense),
    ]) {
      save(
        file,
        row([
          ('Chat, right-click. $label', load('desktop_chat_$state')),
          ('Message, right-click. $label', load('desktop_message_$state')),
        ]),
      );
    }
    for (final (file, state, label) in [
      ('before-phone', 'current', phoneNow),
      ('after-phone', 'proposed', phoneNew),
    ]) {
      save(
        file,
        row([
          ('Chat, long press then More. $label', load('phone_chat_$state')),
          (
            'Message, long press then menu. $label',
            load('phone_message_$state'),
          ),
        ]),
      );
    }
    save(
      'sheet',
      column([
        row(title: 'Desktop (Windows, mouse): chat row right-click', [
          (desktopNow, load('desktop_chat_current')),
          (desktopNew, load('desktop_chat_proposed')),
          (desktopDense, load('desktop_chat_dense')),
        ]),
        row(title: 'Desktop (Windows, mouse): message right-click', [
          (desktopNow, load('desktop_message_current')),
          (desktopNew, load('desktop_message_proposed')),
          (desktopDense, load('desktop_message_dense')),
        ]),
        row(title: 'Phone (touch): chat long press, then More', [
          (phoneNow, load('phone_chat_current')),
          (phoneNew, load('phone_chat_proposed')),
        ]),
        row(title: 'Phone (touch): message long press, then the menu', [
          (phoneNow, load('phone_message_current')),
          (phoneNew, load('phone_message_proposed')),
        ]),
      ]),
    );
  });
}
