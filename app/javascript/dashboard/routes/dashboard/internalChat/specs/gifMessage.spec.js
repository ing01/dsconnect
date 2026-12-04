import { gifUrlFromBody } from '../helpers/messageParser';

describe('gifUrlFromBody', () => {
  it('recognizes a message that is only a Giphy media URL', () => {
    const url = 'https://media2.giphy.com/media/abc/giphy.gif';
    expect(gifUrlFromBody(` ${url}\n`)).toBe(url);
    expect(gifUrlFromBody('https://i.giphy.com/abc.gif')).toBe(
      'https://i.giphy.com/abc.gif'
    );
  });

  it('ignores other links and text around the URL', () => {
    expect(
      gifUrlFromBody('olha https://media.giphy.com/media/a/g.gif')
    ).toBeNull();
    expect(gifUrlFromBody('https://evil.example/giphy.com/a.gif')).toBeNull();
    expect(gifUrlFromBody('http://media.giphy.com/a.gif')).toBeNull();
    expect(gifUrlFromBody('')).toBeNull();
  });
});
