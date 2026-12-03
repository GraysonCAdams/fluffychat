// SPDX-FileCopyrightText: 2019-Present Contributors to FluffyChat
//
// SPDX-License-Identifier: AGPL-3.0-or-later

// ignore_for_file: depend_on_referenced_packages

// Mockups of the Windows title bar's search in a narrow window, drawn over
// the real chat list, account button, window buttons and theme. Nothing
// here is in lib/: the proposed title bar is built in this file from the
// real bar's measurements (WindowsChrome, TitleBarSearchField).
//
//   today_*          the real WindowsChrome, for comparison
//   a_*              A, expand to fill: the round search button grows into
//                    a field across the bar, as the phone's header does,
//                    but its search icon turns into the close button rather
//                    than the account button: beside the window's own close
//                    button a second one would read as closing the window
//   b_*              B, slide down: a full width field slides down from
//                    under the bar into the top of the chat list
//   resize_today_*   the real bar from 1180 wide down to 380: 520 snaps
//                    to 360 below 1180, the pill then narrows with the
//                    window and cuts its hint off, and below about 408 it
//                    is gone
//   resize_proposed_* the proposed bar: the pill narrows with the window
//                    from 900 down, its hints fading out before they would
//                    be cut, until it is the round button
//
// Written to build/title_bar_search/.
//
//   flutter test test/mockups/title_bar_search_motion_test.dart

import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'dart:ui' show lerpDouble;

import 'package:fluffychat/config/routes.dart';
import 'package:fluffychat/config/themes.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/pages/chat_list/chat_filter_menu.dart';
import 'package:fluffychat/pages/chat_list/chat_list.dart';
import 'package:fluffychat/pages/chat_list/title_bar_search.dart';
import 'package:fluffychat/utils/platform_infos.dart';
import 'package:fluffychat/utils/windows_shell_ffi.dart';
import 'package:fluffychat/widgets/matrix.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../pages/chat_list/chat_list_fakes.dart';

const _out = 'build/title_bar_search';
const _seed = Color(0xFF1A5AD7);
const _dpr = 2.0;

/// The narrow window the states are drawn in, as wide as the one in
/// Grayson's screenshot, where today's pill is 44 wide.
const _narrow = Size(424, 560);

/// Below this the pill has no room for its hint and is a button: A opens
/// the field from it.
const _buttonWidth = 96.0;

const _bar = WindowsChrome.height;

/// From the window's right edge to the account button's left edge.
const _accountLeftInset = WindowsChrome.avatarInset + WindowsChrome.avatarSize;

/// Proposed width of the pill in a window [w] wide: 520 while it fits,
/// then narrowing with the window, never under the round button's 32.
double _pillWidth(double w) =>
    (w - 2 * (_accountLeftInset + 16)).clamp(TitleBarSearchField.height, 520);

/// Proposed right edge of the pill: centred in the window, but always 16
/// clear of the account button.
double _pillRight(double w) =>
    math.min((w + _pillWidth(w)) / 2, w - _accountLeftInset - 16);

/// How far into the open motion each part moves, as on the phone.
const _titleOut = Interval(0, 0.3, curve: Easing.standard);
const _fillIn = Interval(0, 0.1);
const _contentIn = Interval(0.15, 0.5);
const _iconOut = Interval(0.3, 0.65, curve: Easing.standard);
const _closeIn = Interval(0.5, 1, curve: Easing.standard);

/// Height of B's field, as the phone's search header.
const _slideHeight = 56.0;

enum _Bar { current, a, b }

class _Client extends FakeChatListClient {
  _Client(super.clientName, {required super.database});

  @override
  bool isLogged() => true;
}

class _Matrix extends FakeMatrix {
  _Matrix(super.fakeClient, super.prefs);

  @override
  bool get isMultiAccount => false;

  @override
  Matrix get widget => Matrix(clients: [fakeClient], store: prefs);
}

/// The proposed pill at rest, [width] wide: the search icon, the hint and,
/// while there is room, the Ctrl+K hint. The hints fade out before the
/// pill gets too narrow for them, so nothing is ever cut off, and as the
/// hint goes the icon moves to the pill's middle: under [_buttonWidth] the
/// pill is a button, round at 32.
class _RestPill extends StatelessWidget {
  final double width;
  final bool selected;

