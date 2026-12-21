// Datas no padrao brasileiro (dia/mes/ano), independente do idioma do navegador.
const LOCALE = 'pt-BR';
const DATE_OPTIONS = { day: '2-digit', month: '2-digit', year: 'numeric' };
const DATE_TIME_OPTIONS = {
  ...DATE_OPTIONS,
  hour: '2-digit',
  minute: '2-digit',
  hour12: false,
};

const toDate = value => {
  if (value === null || value === undefined || value === '') return null;
  const date = value instanceof Date ? value : new Date(value);
  return Number.isNaN(date.getTime()) ? null : date;
};

/**
 * "aaaa-mm-dd" (ou um ISO completo) em "dd/mm/aaaa", sem passar por fuso horario:
 * a data do calendario nao pode andar um dia.
 * @param {string} value data ISO
 * @returns {string} data em BR; o proprio valor se nao for uma data ISO
 */
export const formatIsoDateBR = value => {
  const match = /^(\d{4})-(\d{2})-(\d{2})/.exec(String(value ?? ''));
  return match ? `${match[3]}/${match[2]}/${match[1]}` : value || '';
};

/**
 * @param {Date|string|number} value data, ISO ou milissegundos
 * @returns {string} "dd/mm/aaaa" ou vazio
 */
export const formatDateBR = value => {
  const date = toDate(value);
  return date ? date.toLocaleDateString(LOCALE, DATE_OPTIONS) : '';
};

/**
 * @param {Date|string|number} value data, ISO ou milissegundos
 * @returns {string} "dd/mm/aaaa HH:mm" (24h) ou vazio
 */
export const formatDateTimeBR = value => {
  const date = toDate(value);
  return date
    ? date.toLocaleString(LOCALE, DATE_TIME_OPTIONS).replace(',', '')
    : '';
};
