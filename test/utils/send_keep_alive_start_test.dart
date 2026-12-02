// SPDX-FileCopyrightText: 2019-Present Contributors to FluffyChat
//
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';
import 'dart:typed_data';

import 'package:cross_file/cross_file.dart';
import 'package:fluffychat/utils/prepare_media.dart';
import 'package:fluffychat/utils/send_attachments.dart';
import 'package:fluffychat/utils/send_keep_alive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';

import 'message_search/search_test_client.dart';

/// Android refuses to start a foreground service once the app is no longer in
/// front, so the keep-alive of a send has to be asked for at the tap, before
/// any file is read, shown or compressed, however long those take.
class _OrderHost implements SendKeepAliveHost {
  _OrderHost(this.order);
  final List<String> order;

  @override
  Future<void> show(SendKeepAliveState state) async =>
      order.add('keep-alive show');

  @override
  Future<void> hide() async => order.add('keep-alive hide');
}

class _Room extends Room {
  _Room(Client client) : super(id: '!tap:example.com', client: client);

  @override
  Future<String?> sendFileEvent(
    MatrixFile file, {
    String? txid,
    Event? inReplyTo,
    String? editEventId,
    int? shrinkImageMaxDimension,
    MatrixImageFile? thumbnail,
    Map<String, dynamic>? extraContent,
    String? threadRootEventId,
    String? threadLastEventId,
    bool displayPendingEvent = true,
  }) async => null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the keep-alive is asked for before the first bubble, the '
      'poster and the compression', (tester) async {
    final client = await createSearchTestClient();
    final folder = Directory.systemTemp.createTempSync('seam_ka_start');
    addTearDown(() => folder.deleteSync(recursive: true));
    final original = SendKeepAlive.instance;
    addTearDown(() => SendKeepAlive.instance = original);
    final order = <String>[];
    SendKeepAlive.instance = SendKeepAlive(_OrderHost(order));
    showInstantPlaceholder = (room, txid, placeholder) async =>
        order.add('first bubble');
    removeSendingPlaceholder = (room, txid) async {};
    final video = File('${folder.path}/v.mp4')..writeAsBytesSync(Uint8List(20));

    await tester.runAsync(
      () => sendAttachments(
        room: _Room(client),
        files: [XFile(video.path, mimeType: 'video/mp4')],
        videoPoster: (_) async {
          order.add('poster');
          return null;
        },
      ),
    );
    expect(order.first, 'keep-alive show');
    expect(order, contains('first bubble'));
  });
}
