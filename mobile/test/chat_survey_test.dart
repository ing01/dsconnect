import 'package:duedesk_mobile/features/client/models/chat_message.dart';
import 'package:duedesk_mobile/features/client/widgets/survey_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(ChatMessage message) => ProviderScope(
      child: MaterialApp(home: Scaffold(body: SurveyView(message: message))),
    );

void main() {
  test('reads the survey fields from the server payload', () {
    final message = ChatMessage.fromJson({'id': 1, 'content_type': 'input_csat', 'csat_answered': true});

    expect(message.isSurvey, isTrue);
    expect(message.surveyAnswered, isTrue);
  });

  testWidgets('enables sending only after a star is chosen', (tester) async {
    await tester.pumpWidget(_app(ChatMessage.fromJson({'id': 1, 'content_type': 'input_csat'})));

    FilledButton button() => tester.widget<FilledButton>(find.byType(FilledButton));
    expect(button().onPressed, isNull);

    await tester.tap(find.byTooltip('4'));
    await tester.pump();

    expect(button().onPressed, isNotNull);
    expect(find.byIcon(Icons.star), findsNWidgets(4));
  });

  testWidgets('thanks instead of asking again once answered', (tester) async {
    await tester.pumpWidget(_app(ChatMessage.fromJson({'id': 1, 'content_type': 'input_csat', 'csat_answered': true})));

    expect(find.text('Obrigado pela avaliação!'), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
  });
}