  const _RestPill({required this.width, this.selected = false});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final onField = theme.colorScheme.onSurfaceVariant;
    final style = theme.textTheme.bodyMedium!.copyWith(
      fontSize: 14,
      color: onField,
    );
    final hint = ((width - _buttonWidth) / 40).clamp(0.0, 1.0);
    // 12 in from the start beside the hint, centred without it.
    final inset = lerpDouble((width - 20) / 2, 12, hint)!;
    final shortcut = ((width - 300) / 60).clamp(0.0, 1.0);
    return Material(
      color: selected
          ? theme.colorScheme.secondaryContainer
          : theme.colorScheme.surfaceContainerHigh,
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: width,
        height: TitleBarSearchField.height,
        child: Stack(
          children: [
            Positioned(
              left: inset,
              top: 0,
              bottom: 0,
              child: Icon(Icons.search_outlined, size: 20, color: onField),
            ),
            if (hint > 0)
              Positioned(
                left: inset + 30,
                top: 0,
                bottom: 0,
                child: Center(
                  child: Opacity(
                    opacity: hint,
                    child: Text(L10n.of(context).search, style: style),
                  ),
                ),
              ),
            if (shortcut > 0)
              Positioned(
                right: 12,
                top: 0,
                bottom: 0,
                child: Center(
                  child: Opacity(opacity: shortcut, child: _shortcut(theme)),
                ),
              ),
          ],
        ),
      ),
    );
  }

  static Widget _shortcut(ThemeData theme) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
    decoration: BoxDecoration(
      border: Border.all(color: theme.colorScheme.outlineVariant),
      borderRadius: BorderRadius.circular(4),
    ),
    child: Text(
      'Ctrl+K',
      style: theme.textTheme.labelSmall?.copyWith(
        fontSize: 11,
        color: theme.colorScheme.outline,
      ),
    ),
  );
}

/// What an open field holds before anything is typed: the cursor and the
/// hint.
class _FieldText extends StatelessWidget {
  final double fontSize;

