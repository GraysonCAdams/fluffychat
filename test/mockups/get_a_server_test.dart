// SPDX-FileCopyrightText: 2019-Present Contributors to FluffyChat
//
// SPDX-License-Identifier: AGPL-3.0-or-later

// ignore_for_file: depend_on_referenced_packages

import 'dart:io';
import 'dart:ui' as ui;

import 'package:fluffychat/config/app_config.dart';
import 'package:fluffychat/config/setting_keys.dart';
import 'package:fluffychat/config/themes.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/pages/sign_in/get_server_sheet.dart';
import 'package:fluffychat/pages/sign_in/sign_in_page.dart';
import 'package:fluffychat/pages/sign_in/view_model/sign_in_view_model.dart';
import 'package:fluffychat/utils/sign_in_flows/sign_in_method.dart';
import 'package:fluffychat/widgets/settings_list.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Mockups of "Get a Matrix server": the server step with the link
/// (variant A) or the card (variant B), each with the sheet open, and the
/// settings row, at phone (412 dp) and desktop (1280 x 800) widths, light
/// and dark. Written to `build/get_a_server/`.
final _out = Directory('build/get_a_server');

const _sizes = {'phone': Size(412, 892), 'desktop': Size(1280, 800)};

/// The settings home as a signed-in account sees it, cut to the Account and
/// About groups, built from the same rows as SettingsView.
class _SettingsMock extends StatelessWidget {
  const _SettingsMock();

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final columnMode = FluffyThemes.isColumnMode(context);
    Widget row(IconData icon, String title, String summary) => SettingsTile(
      leading: Icon(icon),
      title: Text(title),
      subtitle: Text(summary),
      onTap: () {},
    );
    final list = Scaffold(
      body: CustomScrollView(
        slivers: [
          if (columnMode)
            SliverAppBar(
              pinned: true,
              title: Text(l10n.settings),
              leading: const BackButton(),
            )
          else
            SliverAppBar.large(
              title: Text(l10n.settings),
              leading: const BackButton(),
            ),
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SettingsSectionHeader(l10n.account),
                SettingsGroup(
                  children: [
                    row(
                      Icons.devices_outlined,
                      l10n.devices,
                      l10n.settingsDevicesSummary,
                    ),
                    row(
                      Icons.shield_outlined,
                      l10n.security,
                      l10n.settingsSecuritySummary,
                    ),
                    row(
                      Icons.switch_account_outlined,
                      l10n.accounts,
                      l10n.settingsAccountsSummary,
                    ),
                  ],
                ),
                SettingsSectionHeader(l10n.about),
                SettingsGroup(
                  children: [
                    row(
                      Icons.dns_outlined,
                      l10n.aboutHomeserver('example.org'),
                      l10n.settingsHomeserverSummary,
                    ),
                    SettingsTile(
                      leading: const Icon(Icons.add_circle_outline),
                      title: Text(l10n.getServerTitle),
                      subtitle: Text(l10n.settingsGetServerSummary),
                      onTap: () => showGetServerSheet(context),
                    ),
                    SettingsTile(
                      leading: const Icon(Icons.info_outline_rounded),
                      title: Text(l10n.about),
                      subtitle: Text(l10n.settingsAboutSummary),
                      onTap: () {},
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
    if (!columnMode) return list;
    return Row(
      children: [
        SizedBox(width: FluffyThemes.columnWidth, child: list),
        VerticalDivider(
          width: 1,
          color: Theme.of(context).colorScheme.outlineVariant,
        ),
        Expanded(
          child: ColoredBox(color: Theme.of(context).colorScheme.surface),
        ),
      ],
    );
  }
}

void main() {
  late L10n l10n;
  setUpAll(() async {
    l10n = await L10n.delegate.load(const Locale('en'));
    SharedPreferences.setMockInitialValues({});
    await AppSettings.init(loadWebConfigFile: false);
    AppConfig.debugUsesSeamIdentity = true;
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
    if (icons.existsSync()) {
      final iconLoader = FontLoader('MaterialIcons')
        ..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync())));
      await iconLoader.load();
    }
    _out.createSync(recursive: true);
  });

  Future<void> render(
    WidgetTester tester, {
    required String name,
    required Size size,
    required Brightness brightness,
    required Widget home,
    required Finder opener,
  }) async {
    tester.view.physicalSize = size * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      RepaintBoundary(
        key: const ValueKey('shot'),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          builder: (context, child) => Theme(
            data: FluffyThemes.buildTheme(context, brightness),
            child: child!,
          ),
          home: home,
        ),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> shot(String suffix) async {
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(const ValueKey('shot')),
      );
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 2);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        File(
          '${_out.path}/${name}_$suffix.png',
        ).writeAsBytesSync(bytes!.buffer.asUint8List());
        image.dispose();
      });
    }

    await shot('closed');
    await tester.tap(opener);
    await tester.pumpAndSettle();
    await shot('open');
    await tester.pumpWidget(const SizedBox());
  }

  for (final MapEntry(key: sizeName, value: size) in _sizes.entries) {
    for (final brightness in Brightness.values) {
      final suffix = '${sizeName}_${brightness.name}';
      for (final (variant, entry) in [
        ('A', GetServerEntry.link),
        ('B', GetServerEntry.card),
      ]) {
        testWidgets('server step $variant, $suffix', (tester) async {
          final viewModel = SignInViewModel(
            null,
            signUp: false,
            checkServer: (_) async => SignInMethod.password,
          );
          addTearDown(viewModel.dispose);
          await render(
            tester,
            name: 'app_sheet_${variant}_$suffix',
            size: size,
            brightness: brightness,
            home: ValueListenableBuilder(
              valueListenable: viewModel,
              builder: (context, _, _) => ServerStepView(
                viewModel: viewModel,
                signUp: false,
                getServerEntry: entry,
              ),
            ),
            opener: find.text(
              entry == GetServerEntry.link
                  ? l10n.getServerLink
                  : l10n.getServerCardTitle,
            ),
          );
        });
      }
      testWidgets('settings row, $suffix', (tester) async {
        await render(
          tester,
          name: 'app_settings_$suffix',
          size: size,
          brightness: brightness,
          home: const _SettingsMock(),
          opener: find.text(l10n.getServerTitle),
        );
      });
    }
  }
}
