import { downloadFile } from '@chatwoot/utils';

// Baixar anexo sem abrir outra janela. Um link com `target="_blank"` para um
// video, por exemplo, abre uma janela do Chrome (no app instalado) so' para
// iniciar o download.

const VIEWABLE_EXTENSIONS = /\.(pdf|png|jpe?g|gif|webp|bmp|avif|svg)$/i;

const parseUrl = url => {
  try {
    return new URL(url, window.location.href);
  } catch {
    return null;
  }
};

// So' o arquivo servido pelo proprio DSConnect aceita o pedido de download no
// endereco (e leva o login junto); o resto segue o caminho antigo.
export const isOwnAttachment = url => {
  const parsed = parseUrl(url);
  return (
    !!parsed &&
    parsed.origin === window.location.origin &&
    parsed.pathname.startsWith('/rails/active_storage/')
  );
};

// O que o navegador sabe mostrar, e a pessoa espera ver antes de baixar.
export const isViewableAttachment = url =>
  VIEWABLE_EXTENSIONS.test(parseUrl(url)?.pathname || '');

// O proprio navegador baixa: aparece na lista de downloads, com progresso, e o
// arquivo nao passa inteiro pela memoria da pagina.
const saveWithBrowser = url => {
  const target = parseUrl(url);
  target.searchParams.set('disposition', 'attachment');

  const link = Object.assign(document.createElement('a'), {
    href: target.toString(),
    download: '',
  });
  document.body.append(link);
  link.click();
  link.remove();
};

// Botoes de baixar. Mesma assinatura do `downloadFile`.
export const downloadAttachment = async ({ url, type, extension }) => {
  if (isOwnAttachment(url)) {
    saveWithBrowser(url);
    return;
  }
  await downloadFile({ url, type, extension });
};

// `@click` de um `<a>` que e' um botao de baixar: baixa sempre.
export const onDownloadLinkClick = event => {
  const url = event.currentTarget.getAttribute('href');
  if (!isOwnAttachment(url)) return;

  event.preventDefault();
  saveWithBrowser(url);
};

// `@click` de um `<a>` com o nome do arquivo: PDF e imagem abrem, o resto baixa.
export const onAttachmentLinkClick = event => {
  if (isViewableAttachment(event.currentTarget.getAttribute('href'))) return;

  onDownloadLinkClick(event);
};

// O mesmo, para quem abre o arquivo por codigo.
export const openAttachmentUrl = url => {
  if (isOwnAttachment(url) && !isViewableAttachment(url)) {
    saveWithBrowser(url);
    return;
  }
  window.open(url, '_blank', 'noopener,noreferrer');
};