  const _FieldText({this.fontSize = 14});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 2,
          height: fontSize + 4,
          color: theme.colorScheme.primary,
        ),
        const SizedBox(width: 2),
        Text(
          L10n.of(context).search,
          style: theme.textTheme.bodyMedium!.copyWith(
            fontSize: fontSize,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

/// The proposed title bar: the real one's parts and measurements, with the
/// pill from [_pillWidth], and A's or B's search opened [open] of the way
/// through its 400 ms (0 at rest, 1 open).
class _ProtoBar extends StatelessWidget {
  final TitleBarSearch search;
  final _Bar option;
  final double open;

  const _ProtoBar({
    required this.search,
    required this.option,
    required this.open,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final pill = _pillWidth(width);
    final pillRight = _pillRight(width);
    final grow = Easing.emphasizedDecelerate.transform(open);
    final titleOut = option == _Bar.a ? _titleOut.transform(open) : 0.0;
    final iconOut = _iconOut.transform(open);
    final closeIn = _closeIn.transform(open);
    // In column mode the chat list's rail runs up beside the bar, as it does
    // beside the real one.
    final left =
        search.list.value != null && FluffyThemes.isColumnModeByWidth(width)
        ? FluffyThemes.navRailWidth
        : 0.0;
    // A opens from a pill too narrow for its hint; one with room for it is
    // the field already and takes the cursor where it is.
    final button = pill <= _buttonWidth;
    return ValueListenableBuilder(
      valueListenable: search.list,
      builder: (context, list, _) => Material(
        type: MaterialType.transparency,
        child: SizedBox(
          height: _bar,
          width: width,
          child: Stack(
            children: [
              Positioned(
                left: left,
                top: 0,
                right: 0,
                bottom: 0,
                child: ColoredBox(color: theme.colorScheme.surface),
              ),
              if (list != null)
                Positioned(
                  left: left + 16,
                  top: 0,
                  bottom: 0,
                  child: Opacity(
                    opacity: 1 - titleOut,
                    child: Transform.translate(
                      offset: Offset(-12 * titleOut, 0),
                      child: Center(
                        child: ChatFilterButton(
                          controller: list,
                          unfilteredText: L10n.of(context).chats,
                          maxWidth: math.max(0, pillRight - pill - 32 - 16),
                        ),
                      ),
                    ),
                  ),
                ),
              if (option == _Bar.a && button && open > 0)
                Positioned(
                  top: (_bar - TitleBarSearchField.height) / 2,
                  height: TitleBarSearchField.height,
                  right: width - pillRight,
                  width: lerpDouble(pill, pillRight - left - 16, grow),
                  child: Material(
                    color: theme.colorScheme.surfaceContainerHigh.withValues(
                      alpha: _fillIn.transform(open),
                    ),
                    shape: const StadiumBorder(),
                    clipBehavior: Clip.antiAlias,
                    child: OverflowBox(
                      alignment: Alignment.centerRight,
                      minWidth: pillRight - left - 16,
                      maxWidth: pillRight - left - 16,
                      child: Stack(
                        children: [
                          Positioned(
                            left: 12,
                            top: 0,
                            bottom: 0,
                            child: Opacity(
                              opacity: _contentIn.transform(open),
                              child: const Center(child: _FieldText()),
                            ),
                          ),
                          // The search icon stays where the button had it,
                          // in its middle, and turns into the field's close
                          // button at its end.
                          Positioned(
                            right: (pill - 20) / 2,
                            top: 0,
                            bottom: 0,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                Opacity(
                                  opacity: 1 - iconOut,
                                  child: Transform.rotate(
                                    angle: iconOut * math.pi / 2,
                                    child: Icon(
                                      Icons.search_outlined,
                                      size: 20,
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                                Opacity(
                                  opacity: closeIn,
                                  child: Transform.rotate(
                                    angle: (closeIn - 1) * math.pi / 2,
                                    child: Icon(
                                      Icons.close_outlined,
                                      size: 20,
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              else
                Positioned(
                  top: (_bar - TitleBarSearchField.height) / 2,
                  left: pillRight - pill,
                  child: _RestPill(
                    width: pill,
                    selected: option == _Bar.b && open > 0,
                  ),
                ),
              Positioned(
                top: (_bar - WindowsChrome.avatarSize) / 2,
                right: WindowsChrome.avatarInset,
                width: WindowsChrome.avatarSize,
                height: WindowsChrome.avatarSize,
                child: TitleBarAccountButton(
                  search: search,
                  size: WindowsChrome.avatarSize,
                ),
              ),
              const Positioned(top: 0, right: 0, child: WindowButtons()),
            ],
          ),
        ),
      ),
    );
  }
}

/// B's field: the width of the window, under the title bar, slid [shown]
/// of the way down into view.
class _SlideField extends StatelessWidget {
  final double shown;

  const _SlideField({required this.shown});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final onField = theme.colorScheme.onSurfaceVariant;
    return SizedBox(
      height: _slideHeight,
      child: ColoredBox(
        color: theme.colorScheme.surface,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
          child: Material(
            color: theme.colorScheme.surfaceContainerHigh,
            shape: const StadiumBorder(),
            child: Row(
              children: [
                const SizedBox(width: 14),
                Icon(Icons.search_outlined, size: 20, color: onField),
                const SizedBox(width: 12),
                const _FieldText(fontSize: 15),
                const Spacer(),
                Icon(Icons.close_outlined, size: 20, color: onField),
                const SizedBox(width: 14),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The window around the app as FluffyChatApp lays it out on Windows: the
/// app under a title bar it pads its top for. [bar] is the real
/// WindowsChrome or the proposed one.
class _Window extends StatefulWidget {
  final _Bar option;
  final double open;
  final Widget child;

  const _Window({
    required this.option,
    required this.open,
    required this.child,
  });

  @override
  State<_Window> createState() => _WindowState();
}

class _WindowState extends State<_Window> {
  late final _search = TitleBarSearch(showChatList: () {});

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.option == _Bar.current) {
      return WindowsChrome(showChatList: () {}, child: widget.child);
    }
    final mediaQuery = MediaQuery.of(context);
    final slid = widget.option == _Bar.b
        ? Easing.emphasizedDecelerate.transform(widget.open)
        : 0.0;
    final push = slid * _slideHeight;
    return TitleBarSearchScope(
      search: _search,
      child: Stack(
        children: [
          Positioned.fill(
            child: MediaQuery(
              data: mediaQuery.copyWith(
                padding: mediaQuery.padding.copyWith(
                  top: mediaQuery.padding.top + _bar + push,
                ),
              ),
              child: widget.child,
            ),
          ),
          if (widget.option == _Bar.b && widget.open > 0)
            Positioned(
              top: _bar - _slideHeight + push,
              left: 0,
              right: 0,
              child: _SlideField(shown: slid),
            ),
          // An overlay of its own for the bar's tooltips, as WindowsChrome
          // gives the real bar.
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: _bar,
            child: Overlay.wrap(
              child: _ProtoBar(
                search: _search,
                option: widget.option,
                open: widget.open,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

void main() {
  late _Client client;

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
  });

  setUp(() async {
    client = await setUpFakeChatList<_Client>(
      'title bar search mockup',
      create: (name, database) => _Client(name, database: database),
    );
    PlatformInfos.debugOperatingSystem = 'windows';
    const names = [
      'Alex Rivera',
      'Book club',
      'Jordan Lee',
      'Sam Patel',
      'Weekend hike',
      'Morgan Blake',
      'Casey Kim',
      'Riley Chen',
      'Taylor Brooks',
      'Quinn Hayes',
    ];
    for (final (i, name) in names.indexed) {
      addFakeChat(
        client,
        '!c$i:x',
        name,
        partner: i.isEven ? '@p$i:x' : null,
        lastMessageTime: DateTime(
          2026,
          12,
          2,
          18,
        ).subtract(Duration(minutes: 37 * i)),
      );
    }
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler(
          'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle',
          (_) async =>
              const StandardMessageCodec().encodeMessage(<Object?>[null]),
        );
  });

  tearDown(() {
    PlatformInfos.debugOperatingSystem = null;
    tearDownFakeChatList(client);
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// Lets the real bar's pill overflow without failing the test, as it does
  /// today below about 470 wide: its icon, gap and padding need 54, and the
  /// pill is narrower. A release build clips it; a debug build, this one,
  /// marks it with stripes. Any other error still fails.
  void allowTodaysOverflow() {
    final report = FlutterError.onError;
    FlutterError.onError = (details) {
      if (details.exceptionAsString().contains('A RenderFlex overflowed')) {
        return;
      }
      report?.call(details);
    };
    addTearDown(() => FlutterError.onError = report);
  }

  /// Puts the app on screen at [size] under [option]'s title bar, opened
  /// [open] of the way.
  Future<void> show(
    WidgetTester tester, {
    required Brightness brightness,
    required _Bar option,
    required Size size,
    double open = 0,
  }) async {
    tester.view.physicalSize = size * _dpr;
    tester.view.devicePixelRatio = _dpr;
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      RepaintBoundary(
        key: const ValueKey('shot'),
        child: Provider<MatrixState>.value(
          value: _Matrix(client, prefs),
          child: Builder(
            builder: (context) => MaterialApp.router(
              debugShowCheckedModeBanner: false,
              theme: FluffyThemes.buildTheme(context, brightness, _seed),
              localizationsDelegates: L10n.localizationsDelegates,
              supportedLocales: L10n.supportedLocales,
              builder: (context, child) =>
                  _Window(option: option, open: open, child: child!),
              routerConfig: GoRouter(
                initialLocation: '/rooms',
                routes: AppRoutes.routes,
              ),
            ),
          ),
        ),
      ),
    );
    await settle(tester);
  }

  /// The window as it is now, cropped to its top [height] when given.
  Future<img.Image> capture(WidgetTester tester, {double? height}) async {
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(const ValueKey('shot')),
    );
    final shot = await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: _dpr);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      final whole = img.decodePng(bytes!.buffer.asUint8List())!;
      if (height == null) return whole;
      return img.copyCrop(
        whole,
        x: 0,
        y: 0,
        width: whole.width,
        height: (height * _dpr).round(),
      );
    });
    return shot!;
  }

  /// [panels] side by side, or one under the other, each under its label.
  img.Image sheet(
    List<(String, img.Image)> panels, {
    bool vertical = false,
    bool dark = true,
  }) {
    const gap = 24;
    const label = 40;
    final width = vertical
        ? panels.map((p) => p.$2.width).reduce(math.max) + 2 * gap
        : panels.fold<int>(0, (w, p) => w + p.$2.width + gap) + gap;
    final height = vertical
        ? panels.fold<int>(0, (h, p) => h + p.$2.height + label + gap) + gap
        : panels.map((p) => p.$2.height).reduce(math.max) + label + 2 * gap;
    final out = img.Image(width: width, height: height);
    img.fill(
      out,
      color: dark ? img.ColorRgb8(60, 60, 60) : img.ColorRgb8(200, 200, 200),
    );
    final ink = dark ? img.ColorRgb8(235, 235, 235) : img.ColorRgb8(20, 20, 20);
    var x = gap, y = gap;
    for (final (text, panel) in panels) {
      img.drawString(out, text, font: img.arial24, x: x, y: y, color: ink);
      img.compositeImage(out, panel, dstX: x, dstY: y + label);
      if (vertical) {
        y += panel.height + label + gap;
      } else {
        x += panel.width + gap;
      }
    }
    return out;
  }

  void write(String name, img.Image image) {
    Directory(_out).createSync(recursive: true);
    File('$_out/$name.png').writeAsBytesSync(img.encodePng(image));
  }

  /// The open motion's frames: at rest, after 60, 140 and 240 of its 400 ms,
  /// and open.
  const frames = [
    (0.0, 'rest'),
    (0.15, '60 ms'),
    (0.35, '140 ms'),
    (0.6, '240 ms'),
    (1.0, 'open, 400 ms'),
  ];

  for (final brightness in Brightness.values) {
    final name = brightness.name;
    final dark = brightness == Brightness.dark;

    testWidgets('A, expand to fill, $name', (tester) async {
      addTearDown(tester.view.reset);
      final strip = <(String, img.Image)>[];
      for (final (open, label) in frames) {
        await show(
          tester,
          brightness: brightness,
          option: _Bar.a,
          size: _narrow,
          open: open,
        );
        strip.add((label, await capture(tester, height: 112)));
        if (open == 0) write('a_rest_$name', await capture(tester));
        if (open == 1) write('a_open_$name', await capture(tester));
      }
      write('a_frames_$name', sheet(strip, vertical: true, dark: dark));
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 11));
    });

    testWidgets('resize, today and proposed, $name', (tester) async {
      addTearDown(tester.view.reset);
      allowTodaysOverflow();
      // Today's notes are what the real bar does at that width.
      const widths = [
        (1180.0, 'Ctrl+K shown, 520 wide pill'),
        (1179.0, 'snaps to 360, Ctrl+K gone'),
        (1000.0, ''),
        (860.0, ''),
        (740.0, 'starts to narrow'),
        (640.0, ''),
        (520.0, 'hint cut off'),
        (460.0, ''),
        (
          424.0,
          'Grayson\'s window, 44 wide, row too wide: release clips, debug stripes',
        ),
        (412.0, 'round, 32, the same'),
        (404.0, 'gone'),
        (380.0, ''),
      ];
      for (final option in [_Bar.current, _Bar.a]) {
        final today = option == _Bar.current;
        final rows = <(String, img.Image)>[];
        for (final (width, note) in widths) {
          await show(
            tester,
            brightness: brightness,
            option: option,
            size: Size(width, 160),
          );
          rows.add((
            '${width.round()} wide${today && note.isNotEmpty ? ': $note' : ''}',
            await capture(tester, height: _bar),
          ));
        }
        write(
          today ? 'resize_today_$name' : 'resize_proposed_$name',
          sheet(rows, vertical: true, dark: dark),
        );
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 11));
    });
  }

  testWidgets('B, slide down, dark', (tester) async {
    addTearDown(tester.view.reset);
    final strip = <(String, img.Image)>[];
    for (final (open, label) in frames) {
      await show(
        tester,
        brightness: Brightness.dark,
        option: _Bar.b,
        size: _narrow,
        open: open,
      );
      strip.add((label, await capture(tester, height: 200)));
      if (open == 0) write('b_rest_dark', await capture(tester));
      if (open == 1) write('b_open_dark', await capture(tester));
    }
    write('b_frames_dark', sheet(strip, vertical: true));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 11));
  });

  testWidgets('today, at the narrow width, dark', (tester) async {
    addTearDown(tester.view.reset);
    allowTodaysOverflow();
    await show(
      tester,
      brightness: Brightness.dark,
      option: _Bar.current,
      size: _narrow,
    );
    write('today_rest_dark', await capture(tester));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 11));
  });
}
