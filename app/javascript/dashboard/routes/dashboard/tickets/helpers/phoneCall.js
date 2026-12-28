const normalize = text =>
  String(text || '')
    .normalize('NFD')
    .replace(/[̀-ͯ]/g, '')
    .toLowerCase();

/**
 * Se a Mesa e' a de Suporte: so' nela o ticket pode ser marcado como atendimento por
 * telefone. Vem do NOME da Mesa, ignorando acento e maiuscula - o mesmo criterio que o
 * resto do modulo usa para reconhecer a Mesa de Implantacao e a de Desenvolvimento
 * (`categoryForTeamName`).
 * @param {string} teamName nome da Mesa do ticket
 * @returns {boolean}
 */
export const isSupportTeamName = teamName =>
  normalize(teamName).includes('suporte');

/**
 * O checkbox de ligacao aparece na Mesa de Suporte, e tambem em ticket que ja esta
 * marcado: se a Mesa mudar depois, a marca nao pode ficar presa sem como desfazer.
 * @param {string} teamName nome da Mesa
 * @param {boolean} flagged se o ticket ja esta marcado
 * @returns {boolean}
 */
export const canFlagPhoneCall = (teamName, flagged = false) =>
  !!flagged || isSupportTeamName(teamName);
