// Exibicao dos anexos na area do cliente (chat, historico e comunicacao do chamado).
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/auth/auth_providers.dart';
import '../models/chat_message.dart';

String formatBytes(int bytes) {
  if (bytes >= 1024 * 1024) return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  return '${(bytes / 1024).ceil().clamp(1, 1 << 30)} KB';
}

// O servidor so' entrega anexo a quem esta logado: a imagem e o audio vao com o
// token da sessao, igual a qualquer outra chamada do app.
class AttachmentView extends ConsumerWidget {
  const AttachmentView({required this.attachment, super.key});

  final ChatAttachment attachment;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (attachment.dataUrl.isEmpty) return const SizedBox.shrink();
    final token = ref.watch(sessionProvider).value?.apiAccessToken;

    if (attachment.isImage) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Image.network(
            attachment.dataUrl,
            headers: token == null ? null : {'api_access_token': token},
            width: 220,
            fit: BoxFit.cover,
            errorBuilder: (context, error, stack) => const SizedBox(
              width: 220,
              height: 120,
              child: Center(child: Icon(Icons.broken_image_outlined)),
            ),
          ),
        ),
      );
    }

    if (attachment.isAudio) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: _AudioAttachmentPlayer(url: attachment.dataUrl),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: _FileAttachmentTile(attachment: attachment),
    );
  }
}

// Um arquivo que nao e' foto nem audio: icone, nome e tamanho; tocar baixa e abre no
// app do aparelho que le aquele tipo.
//
// O servidor so' entrega anexo a quem esta logado, e o navegador externo (que o
// `launchUrl` abria) nao leva o token. Por isso o arquivo e' baixado AQUI, pelo
// cliente da API (que manda o token) e aberto do disco.
class _FileAttachmentTile extends ConsumerWidget {
  const _FileAttachmentTile({required this.attachment});

  final ChatAttachment attachment;

  Future<void> _open(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    void warn(String text) => messenger.showSnackBar(SnackBar(content: Text(text)));

    try {
      messenger.showSnackBar(const SnackBar(content: Text('Baixando o arquivo…')));
      final dir = await getTemporaryDirectory();
      // O nome vem do servidor: tira o que poderia sair da pasta ou quebrar o caminho.
      final name = (attachment.fileName ?? 'arquivo').replaceAll(RegExp(r'[^\w.\- ]'), '_');
      final path = '${dir.path}/$name';
      await ref.read(apiClientProvider).download(attachment.dataUrl, path);
      messenger.hideCurrentSnackBar();

      final result = await OpenFilex.open(path);
      if (result.type != ResultType.done) warn('Não foi possível abrir o arquivo.');
    } on DioException {
      messenger.hideCurrentSnackBar();
      warn('Não foi possível baixar o arquivo.');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final size = attachment.fileSize;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => _open(context, ref),
      child: Container(
        width: 220,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          border: Border.all(color: Theme.of(context).dividerColor),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            const Icon(Icons.insert_drive_file_outlined),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    attachment.fileName ?? 'Arquivo',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (size != null) Text(formatBytes(size), style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
            const Icon(Icons.download_outlined, size: 20),
          ],
        ),
      ),
    );
  }
}

class _AudioAttachmentPlayer extends ConsumerStatefulWidget {
  const _AudioAttachmentPlayer({required this.url});

  final String url;

  @override
  ConsumerState<_AudioAttachmentPlayer> createState() => _AudioAttachmentPlayerState();
}

class _AudioAttachmentPlayerState extends ConsumerState<_AudioAttachmentPlayer> {
  final _player = AudioPlayer();
  bool _isPlaying = false;
  // O player nao aceita cabecalho: o audio e' baixado pelo cliente da API (que ja
  // manda o token) e tocado da memoria. Guardado, para nao baixar a cada play.
  Uint8List? _bytes;

  @override
  void initState() {
    super.initState();
    _player.onPlayerStateChanged.listen((playerState) {
      if (!mounted) return;
      setState(() => _isPlaying = playerState == PlayerState.playing);
    });
    _player.onPlayerComplete.listen((_) {
      if (!mounted) return;
      setState(() => _isPlaying = false);
    });
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    if (_isPlaying) {
      await _player.pause();
    } else {
      _bytes ??= await _download();
      if (_bytes == null) return;
      await _player.play(BytesSource(_bytes!));
    }
  }

  Future<Uint8List?> _download() async {
    try {
      final response = await ref.read(apiClientProvider).get<List<int>>(
            widget.url,
            options: Options(responseType: ResponseType.bytes),
          );
      final data = response.data;
      return data == null ? null : Uint8List.fromList(data);
    } on DioException {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(),
          onPressed: _toggle,
          icon: Icon(_isPlaying ? Icons.pause_circle_filled : Icons.play_circle_fill, size: 32),
        ),
        const SizedBox(width: 6),
        const Text('Mensagem de áudio'),
      ],
    );
  }
}
