import { readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { createI18n } from 'vue-i18n';

// O vue-i18n le "@" como ligacao a outra mensagem ("@:chave"). Um "@" solto
// num texto (ex.: o exemplo de caractere especial da senha) estoura
// "Invalid linked format" ao mostrar a mensagem e derruba o modal inteiro.
// Aqui toda mensagem dos idiomas mantidos e' renderizada para pegar isso antes.
const LOCALES_DIR = join(__dirname, '..', 'locale');
const LOCALES = ['pt_BR', 'en'];

const flatten = (node, path = []) =>
  typeof node === 'string'
    ? [[path.join('.'), node]]
    : Object.entries(node).flatMap(([key, value]) =>
        flatten(value, [...path, key])
      );

LOCALES.forEach(locale => {
  describe(`mensagens de ${locale}`, () => {
    it('todas renderizam no vue-i18n sem erro de sintaxe', () => {
      const messages = {};
      const ids = [];
      readdirSync(join(LOCALES_DIR, locale))
        .filter(file => file.endsWith('.json'))
        .forEach(file => {
          const json = JSON.parse(
            readFileSync(join(LOCALES_DIR, locale, file), 'utf8')
          );
          flatten(json).forEach(([key, message]) => {
            messages[`m${ids.length}`] = message;
            ids.push(`${file} ${key}`);
          });
        });

      const errors = [];
      const i18n = createI18n({
        legacy: false,
        locale,
        messages: { [locale]: messages },
        missingWarn: false,
        fallbackWarn: false,
        warnHtmlMessage: false,
        onError: error => errors.push(error.message),
      });
      const logged = [];
      const capture = (...args) => logged.push(args.join(' '));
      const spies = ['error', 'warn'].map(level => {
        return vi.spyOn(console, level).mockImplementation(capture);
      });
      const broken = [];
      ids.forEach((id, index) => {
        errors.length = 0;
        logged.length = 0;
        const rendered = i18n.global.t(`m${index}`);
        const problem =
          errors[0] || logged.find(l => /compilation error/i.test(l));
        if (problem) broken.push(`${id}: ${problem} (${rendered})`);
      });
      spies.forEach(spy => spy.mockRestore());
      expect(broken).toEqual([]);
    });
  });
});
