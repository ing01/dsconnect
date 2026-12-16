import { downloadFile } from '@chatwoot/utils';
import {
  downloadAttachment,
  onAttachmentLinkClick,
  onDownloadLinkClick,
} from '../attachmentDownload';

vi.mock('@chatwoot/utils', () => ({ downloadFile: vi.fn() }));

const own = name =>
  `${window.location.origin}/rails/active_storage/blobs/proxy/abc/${name}`;

const clickEvent = href => {
  const link = document.createElement('a');
  link.setAttribute('href', href);
  return { currentTarget: link, preventDefault: vi.fn() };
};

describe('attachmentDownload', () => {
  let clicked;

  beforeEach(() => {
    downloadFile.mockClear();
    clicked = [];
    vi.spyOn(HTMLAnchorElement.prototype, 'click').mockImplementation(
      function click() {
        clicked.push({ href: this.href, target: this.target });
      }
    );
  });

  afterEach(() => vi.restoreAllMocks());

  it('deixa o navegador baixar o arquivo do sistema, sem abrir janela', async () => {
    await downloadAttachment({ url: own('video.mp4'), type: 'video' });

    expect(clicked).toEqual([
      { href: `${own('video.mp4')}?disposition=attachment`, target: '' },
    ]);
    expect(downloadFile).not.toHaveBeenCalled();
  });

  it('mantem o caminho antigo para arquivo de fora', async () => {
    const file = { url: 'https://cdn.example.com/a.mp4', type: 'video' };

    await downloadAttachment(file);

    expect(downloadFile).toHaveBeenCalledWith(file);
    expect(clicked).toEqual([]);
  });

  it('o link do nome do arquivo baixa video e deixa PDF abrir', () => {
    const video = clickEvent(own('video.mp4'));
    const pdf = clickEvent(own('contrato.pdf'));

    onAttachmentLinkClick(video);
    onAttachmentLinkClick(pdf);

    expect(video.preventDefault).toHaveBeenCalled();
    expect(pdf.preventDefault).not.toHaveBeenCalled();
    expect(clicked).toHaveLength(1);
  });

  it('o botao de baixar baixa tambem o PDF', () => {
    const pdf = clickEvent(own('contrato.pdf'));

    onDownloadLinkClick(pdf);

    expect(pdf.preventDefault).toHaveBeenCalled();
    expect(clicked).toHaveLength(1);
  });
});
