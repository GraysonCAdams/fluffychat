// SPDX-FileCopyrightText: 2019-Present Contributors to FluffyChat
//
// SPDX-License-Identifier: AGPL-3.0-or-later

// ignore_for_file: depend_on_referenced_packages

// Mockup: how much room a big emoji keeps around it now that it has no
// bubble. Renders a group chat through the real chat page on an Android
// phone (412 by 915 at 200%), light and dark: Sam's text and his 😱, the
// user's "Unreal" and 🔥 with Sam's ❤️ on it, and Sam's 🙌🙌. VARIANT picks
// the big emoji's padding:
//
//   E  as built: the bubble's text padding, 16dp a side and 8dp above and
//      below
//   F  no padding at the sides, the glyph's drawn edge flush with the edge
//      the bubbles keep (Sam's left, the user's right), 8dp above and below
//   G  F with 4dp above and below
//
// The reaction and the read mark stay where the chat page puts them. F and
// G need test/mockups/big_emoji_padding.patch applied to the app (git
// apply), which reads VARIANT and BEARING, the emoji font's side bearing at
// this size that F and G take off each side; this test measures it under E
// and prints it. Without the patch every variant renders as E.
//
// Each run writes build/typing-mockup/emoji-padding/<variant>_<theme>.png
// and prints the insets it measured; the G run puts E, F and G side by side
// in sheet_<theme>.png when all three are there.
//
//   flutter test test/mockups/big_emoji_padding_test.dart --dart-define=VARIANT=E
//   git apply test/mockups/big_emoji_padding.patch
//   flutter test test/mockups/big_emoji_padding_test.dart --dart-define=VARIANT=F --dart-define=BEARING=<measured>
//   flutter test test/mockups/big_emoji_padding_test.dart --dart-define=VARIANT=G --dart-define=BEARING=<measured>
//   git apply -R test/mockups/big_emoji_padding.patch

import 'dart:io';
import 'dart:ui' as ui;

import 'package:fluffychat/config/setting_keys.dart';
import 'package:fluffychat/config/themes.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/pages/chat/chat.dart';
import 'package:fluffychat/utils/android_spell_check.dart';
import 'package:fluffychat/utils/platform_infos.dart';
import 'package:fluffychat/widgets/matrix.dart';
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

const _out = 'build/typing-mockup/emoji-padding';
const _variant = String.fromEnvironment('VARIANT', defaultValue: 'E');
const _seed = Color(0xFF1A5AD7);
const _shortcuts = MethodChannel('im.fluffychat.flutter_shortcuts_new');

/// What each variant is, for the sheet.
const _labels = {
  'E': 'E  as built: 16dp at the sides, 8dp above and below',
  'F': 'F  no side padding, glyph flush, 8dp above and below',
  'G': 'G  no side padding, glyph flush, 4dp above and below',
};

/// The host's colour emoji font, if it has one this test knows.
final File? _emojiFont = [
  File(r'C:\Windows\Fonts\seguiemj.ttf'),
  File('/System/Library/Fonts/Apple Color Emoji.ttc'),
  File('/usr/share/fonts/truetype/noto/NotoColorEmoji.ttf'),
].where((file) => file.existsSync()).firstOrNull;

class _Matrix extends FakeMatrix {
  _Matrix(super.fakeClient, super.prefs);

  @override
  bool get isMultiAccount => false;
}

