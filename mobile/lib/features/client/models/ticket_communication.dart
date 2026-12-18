import 'chat_message.dart';

// Uma mensagem da aba Comunicacao do chamado - o que a equipe escreveu
// (`outbound`) e o que o proprio cliente respondeu (`inbound`), na mesma
// lista.
class TicketCommunication {
  const TicketCommunication({
    required this.id,
    required this.direction,
    required this.body,
    this.authorName,
    required this.createdAt,
    this.attachments = const [],
  });

  final int id;
  final String direction;
  final String body;
  final String? authorName;
  final DateTime createdAt;
  final List<ChatAttachment> attachments;

  bool get isFromMe => direction == 'inbound';

  factory TicketCommunication.fromJson(Map<String, dynamic> json) => TicketCommunication(
        id: json['id'] as int,
        direction: (json['direction'] as String?) ?? '',
        body: (json['body'] as String?) ?? '',
        authorName: json['author_name'] as String?,
        createdAt: DateTime.fromMillisecondsSinceEpoch(((json['created_at'] as int?) ?? 0) * 1000),
        attachments: (json['attachments'] as List<dynamic>? ?? const [])
            .map((entry) => _attachment(entry as Map<String, dynamic>))
            .toList(),
      );

  // O anexo do chamado vem em outro formato que o do chat (`filename`, `file_url`).
  static ChatAttachment _attachment(Map<String, dynamic> json) {
    final type = (json['content_type'] as String?) ?? '';
    return ChatAttachment(
      fileType: type.startsWith('image/') ? 'image' : (type.startsWith('audio/') ? 'audio' : 'file'),
      dataUrl: (json['file_url'] as String?) ?? '',
      fileName: json['filename'] as String?,
      fileSize: (json['byte_size'] as num?)?.toInt(),
    );
  }
}
