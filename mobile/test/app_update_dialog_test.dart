import 'package:duedesk_mobile/core/update/app_update.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _playStore = 'https://play.google.com/store/apps/details?id=com.duesoft.dsconnect_mobile';

Future<void> _show(WidgetTester tester, AppUpdateInfo info, {List<String?>? opened}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => showDialog<void>(
            context: context,
            barrierDismissible: !info.blocking,
            builder: (_) => AppUpdateDialog(
              info: info,
              onOpenStore: (url) async => opened?.add(url),
            ),
          ),
          child: const Text('abrir'),
        ),
      ),
    ),
  );
  await tester.tap(find.text('abrir'));
  await tester.pumpAndSettle();
}

void main() {
  test('le a resposta do servidor', () {
    final info = AppUpdateInfo.fromJson({
      'update_available': true,
      'update_required': false,
      'latest_version': '1.0.140',
      'store_url': _playStore,
    });

    expect(info.shouldPrompt, isTrue);
    expect(info.blocking, isFalse);
    expect(info.latestVersion, '1.0.140');
  });

  test('sem versao nova nao ha aviso', () {
    final info = AppUpdateInfo.fromJson({'update_available': false, 'update_required': false});

    expect(info.shouldPrompt, isFalse);
  });

  test('obrigar a atualizar sem loja nao trava o app', () {
    final info = AppUpdateInfo.fromJson({'update_available': true, 'update_required': true, 'store_url': null});

    expect(info.blocking, isFalse);
  });

  testWidgets('aviso opcional: leva a loja ou deixa para depois', (tester) async {
    final opened = <String?>[];
    await _show(
      tester,
      const AppUpdateInfo(updateAvailable: true, updateRequired: false, latestVersion: '1.0.140', storeUrl: _playStore),
      opened: opened,
    );

    expect(find.text('Instale a nova versão'), findsOneWidget);
    expect(find.text('Agora não'), findsOneWidget);

    await tester.tap(find.text('Atualizar'));
    await tester.pumpAndSettle();

    expect(opened, [_playStore]);
    expect(find.text('Instale a nova versão'), findsNothing);
  });

  testWidgets('aviso obrigatorio: sem Agora nao e sem fechar', (tester) async {
    await _show(
      tester,
      const AppUpdateInfo(updateAvailable: true, updateRequired: true, latestVersion: '1.0.140', storeUrl: _playStore),
    );

    expect(find.text('Agora não'), findsNothing);
    expect(find.text('Atualizar'), findsOneWidget);

    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();

    expect(find.text('Instale a nova versão'), findsOneWidget);
  });
}
