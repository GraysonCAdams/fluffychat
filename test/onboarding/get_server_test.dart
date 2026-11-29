// SPDX-FileCopyrightText: 2019-Present Contributors to FluffyChat
//
// SPDX-License-Identifier: AGPL-3.0-or-later

// ignore_for_file: depend_on_referenced_packages

import 'package:fluffychat/config/setting_keys.dart';
import 'package:fluffychat/config/themes.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/pages/sign_in/get_server_sheet.dart';
import 'package:fluffychat/pages/sign_in/sign_in_page.dart';
import 'package:fluffychat/pages/sign_in/view_model/sign_in_view_model.dart';
import 'package:fluffychat/utils/sign_in_flows/sign_in_method.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

/// Records the addresses opened instead of launching a browser.
class RecordingLauncher extends UrlLauncherPlatform {
  final opened = <String>[];

  /// Nothing here renders a link widget, so the unimplemented
  /// `linkDelegate` getter is never read.
  @override
  dynamic noSuchMethod(Invocation invocation) => null;

  @override
  Future<bool> canLaunch(String url) async => true;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    opened.add(url);
    return true;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late L10n l10n;
  late RecordingLauncher launcher;
  late UrlLauncherPlatform realLauncher;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await AppSettings.init(loadWebConfigFile: false);
    l10n = await L10n.delegate.load(const Locale('en'));
    realLauncher = UrlLauncherPlatform.instance;
  });

  setUp(() {
    launcher = RecordingLauncher();
    UrlLauncherPlatform.instance = launcher;
  });

  tearDown(() => UrlLauncherPlatform.instance = realLauncher);

  /// A server step with nothing typed, or [typed] in the field.
  Future<SignInViewModel> pumpServerStep(
    WidgetTester tester, {
    String typed = '',
    String? signedInUserId,
    Size size = const Size(412, 892),
    double textScale = 1,
  }) async {
    tester.view.physicalSize = size * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final viewModel = SignInViewModel(
      null,
      signUp: false,
      checkServer: (_) async => SignInMethod.password,
    );
    addTearDown(viewModel.dispose);
    if (typed.isNotEmpty) viewModel.serverController.text = typed;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        builder: (context, child) => Theme(
          data: FluffyThemes.buildTheme(context, Brightness.light),
          child: MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
        ),
        home: ValueListenableBuilder(
          valueListenable: viewModel,
          builder: (context, _, _) => ServerStepView(
            viewModel: viewModel,
            signUp: false,
            signedInUserId: signedInUserId,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return viewModel;
  }

  Finder row(String title) =>
      find.widgetWithText(ListTile, title, skipOffstage: false);

  group('card on the server step', () {
    testWidgets('shows while the server field is empty', (tester) async {
      await pumpServerStep(tester);
      expect(find.text(l10n.getServerCardTitle), findsOneWidget);
      expect(find.text(l10n.getServerCardBody), findsOneWidget);
    });

    testWidgets('goes away once something is typed', (tester) async {
      await pumpServerStep(tester, typed: 'example.org');
      await tester.pump(SignInViewModel.lookupDelay);
      await tester.pumpAndSettle();
      expect(find.text(l10n.getServerCardTitle), findsNothing);
    });

    testWidgets('is not offered when adding an account', (tester) async {
      await pumpServerStep(tester, signedInUserId: '@gray:example.org');
      expect(find.text(l10n.getServerCardTitle), findsNothing);
    });

    testWidgets('opens the sheet', (tester) async {
      await pumpServerStep(tester);
      await tester.tap(find.text(l10n.getServerCardTitle));
      await tester.pumpAndSettle();
      expect(find.byType(GetServerOptions), findsOneWidget);
      expect(find.byType(BottomSheet), findsOneWidget);
    });

    testWidgets('opens a dialog in column mode', (tester) async {
      await pumpServerStep(tester, size: const Size(1280, 800));
      await tester.tap(find.text(l10n.getServerCardTitle));
      await tester.pumpAndSettle();
      expect(find.byType(GetServerOptions), findsOneWidget);
      expect(find.byType(Dialog), findsOneWidget);
      await tester.tap(find.text(l10n.close));
      await tester.pumpAndSettle();
      expect(find.byType(GetServerOptions), findsNothing);
    });
  });

  group('sheet', () {
    Future<void> openSheet(
      WidgetTester tester, {
      Size size = const Size(412, 892),
      double textScale = 1,
    }) async {
      await pumpServerStep(tester, size: size, textScale: textScale);
      await tester.ensureVisible(find.text(l10n.getServerCardTitle));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.getServerCardTitle));
      await tester.pumpAndSettle();
    }

    testWidgets('lists three options and the footer', (tester) async {
      await openSheet(tester);
      expect(find.text(l10n.getServerTitle), findsOneWidget);
      expect(find.text(l10n.getServerManagedTitle), findsOneWidget);
      expect(find.text(l10n.getServerFreeTitle), findsOneWidget);
      expect(find.text(l10n.getServerDiyTitle), findsOneWidget);
      expect(find.text(l10n.getServerOtherChats), findsOneWidget);
      expect(find.text(l10n.getServerIndependent), findsOneWidget);
      // Managed hosting and running it yourself can connect other chats.
      expect(find.text(l10n.getServerConnectsBadge), findsNWidgets(2));
    });

    testWidgets('each row opens its anchor on the website', (tester) async {
      await openSheet(tester);
      const base = 'https://seam.312.dev/get-a-server';
      final rows = {
        l10n.getServerManagedTitle: '$base#managed',
        l10n.getServerFreeTitle: '$base#free',
        l10n.getServerDiyTitle: '$base#diy',
        l10n.getServerOtherChats: '$base#networks',
      };
      for (final MapEntry(key: label, value: url) in rows.entries) {
        await tester.tap(find.text(label));
        await tester.pump();
        expect(launcher.opened.last, url, reason: '"$label"');
      }
      expect(launcher.opened, hasLength(rows.length));
    });

    testWidgets('shows no price', (tester) async {
      await openSheet(tester);
      expect(find.textContaining('€'), findsNothing);
      expect(find.textContaining('a month'), findsNothing);
    });

    testWidgets('names no other network and never says bridge', (tester) async {
      await openSheet(tester);
      final shown = tester
          .widgetList<Text>(
            find.descendant(
              of: find.byType(GetServerOptions),
              matching: find.byType(Text),
            ),
          )
          .map((text) => text.data ?? '')
          .join(' ');
      expect(
        shown,
        isNot(
          matches(
            RegExp(
              r'bridge|imessage|whatsapp|telegram|signal|discord|linkedin'
              r'|google messages',
              caseSensitive: false,
            ),
          ),
        ),
      );
    });

    testWidgets('rows and the footer are 48 dp targets', (tester) async {
      await openSheet(tester);
      for (final title in [
        l10n.getServerManagedTitle,
        l10n.getServerFreeTitle,
        l10n.getServerDiyTitle,
      ]) {
        final size = tester.getSize(row(title));
        expect(size.height, greaterThanOrEqualTo(48), reason: title);
      }
      final footer = tester.getSize(
        find.ancestor(
          of: find.text(l10n.getServerOtherChats),
          matching: find.byType(TextButton),
        ),
      );
      expect(footer.height, greaterThanOrEqualTo(48));
      expect(footer.width, greaterThanOrEqualTo(48));
    });

    testWidgets('rows are read as one link with their details', (tester) async {
      final handle = tester.ensureSemantics();
      await openSheet(tester);
      for (final entry in {
        l10n.getServerManagedTitle: [
          l10n.getServerManagedBody,
          l10n.getServerConnectsBadge,
        ],
        l10n.getServerFreeTitle: [l10n.getServerFreeBody],
        l10n.getServerDiyTitle: [
          l10n.getServerDiyBody,
          l10n.getServerConnectsBadge,
        ],
      }.entries) {
        final node = tester.getSemantics(row(entry.key));
        final data = node.getSemanticsData();
        expect(data.flagsCollection.isLink, isTrue, reason: entry.key);
        expect(data.hasAction(SemanticsAction.tap), isTrue, reason: entry.key);
        expect(data.label, contains(entry.key));
        for (final part in entry.value) {
          expect(data.label, contains(part), reason: entry.key);
        }
      }
      handle.dispose();
    });

    testWidgets('the title is a heading', (tester) async {
      final handle = tester.ensureSemantics();
      await openSheet(tester);
      final data = tester
          .getSemantics(
            find.descendant(
              of: find.byType(GetServerOptions),
              matching: find.text(l10n.getServerTitle),
            ),
          )
          .getSemanticsData();
      expect(data.flagsCollection.isHeader, isTrue);
      handle.dispose();
    });

    for (final size in const [Size(360, 640), Size(1280, 800)]) {
      testWidgets('lays out at 200% text on ${size.width.toInt()} dp', (
        tester,
      ) async {
        await openSheet(tester, size: size, textScale: 2);
        final overflow = tester.takeException();
        expect(
          overflow == null ? null : (overflow as FlutterError).toStringDeep(),
          isNull,
        );
        // Everything is reachable by scrolling, and the rows still tap.
        await tester.ensureVisible(find.text(l10n.getServerDiyTitle));
        await tester.pumpAndSettle();
        await tester.tap(find.text(l10n.getServerDiyTitle));
        expect(launcher.opened.last, endsWith('#diy'));
        await tester.ensureVisible(find.text(l10n.getServerIndependent));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  });

  testWidgets('the card holds its text at 200% on a small phone', (
    tester,
  ) async {
    await pumpServerStep(tester, size: const Size(360, 640), textScale: 2);
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text(l10n.getServerCardTitle));
    final tile = tester.getSize(row(l10n.getServerCardTitle));
    expect(tile.height, greaterThanOrEqualTo(48));
  });

  testWidgets('the card is a button that reads its title and body', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpServerStep(tester);
    final data = tester
        .getSemantics(row(l10n.getServerCardTitle))
        .getSemanticsData();
    expect(data.hasAction(SemanticsAction.tap), isTrue);
    expect(data.label, contains(l10n.getServerCardTitle));
    expect(data.label, contains(l10n.getServerCardBody));
    handle.dispose();
  });
}
