// SPDX-FileCopyrightText: 2019-Present Contributors to FluffyChat
//
// SPDX-License-Identifier: AGPL-3.0-or-later

// ignore_for_file: depend_on_referenced_packages

// Mockup: a taller typing bubble, and whether it should take the shape of
// the next bubble of the run or stay round. Renders, at phone width with the
// real theme, fonts, message bubbles and TypingAnimation (held on its first
// frame, three dots at rest), two messages from Sam and then Sam's typing
// dots continuing his run, to build/typing-mockup/<context>.png:
//
//   A  as built: a pill 24dp tall one-to-one, 32dp in a group, 18dp corners
//   B  as tall as a one-line message bubble, fully round (a stadium)
//   C  as tall as B, shaped as the next bubble of Sam's run (4dp on his side
//      at the top, 20dp elsewhere), the message above it shaped as the
//      middle of the run, Sam's avatar beside the dots in a group
//   D  as tall as B, every corner 20dp, like a message on its own: at a
//      one-line bubble's height that is the same shape as B
//
// The row under B and C is the hand-off: a one-line message from Sam in
// the dots' place, with the dots bubble's outline drawn over it. Only the
// typing bubble is drawn here, after TypingIndicatorRow's layout; the app
// is unchanged.
//
//   flutter test test/mockups/typing_bubble_test.dart

import 'dart:io';
import 'dart:ui' as ui;

import 'package:fluffychat/config/setting_keys.dart';
import 'package:fluffychat/config/themes.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/pages/chat/events/message.dart';
import 'package:fluffychat/widgets/avatar.dart';
import 'package:fluffychat/widgets/matrix.dart';
import 'package:fluffychat/widgets/typing_animation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:matrix/src/models/timeline_chunk.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../pages/chat_list/chat_list_fakes.dart';

const _out = 'build/typing-mockup';
const _seed = Color(0xFF1A5AD7);
const _cell = Size(412, 230);

class _Matrix extends FakeMatrix {
  _Matrix(super.fakeClient, super.prefs);

  @override
  bool get isMultiAccount => false;
}

enum _Context {
  oneToOneDark('one-to-one_dark', Brightness.dark, oneToOne: true),
  groupDark('group_dark', Brightness.dark, oneToOne: false),
  oneToOneLight('one-to-one_light', Brightness.light, oneToOne: true);

  final String file;
  final Brightness brightness;
  final bool oneToOne;

  const _Context(this.file, this.brightness, {required this.oneToOne});
}

