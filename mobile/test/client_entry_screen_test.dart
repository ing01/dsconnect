import 'package:duedesk_mobile/features/client/client_entry_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('a entrada oferece so o chat e os tickets dele', (tester) async {
    var chat = 0;
    var tickets = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: ClientEntryScreen(
          onTalkToTeam: () => chat++,
          onMyTickets: () => tickets++,
        ),
      ),
    );

    expect(find.text('FALAR COM A EQUIPE'), findsOneWidget);
    expect(find.text('MEUS TICKETS'), findsOneWidget);
    // O cliente nao abre ticket sozinho nem tem o atalho do portal completo.
    expect(find.textContaining('Abrir chamado'), findsNothing);
    expect(find.textContaining('ABRIR CHAMADO'), findsNothing);
    expect(find.textContaining('portal completo'), findsNothing);

    await tester.tap(find.text('MEUS TICKETS'));
    await tester.tap(find.text('FALAR COM A EQUIPE'));
    expect(tickets, 1);
    expect(chat, 1);
  });
}
