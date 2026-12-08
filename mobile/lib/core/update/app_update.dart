import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

// O que o servidor respondeu a "existe versão nova?". Quem decide o que é "nova"
// e "antiga demais" é o servidor (configuração da instalação, sem deploy a cada
// versão publicada) - o app só obedece.
class AppUpdateInfo {
  const AppUpdateInfo({
    required this.updateAvailable,
    required this.updateRequired,
    this.latestVersion,
    this.storeUrl,
  });

  final bool updateAvailable;
  // Versão instalada abaixo da mínima: não dá para seguir sem atualizar.
  final bool updateRequired;
  final String? latestVersion;
  final String? storeUrl;

  bool get shouldPrompt => updateAvailable || updateRequired;

  // Só trava o app se houver para onde mandar: obrigar a atualizar sem loja
  // configurada (iPhone sem link, por exemplo) deixaria a pessoa sem saída.
  bool get blocking => updateRequired && (storeUrl ?? '').isNotEmpty;

  factory AppUpdateInfo.fromJson(Map<String, dynamic> json) => AppUpdateInfo(
        updateAvailable: json['update_available'] == true,
        updateRequired: json['update_required'] == true,
        latestVersion: json['latest_version'] as String?,
        storeUrl: json['store_url'] as String?,
      );
}

// Pergunta ao servidor. Qualquer falha (sem internet, servidor fora) vira "sem
// aviso": checar versão nunca pode impedir alguém de usar o app.
Future<AppUpdateInfo?> fetchAppUpdateInfo(Dio dio) async {
  try {
    final info = await PackageInfo.fromPlatform();
    final response = await dio.get<Map<String, dynamic>>(
      '/api/v1/client/app_version',
      queryParameters: {
        'platform': Platform.isIOS ? 'ios' : 'android',
        'version': info.version,
      },
    );
    final data = response.data;
    if (data == null) return null;
    return AppUpdateInfo.fromJson(data);
  } catch (_) {
    return null;
  }
}

Future<void> openStore(String? storeUrl) async {
  if (storeUrl == null || storeUrl.isEmpty) return;
  final uri = Uri.tryParse(storeUrl);
  if (uri == null) return;
  await launchUrl(uri, mode: LaunchMode.externalApplication);
}

// O aviso "Instale a nova versão". Obrigatório (versão abaixo da mínima): sem
// "Agora não" e sem fechar tocando fora ou no voltar. Opcional: dá para adiar.
class AppUpdateDialog extends StatelessWidget {
  const AppUpdateDialog({super.key, required this.info, this.onOpenStore = openStore});

  final AppUpdateInfo info;
  final Future<void> Function(String? storeUrl) onOpenStore;

  @override
  Widget build(BuildContext context) {
    final required = info.blocking;
    final hasStore = (info.storeUrl ?? '').isNotEmpty;

    return PopScope(
      canPop: !required,
      child: AlertDialog(
        icon: const Icon(Icons.system_update_outlined, size: 32),
        title: const Text('Instale a nova versão'),
        content: Text(
          required
              ? 'Esta versão do aplicativo não é mais compatível. Atualize para continuar usando.'
              : 'Há uma versão nova do aplicativo${info.latestVersion == null ? '' : ' (${info.latestVersion})'}, '
                  'com melhorias e correções.',
        ),
        actions: [
          if (!required) TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Agora não')),
          if (hasStore)
            FilledButton(
              onPressed: () async {
                await onOpenStore(info.storeUrl);
                // Obrigatório fica na tela: a pessoa só sai atualizando.
                if (!required && context.mounted) Navigator.of(context).pop();
              },
              child: const Text('Atualizar'),
            ),
        ],
      ),
    );
  }
}

// Já avisou nesta abertura do app: "Agora não" não deve voltar a perguntar toda
// vez que a tela refizer a checagem.
bool _optionalPromptShown = false;

Future<void> showAppUpdateDialogIfNeeded(BuildContext context, Dio dio) async {
  final info = await fetchAppUpdateInfo(dio);
  if (info == null || !info.shouldPrompt) return;
  if (!info.blocking && _optionalPromptShown) return;
  if (!context.mounted) return;

  _optionalPromptShown = true;
  await showDialog<void>(
    context: context,
    barrierDismissible: !info.blocking,
    builder: (_) => AppUpdateDialog(info: info),
  );
}
