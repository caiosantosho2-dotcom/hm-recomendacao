// Origem: retail-bi-dashboard/site/js/formatar.js (painel Dunnhumby v4.3), adaptado na fase 5 (decisão nº 38).
// Mudou: sem dinheiro (o valor da base H&M é relativo, decisão nº 29); entra `valor` (número compacto, sem moeda).
// Ausente vira "—". Só exibição: nenhuma conta de métrica aqui.
const nf = (opcoes) => new Intl.NumberFormat('pt-BR', { useGrouping: 'always', ...opcoes });
const casas = (n) => nf({ minimumFractionDigits: n, maximumFractionDigits: n });
const compacto = nf({ notation: 'compact', compactDisplay: 'short', maximumFractionDigits: 1 });
const inteiro = nf({ maximumFractionDigits: 0 });
const ausente = (v) => v === null || v === undefined || Number.isNaN(v);
// Fração × 100 sem o ruído do ponto flutuante.
const cem = (v) => Number((v * 100).toPrecision(12));

export const fmt = {
  /** valor relativo compacto: 2,0 bi, 517,1 mi */
  valor: (v) => (ausente(v) ? '—' : compacto.format(v)),
  contagem: (v) => (ausente(v) ? '—' : inteiro.format(v)),
  compacto: (v) => (ausente(v) ? '—' : (Math.abs(v) < 1000 ? inteiro.format(v) : compacto.format(v))),
  decimal: (v, n = 1) => (ausente(v) ? '—' : casas(n).format(v)),
  /** Regra única de percentual: abaixo de 10%, 1 casa; a partir de 10%, sem casa. Recebe fração. */
  taxa: (v) => {
    if (ausente(v)) return '—';
    const umaCasa = Math.round(cem(v) * 10) / 10;
    return Math.abs(umaCasa) < 10 ? `${casas(1).format(umaCasa)}%` : `${casas(0).format(cem(v))}%`;
  },
  /** já em % (0–100), com n casas */
  pctDireto: (v, n = 1) => (ausente(v) ? '—' : `${casas(n).format(v)}%`),
  /** fração -> ▲ 4,1% */
  variacao: (v) => (ausente(v) ? '—' : `${v >= 0 ? '▲' : '▼'} ${casas(1).format(Math.abs(cem(v)))}%`),
  /** fração de pontos percentuais -> +1,2 p.p. */
  pp: (v) => (ausente(v) ? '—' : `${v > 0 ? '+' : v < 0 ? '−' : ''}${casas(1).format(Math.abs(cem(v)))} p.p.`),
  data: (iso) => new Date(`${iso}T00:00:00`).toLocaleDateString('pt-BR'),
  dataCurta: (iso) => new Date(`${iso}T00:00:00`).toLocaleDateString('pt-BR', { day: '2-digit', month: '2-digit', year: '2-digit' }),
  mes: (iso) => new Date(`${iso}T00:00:00`).toLocaleDateString('pt-BR', { month: 'short', year: '2-digit' }).replace('. de ', '/').replace(' de ', '/'),
};

/** Rótulos de exibição do canal (decisão nº 39: inferido pelo fechamento das lojas em 2020). */
export const NOME_CANAL = { todos: 'Todos os canais', 'canal 1': 'Loja (canal 1)', 'canal 2': 'Online (canal 2)', 'os dois': 'Loja e online' };
