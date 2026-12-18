import 'package:duedesk_mobile/features/client/models/ticket_communication.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('le os anexos que a equipe mandou no chamado', () {
    final communication = TicketCommunication.fromJson({
      'id': 1,
      'direction': 'outbound',
      'body': 'Segue o arquivo',
      'attachments': [
        {'filename': 'foto.png', 'content_type': 'image/png', 'byte_size': 10, 'file_url': 'https://x.test/foto.png'},
        {'filename': 'nota.pdf', 'content_type': 'application/pdf', 'byte_size': 20, 'file_url': 'https://x.test/nota.pdf'},
      ],
    });

    expect(communication.attachments.map((a) => a.fileType), ['image', 'file']);
    expect(communication.attachments.last.fileName, 'nota.pdf');
    expect(communication.attachments.last.dataUrl, 'https://x.test/nota.pdf');
  });
}