void main() {
  late FakeChatListClient client;
  var run = 0;

  setUpAll(() async {
    final loader = FontLoader('GoogleSansFlex');
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      final file = File(
        'assets/fonts/google_sans_flex/GoogleSansFlex-$weight.ttf',
      );
      loader.addFont(
        Future.value(ByteData.sublistView(file.readAsBytesSync())),
      );
    }
    await loader.load();
    final icons = File(
      '${File(Platform.resolvedExecutable).parent.parent.parent.path}'
      '/material_fonts/MaterialIcons-Regular.otf',
    );
    await (FontLoader(
          'MaterialIcons',
        )..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync()))))
        .load();
    final emoji = _emojiFont;
    if (emoji != null) {
      await (FontLoader('HostEmoji')..addFont(
            Future.value(ByteData.sublistView(emoji.readAsBytesSync())),
          ))
          .load();
    }
  });

  setUp(() async {
    client = await setUpFakeChatList('big emoji padding');
    run++;
    await AppSettings.sendTypingNotifications.setItem(false);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      ..setMockMessageHandler(
        'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle',
        (_) async =>
            const StandardMessageCodec().encodeMessage(<Object?>[null]),
      )
      ..setMockMethodCallHandler(
        const MethodChannel(AndroidSpellCheckService.channelName),
        (_) async => const <Object?>[],
      )
      ..setMockMethodCallHandler(_shortcuts, (_) async => null);
  });

  tearDown(() async {
    PlatformInfos.debugOperatingSystem = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      ..setMockMethodCallHandler(
        const MethodChannel(AndroidSpellCheckService.channelName),
        null,
      )
      ..setMockMethodCallHandler(_shortcuts, null);
    await AppSettings.sendTypingNotifications.setItem(true);
    tearDownFakeChatList(client);
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  for (final brightness in Brightness.values) {
    testWidgets('$_variant ${brightness.name}', skip: _emojiFont == null, (
      tester,
    ) async {
      const size = Size(412, 915);
      const dpr = 2.0;
      tester.view.physicalSize = size * dpr;
      tester.view.devicePixelRatio = dpr;
      addTearDown(tester.view.reset);
      PlatformInfos.debugOperatingSystem = 'android';
      final room = addFakeChat(client, '!grp$run:x', 'Squad Goals');
      for (final (user, name) in [('@sam:x', 'Sam'), ('@me:x', 'Me')]) {
        room.setState(
          StrippedStateEvent(
            type: EventTypes.RoomMember,
            content: {'membership': 'join', 'displayname': name},
            senderId: user,
            stateKey: user,
          ),
        );
      }
      final start = DateTime(2026, 12, 2, 19, 30);
      var minute = 0;
      Event message(String id, String body, {bool own = false}) => Event(
        content: {'msgtype': MessageTypes.Text, 'body': body},
        type: EventTypes.Message,
        eventId: id,
        senderId: own ? '@me:x' : '@sam:x',
        originServerTs: start.add(Duration(minutes: minute++)),
        room: room,
      );
      final fire = message(r'$fire', '🔥', own: true);
      room.timelineEvents = [
        message(r'$score', 'Did you see the final score?'),
        message(r'$shocked', '😱'),
        message(r'$unreal', 'Unreal', own: true),
        fire,
        Event(
          type: EventTypes.Reaction,
          content: {
            'm.relates_to': {
              'rel_type': RelationshipTypes.reaction,
              'event_id': fire.eventId,
              'key': '❤️',
            },
          },
          senderId: '@sam:x',
          eventId: r'$react',
          originServerTs: fire.originServerTs,
          room: room,
        ),
        message(r'$both', '🙌🙌'),
      ];
      room.lastEvent = room.timelineEvents!.last;
      final prefs = await SharedPreferences.getInstance();
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => ChatPage(roomId: room.id),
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
                final theme = FluffyThemes.buildTheme(
                  context,
                  brightness,
                  _seed,
                );
                return Theme(
                  data: theme.copyWith(
                    textTheme: theme.textTheme.apply(
                      fontFamilyFallback: const ['HostEmoji'],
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

      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(const ValueKey('shot')),
      );
      final name = '${_variant}_${brightness.name}';
      final shot = (await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: dpr);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        return bytes!.buffer.asUint8List();
      }))!;
      File('$_out/$name.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(shot);
      final pixels = img.decodePng(shot)!;

      /// The box of the bubble holding [text].
      Rect bubbleOf(String text) => tester.getRect(
        find
            .ancestor(
              of: find.text(text, findRichText: true),
              matching: find.byWidgetPredicate(
                (w) =>
                    w is Container &&
                    w.decoration is BoxDecoration &&
                    (w.decoration! as BoxDecoration).borderRadius
                        is BorderRadius &&
                    w.clipBehavior == Clip.antiAlias,
              ),
            )
            .first,
      );

      /// The drawn edges of the emoji [text], in logical pixels: the
      /// pixels over its text box, from [minX] on, that differ from the
      /// chat's background. The text box is as tall as the line, so the
      /// read mark and the reaction under the bubble stay out of it.
      Rect inkOf(String text, {double minX = 0}) {
        final box = tester.getRect(find.text(text, findRichText: true));
        final background = pixels.getPixel(2, (box.center.dy * dpr).round());
        var left = double.infinity, right = -1.0;
        var top = double.infinity, bottom = -1.0;
        final y0 = (box.top * dpr).round();
        final y1 = (box.bottom * dpr).round();
        for (var y = y0; y < y1; y++) {
          for (var x = 0; x < pixels.width; x++) {
            final p = pixels.getPixel(x, y);
            final d = [
              (p.r - background.r).abs(),
              (p.g - background.g).abs(),
              (p.b - background.b).abs(),
            ].reduce((a, b) => a > b ? a : b);
            if (d < 40) continue;
            // Only the emoji's own column of the row.
            if (x / dpr < minX ||
                x / dpr < box.left - 12 ||
                x / dpr > box.right + 12) {
              continue;
            }
            if (x < left) left = x.toDouble();
            if (x > right) right = x.toDouble();
            if (y < top) top = y.toDouble();
            if (y > bottom) bottom = y.toDouble();
          }
        }
        return Rect.fromLTRB(
          left / dpr,
          top / dpr,
          (right + 1) / dpr,
          (bottom + 1) / dpr,
        );
      }

      String fmt(double v) => v.toStringAsFixed(1);
      final samColumn = bubbleOf('Did you see the final score?').left;
      final ownColumn = bubbleOf('Unreal').right;
      // Sam's avatar sits 8dp left of his bubbles.
      final shocked = inkOf('😱', minX: samColumn - 6);
      final fireInk = inkOf('🔥');
      final shockedBox = tester.getRect(find.text('😱', findRichText: true));
      final fireBox = tester.getRect(find.text('🔥', findRichText: true));
      final shockedBubble = bubbleOf('😱');
      final fireBubble = bubbleOf('🔥');
      // ignore: avoid_print
      print(
        '$name: '
        "😱 ink ${fmt(shocked.left - samColumn)}dp in from Sam's bubble "
        'edge (text box ${fmt(shockedBox.left - samColumn)}dp, side '
        'bearing left ${fmt(shocked.left - shockedBox.left)} right '
        '${fmt(shockedBox.right - shocked.right)}, ink '
        '${fmt(shocked.width)} of ${fmt(shockedBox.width)} wide); '
        "🔥 ink ${fmt(ownColumn - fireInk.right)}dp in from the user's "
        'bubble edge (text box ${fmt(ownColumn - fireBox.right)}dp, side '
        'bearing left ${fmt(fireInk.left - fireBox.left)} right '
        '${fmt(fireBox.right - fireInk.right)}); bubble boxes 😱 '
        '${fmt(shockedBubble.width)} x ${fmt(shockedBubble.height)}, 🔥 '
        '${fmt(fireBubble.width)} x ${fmt(fireBubble.height)}; ink top '
        '${fmt(shocked.top - shockedBubble.top)} below its box, bottom '
        '${fmt(shockedBubble.bottom - shocked.bottom)} above it (😱)',
      );

      if (_variant == 'G') {
        final shots = [
          for (final variant in ['E', 'F', 'G'])
            File('$_out/${variant}_${brightness.name}.png'),
        ];
        if (shots.every((file) => file.existsSync())) {
          const gap = 40;
          const label = 60;
          final images = [
            for (final file in shots) img.decodePng(file.readAsBytesSync())!,
          ];
          final sheet = img.Image(
            width: images.fold(gap, (w, i) => w + i.width + gap),
            height: images.first.height + label + 2 * gap,
          );
          img.fill(sheet, color: img.ColorRgb8(52, 52, 58));
          var x = gap;
          for (final (i, image) in images.indexed) {
            img.drawString(
              sheet,
              _labels[['E', 'F', 'G'][i]]!,
              font: img.arial24,
              x: x,
              y: gap,
              color: img.ColorRgb8(230, 225, 229),
            );
            img.compositeImage(sheet, image, dstX: x, dstY: gap + label);
            x += image.width + gap;
          }
          File(
            '$_out/sheet_${brightness.name}.png',
          ).writeAsBytesSync(img.encodePng(sheet));
        }
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 11));
    });
  }
}
