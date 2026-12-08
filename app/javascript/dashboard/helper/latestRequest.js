// Busca com digitacao dispara varias requisicoes seguidas, e as respostas voltam
// fora de ordem: a mais lenta (ex.: a lista inteira que carrega ao abrir) pode
// chegar DEPOIS da busca certa e sobrescrever o resultado. Este guarda marca cada
// pedido e so deixa valer o ultimo.
//
//   const guard = createLatestRequestGuard();
//   const token = guard.next();
//   const response = await api.search(query);
//   if (!guard.isLatest(token)) return;
export const createLatestRequestGuard = () => {
  let current = 0;
  return {
    next: () => {
      current += 1;
      return current;
    },
    isLatest: token => token === current,
  };
};

export default createLatestRequestGuard;
