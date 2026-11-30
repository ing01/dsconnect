import { readdirSync, readFileSync } from 'node:fs';
import { join, relative, resolve, sep } from 'node:path';

// O estilo global dos botoes (`_base.scss`) poe `px-2.5`: 10px de cada lado. Num
// botao de ate 28px isso come a largura e o icone encolhe ate sumir - foi o "x"
// de remover pessoa que nao aparecia. Botao pequeno precisa dizer o seu padding
// (`p-0` quando so' tem o icone).
const ROOT = resolve(process.cwd(), 'app/javascript');
// Sem icone para esconder: o interruptor e as bolinhas de pagina e de cor.
const ALLOWED = [
  'Switch.vue',
  'YearInReviewModal.vue',
  'TicketCategoriesSection.vue',
];

const SMALL = /(?:^|[\s'])!?(?:size|w)-(2|2\.5|3|3\.5|4|5|6|7)(?=[\s']|$)/;
const PADDING = /(?:^|[\s':])!?(p|px|ps|pe|pl|pr)-/;
const TAG = /<button\b(?:"[^"]*"|'[^']*'|[^>"'])*>/g;

const vueFiles = dir =>
  readdirSync(dir, { withFileTypes: true }).flatMap(entry => {
    const full = join(dir, entry.name);
    if (entry.isDirectory()) return vueFiles(full);
    return entry.name.endsWith('.vue') ? [full] : [];
  });

const offends = tag => {
  const fixed = tag.match(/(?<![:\w-])class="([^"]*)"/)?.[1] || '';
  const bound = tag.match(/:class="([^"]*)"/)?.[1] || '';
  const classes = `${fixed} ${bound}`;
  return SMALL.test(classes) && !PADDING.test(classes);
};

describe('botoes pequenos com icone', () => {
  it('reconhece o botao que esconderia o icone', () => {
    expect(offends('<button class="flex size-5 rounded">')).toBe(true);
    expect(offends('<button class="flex size-5 p-0 rounded">')).toBe(false);
    expect(offends('<button class="flex size-10">')).toBe(false);
  });

  it('todos declaram o proprio padding', () => {
    const found = vueFiles(ROOT)
      .filter(file => !ALLOWED.some(name => file.endsWith(`${sep}${name}`)))
      .flatMap(file =>
        (readFileSync(file, 'utf8').match(TAG) || [])
          .filter(offends)
          .map(() => relative(ROOT, file).split(sep).join('/'))
      );

    expect(found).toEqual([]);
  });
});
