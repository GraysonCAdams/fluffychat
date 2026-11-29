// SPDX-FileCopyrightText: 2019-Present Contributors to FluffyChat
//
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/pages/sign_in/get_server_sheet.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'settings_fakes.dart';

void main() {
  late L10n l10n;
  late FakeSettingsClient client;
  setUpAll(() async => l10n = await lookupL10n(const Locale('en')));

  // Opened outside the test body, where the database can run on real time.
  setUp(() async => client = await setUpFakeSettings('get a server row'));

  testWidgets('the About group has a row that opens Get a Matrix server', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(500, 6000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpFakeSettings(
      tester,
      client,
      fakeSettingsRouter('/rooms/settings'),
    );

    expect(find.text(l10n.settingsGetServerSummary), findsOneWidget);
    expect(find.byType(GetServerOptions), findsNothing);
    await tester.tap(find.text(l10n.settingsGetServerSummary));
    await tester.pumpAndSettle();

    expect(find.byType(GetServerOptions), findsOneWidget);
    expect(find.text(l10n.getServerManagedTitle), findsOneWidget);
    expect(find.text(l10n.getServerFreeTitle), findsOneWidget);
    expect(find.text(l10n.getServerDiyTitle), findsOneWidget);
    await finishFakeSettings(tester, client);
  });
}