enum _Variant { a, b, c, d }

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
  });

  setUp(() async {
    client = await setUpFakeChatList('typing bubble');
    run++;
  });

  tearDown(() => tearDownFakeChatList(client));

  /// Lets the app load its localizations and the bubbles their senders,
  /// letting [step] of fake time pass each round. The sheet passes none,
  /// so the dots keep their first frame.
  Future<void> settle(
    WidgetTester tester, {
    Duration step = Duration.zero,
  }) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(step);
    }
  }

  for (final scene in _Context.values) {
    testWidgets(scene.file, (tester) async {
      const dpr = 2.0;
      tester.view.physicalSize = const Size(4 * 412 + 5 * 24, 2000) * dpr;
      tester.view.devicePixelRatio = dpr;
      addTearDown(tester.view.reset);
      final room = scene.oneToOne
          ? addFakeChat(client, '!dm$run:x', 'Sam', partner: '@sam:x')
          : addFakeChat(client, '!grp$run:x', 'Squad Goals');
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
      Event message(String id, String body) => Event(
        content: {'msgtype': MessageTypes.Text, 'body': body},
        type: EventTypes.Message,
        eventId: id,
        senderId: '@sam:x',
        originServerTs: start.add(Duration(minutes: minute++)),
        room: room,
      );
      final first = message(r'$first', 'Are you still coming?');
      final second = message(r'$second', 'I can bring the speaker');
      final arrived = message(r'$arrived', 'On my way');
      final timeline = Timeline(
        room: room,
        chunk: TimelineChunk(events: [arrived, second, first]),
      );
      final prefs = await SharedPreferences.getInstance();

      Widget messageOf(Event event, {Event? next, Event? previous}) => Message(
        event,
        nextEvent: next,
        previousEvent: previous,
        bigEmojis: const {},
        onSelect: (_) {},
        onInfoTab: (_) {},
        scrollToEventId: (_) {},
        onSwipe: () {},
        onMention: () {},
        onEdit: () {},
        enterThread: null,
        singleSelected: false,
        hideReactionPicker: true,
        timeline: timeline,
      );

      Widget app(Widget child) => Provider<MatrixState>.value(
        value: _Matrix(client, prefs),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: Builder(
            builder: (context) => Theme(
              data: FluffyThemes.buildTheme(context, scene.brightness, _seed),
              child: child,
            ),
          ),
        ),
      );

      // The height of a one-line message bubble, measured.
      await tester.pumpWidget(
        app(
          Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: messageOf(arrived, next: second),
            ),
          ),
        ),
      );
      await settle(tester, step: const Duration(milliseconds: 100));
      final lineBubble = tester.getSize(
        find
            .descendant(
              of: find.byType(Message),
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
      final lineHeight = lineBubble.height;
      // As built: TypingIndicatorRow.
      final currentHeight = scene.oneToOne
          ? Avatar.defaultSize / 2
          : Message.senderAvatarSize;

      double heightOf(_Variant variant) =>
          variant == _Variant.a ? currentHeight : lineHeight;

      BorderRadius shapeOf(_Variant variant) => switch (variant) {
        _Variant.a => BorderRadius.circular(18),
        _Variant.b => BorderRadius.circular(lineHeight / 2),
        _Variant.c => const BorderRadius.only(
          topLeft: Radius.circular(4),
          topRight: Radius.circular(20),
          bottomLeft: Radius.circular(20),
          bottomRight: Radius.circular(20),
        ),
        _Variant.d => BorderRadius.circular(20),
      };

      // The dots inside: TypingAnimation is three 8dp dots 2dp apart, 36dp
      // wide; as built the bubble pads them 8dp a side, the taller ones as
      // a message pads its text, 16dp.
      double paddingOf(_Variant variant) => variant == _Variant.a ? 8 : 16;
      Size bubbleSizeOf(_Variant variant) =>
          Size(36 + 2 * paddingOf(variant), heightOf(variant));

      final indent = scene.oneToOne ? 0.0 : Message.senderAvatarSize + 8;

      /// The typing row as TypingIndicatorRow lays it out continuing Sam's
      /// run, with the bubble of [variant].
      var showDots = false;
      Widget typingRow(_Variant variant, ThemeData theme) {
        final bubble = Material(
          color: theme.colorScheme.surfaceContainerHigh,
          borderRadius: shapeOf(variant),
          child: Container(
            height: heightOf(variant),
            alignment: Alignment.center,
            padding: EdgeInsets.symmetric(horizontal: paddingOf(variant)),
            // The dots go in once the messages have settled (see below).
            child: showDots
                ? const TypingAnimation()
                : const SizedBox(width: 36, height: 24),
          ),
        );
        return Padding(
          padding: scene.oneToOne
              ? const EdgeInsets.fromLTRB(8, 1, 8, 1)
              : const EdgeInsets.fromLTRB(8, 1, 8, 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (!scene.oneToOne) ...[
                SizedBox.square(
                  dimension: Message.senderAvatarSize,
                  // As the last bubble of the run, the dots take Sam's
                  // avatar in C; otherwise it stays on his message.
                  child: variant == _Variant.c
                      ? const Avatar(
                          size: Message.senderAvatarSize,
                          name: 'Sam',
                        )
                      : null,
                ),
                const SizedBox(width: 8),
              ],
              bubble,
            ],
          ),
        );
      }

      Widget chat(List<Widget> rows, ThemeData theme) => SizedBox.fromSize(
        size: _cell,
        child: ColoredBox(
          color: theme.colorScheme.surface,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [...rows, const SizedBox(height: 20)],
          ),
        ),
      );

      Widget withDots(_Variant variant, ThemeData theme) => chat([
        messageOf(first, previous: second),
        messageOf(
          second,
          next: first,
          // In C the dots are the next bubble of the run.
          previous: variant == _Variant.c ? arrived : null,
        ),
        typingRow(variant, theme),
      ], theme);

      Widget handOff(_Variant variant, ThemeData theme) {
        final size = bubbleSizeOf(variant);
        return chat([
          messageOf(first, previous: second),
          messageOf(second, next: first, previous: arrived),
          Stack(
            clipBehavior: Clip.none,
            children: [
              messageOf(arrived, next: second),
              // Where the dots bubble was.
              Positioned(
                left: 8 + indent,
                top: 1,
                child: Container(
                  width: size.width,
                  height: size.height,
                  decoration: BoxDecoration(
                    borderRadius: shapeOf(variant),
                    border: Border.all(
                      color: theme.colorScheme.tertiary,
                      width: 1.5,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ], theme);
      }

      const labelStyle = TextStyle(
        fontFamily: 'GoogleSansFlex',
        color: Color(0xFFE6E1E5),
        fontSize: 15,
        height: 1.35,
      );
      String fmt(double value) =>
          value.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '');
      final labels = {
        _Variant.a:
            'A  As built: ${fmt(currentHeight)}dp tall, 18dp corners '
            '(a pill), ${fmt(bubbleSizeOf(_Variant.a).width)}dp wide',
        _Variant.b:
            'B  Round: ${fmt(lineHeight)}dp tall (a one-line message), '
            'a stadium, ${fmt(bubbleSizeOf(_Variant.b).width)}dp wide',
        _Variant.c:
            'C  Follows the run: ${fmt(lineHeight)}dp, 4dp top corner on '
            "Sam's side, 20dp elsewhere; the message above joins it",
        _Variant.d:
            'D  Lone bubble: ${fmt(lineHeight)}dp, every corner 20dp: the '
            'same as B, as 20dp is half of ${fmt(lineHeight)}dp',
      };

      final shot = GlobalKey();
      Widget sheet() => app(
        Builder(
          builder: (ctx) {
            final theme = Theme.of(ctx);
            Widget column(_Variant variant) => SizedBox(
              width: _cell.width,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    height: 64,
                    child: Text(labels[variant]!, style: labelStyle),
                  ),
                  withDots(variant, theme),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 44,
                    child: Text(switch (variant) {
                      _Variant.b || _Variant.c =>
                        'Hand-off: "On my way" arrives in the slot '
                            '(outline: the dots bubble)',
                      _ => '',
                    }, style: labelStyle),
                  ),
                  if (variant == _Variant.b || variant == _Variant.c)
                    handOff(variant, theme)
                  else
                    SizedBox.fromSize(size: _cell),
                ],
              ),
            );
            return Align(
              alignment: Alignment.topLeft,
              child: RepaintBoundary(
                key: shot,
                child: Material(
                  color: const Color(0xFF34343A),
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Typing bubble, ${scene.file.replaceAll('_', ', ')}'
                          ': Sam sent two messages and is typing. '
                          'One-line message bubble measured at '
                          '${fmt(lineBubble.height)}dp tall.',
                          style: labelStyle.copyWith(fontSize: 18),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (final variant in _Variant.values) ...[
                              column(variant),
                              if (variant != _Variant.d)
                                const SizedBox(width: 24),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      );
      // The bubbles join and round as their animations run, so time passes
      // first; then the dots come in, on their first frame, with no more
      // time passing.
      await tester.pumpWidget(sheet());
      await settle(tester, step: const Duration(milliseconds: 100));
      showDots = true;
      await tester.pumpWidget(sheet());
      await settle(tester);

      final boundary =
          shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: dpr);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        File('$_out/${scene.file}.png')
          ..createSync(recursive: true)
          ..writeAsBytesSync(bytes!.buffer.asUint8List());
      });
      // ignore: avoid_print
      print(
        '${scene.file}: one-line bubble ${lineBubble.width} x '
        '${lineBubble.height}; A ${bubbleSizeOf(_Variant.a)}; '
        'B/C/D ${bubbleSizeOf(_Variant.b)}',
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });
  }
}
