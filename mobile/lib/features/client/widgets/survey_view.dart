// A avaliacao (estrelas e comentario) da pesquisa de satisfacao do chat.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/chat_message.dart';
import '../providers/client_providers.dart';

class SurveyView extends ConsumerStatefulWidget {
  const SurveyView({required this.message, super.key});

  final ChatMessage message;

  @override
  ConsumerState<SurveyView> createState() => _SurveyViewState();
}

class _SurveyViewState extends ConsumerState<SurveyView> {
  final _feedback = TextEditingController();
  int _rating = 0;
  bool _sending = false;
  bool _sent = false;

  @override
  void dispose() {
    _feedback.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _sending = true);
    try {
      await ref
          .read(clientRepositoryProvider)
          .submitChatSurvey(widget.message.id, rating: _rating, feedback: _feedback.text.trim());
      if (mounted) setState(() => _sent = true);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Não foi possível enviar sua avaliação.')),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_sent || widget.message.surveyAnswered) {
      return const Padding(
        padding: EdgeInsets.only(top: 4),
        child: Text('Obrigado pela avaliação!', style: TextStyle(fontStyle: FontStyle.italic, fontSize: 12)),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var star = 1; star <= 5; star++)
              IconButton(
                tooltip: '$star',
                visualDensity: VisualDensity.compact,
                icon: Icon(star <= _rating ? Icons.star : Icons.star_border, color: Colors.amber),
                onPressed: () => setState(() => _rating = star),
              ),
          ],
        ),
        TextField(
          controller: _feedback,
          minLines: 1,
          maxLines: 3,
          decoration: const InputDecoration(hintText: 'Quer contar mais alguma coisa? (opcional)', isDense: true),
        ),
        const SizedBox(height: 8),
        FilledButton.tonal(
          onPressed: _rating == 0 || _sending ? null : _submit,
          child: const Text('Enviar avaliação'),
        ),
      ],
    );
  }
}
