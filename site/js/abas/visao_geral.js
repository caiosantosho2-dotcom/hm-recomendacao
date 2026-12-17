// Aba 1 · Visão geral: cartões do período, venda semanal contra o ano anterior, canais e clientes novos.
import { carregar } from '../dados.js';
import { fmt, NOME_CANAL } from '../formatar.js';
import { base, desenhar as grafico, COR, COR_CANAL } from '../tema.js';

const SEMANAS = { ultimas_4s: 4, ultimas_13s: 13, ultimas_26s: 26, ultimas_52s: 52 };

/** Cartão com variação colorida (sobe/desce) e o texto do ano anterior. */
export function cartao(rotulo, valor, variacao, nota) {
  const classe = variacao === null || variacao === undefined ? '' : variacao >= 0 ? 'sobe' : 'desce';
  const linhaVar = variacao === undefined ? '' : `<span class="${classe}">${fmt.variacao(variacao)}</span> contra o ano anterior`;
  return `<div class="kpi"><p class="kpi__rotulo">${rotulo}</p><p class="kpi__valor">${valor}</p>
    <p class="kpi__variacao">${linhaVar}${nota ? `${linhaVar ? '<br>' : ''}${nota}` : ''}</p></div>`;
}

/** Faixa sombreada das últimas N semanas num eixo em ordem cronológica. */
export function faixaPeriodo(rotulos, n, texto) {
  const fim = rotulos.length - 1;
  return {
    silent: true,
    itemStyle: { color: COR.sombreado },
    label: { show: Boolean(texto), position: 'insideTop', color: COR.textoMudo, formatter: texto ?? '' },
    data: [[{ xAxis: rotulos[Math.max(0, fim - n + 1)] }, { xAxis: rotulos[fim] }]],
  };
}

export async function desenhar(estado) {
  const [kpis, vendas, clientes] = await Promise.all([carregar('kpis'), carregar('vendas_semana'), carregar('clientes')]);
  const n = SEMANAS[estado.periodo];

  // Cartões
  const k = kpis.find((r) => r.periodo === estado.periodo && r.canal === estado.canal);
  document.getElementById('kpis').innerHTML = [
    cartao('Valor (relativo)', fmt.valor(k.valor), k.var_valor_aa,
      estado.canal === 'todos' ? '' : `${fmt.taxa(k.part_valor_canal)} do valor total`),
    cartao('Clientes', fmt.compacto(k.clientes), k.var_clientes_aa),
    cartao('Cestas', fmt.compacto(k.cestas), k.var_cestas_aa),
    cartao('Ticket por cesta', fmt.compacto(k.ticket), k.var_ticket_aa),
    cartao('Peças por cesta', fmt.decimal(k.pecas_por_cesta, 2), undefined, 'cesta = cliente, dia e canal'),
    cartao('Peças por cliente', fmt.decimal(k.pecas_por_cliente, 1), undefined,
      `ano anterior: ${fmt.decimal(k.pecas_por_cliente_aa, 1)}`),
  ].join('');

  // Venda semanal: semanas 0–51 (as que têm ano anterior), em ordem cronológica
  const doCanal = vendas.filter((r) => r.canal === estado.canal && r.semana <= 51).sort((a, b) => b.semana - a.semana);
  const rotulos = doCanal.map((r) => fmt.dataCurta(r.data_ini));
  document.getElementById('sub-vendas').textContent =
    `${NOME_CANAL[estado.canal]}. Valor relativo (preço × 59.000; não é moeda). Faixa sombreada = últimas ${n} semanas.`;
  grafico('g-vendas', {
    ...base('Venda semanal contra o ano anterior'),
    tooltip: { trigger: 'axis', valueFormatter: fmt.valor },
    legend: { top: 0 },
    grid: { left: 56, right: 16, top: 36, bottom: 32 },
    xAxis: { type: 'category', data: rotulos, boundaryGap: false },
    yAxis: { type: 'value', axisLabel: { formatter: fmt.valor } },
    series: [
      { name: 'Semana', type: 'line', data: doCanal.map((r) => r.valor), color: COR.serie, markArea: faixaPeriodo(rotulos, n) },
      { name: 'Mesma semana do ano anterior', type: 'line', data: doCanal.map((r) => r.valor_aa), color: COR.anoAnterior, lineStyle: { type: 'dashed' } },
    ],
  });

  // Canais: todas as semanas completas (0–103)
  const semanas = [...new Set(vendas.map((r) => r.semana))].sort((a, b) => b - a);
  const dataDe = Object.fromEntries(vendas.filter((r) => r.canal === 'todos').map((r) => [r.semana, fmt.dataCurta(r.data_ini)]));
  const valorDe = (canal) => {
    const m = new Map(vendas.filter((r) => r.canal === canal).map((r) => [r.semana, r.valor]));
    return semanas.map((s) => m.get(s) ?? null);
  };
  const rotCanal = semanas.map((s) => dataDe[s]);
  grafico('g-canais', {
    ...base('Valor por canal ao longo do tempo'),
    tooltip: { trigger: 'axis', valueFormatter: fmt.valor },
    legend: { top: 0 },
    grid: { left: 56, right: 16, top: 36, bottom: 32 },
    xAxis: { type: 'category', data: rotCanal },
    yAxis: { type: 'value', axisLabel: { formatter: fmt.valor } },
    series: ['canal 1', 'canal 2'].map((c, i) => ({
      name: NOME_CANAL[c], type: 'bar', stack: 'canal', data: valorDe(c), color: COR_CANAL[c], barCategoryGap: '15%',
      ...(i === 0 ? { markArea: { silent: true, itemStyle: { color: COR.destaqueSuave },
        label: { color: COR.textoSecundario, formatter: 'lojas\nfechadas', position: 'insideTop' },
        data: [[{ xAxis: dataDe[25] }, { xAxis: dataDe[21] }]] } } : {}),
    })),
  });

  // Clientes novos por mês e recompra em 8 semanas
  const meses = [...new Set(clientes.map((r) => r.mes))].sort();
  const de = (tipo, campo) => meses.map((m) => clientes.find((r) => r.mes === m && r.tipo_cliente === tipo)?.[campo] ?? null);
  grafico('g-clientes', {
    ...base('Clientes novos e recompra'),
    tooltip: { trigger: 'axis' },
    legend: { top: 0 },
    grid: { left: 56, right: 56, top: 44, bottom: 32 },
    xAxis: { type: 'category', data: meses.map(fmt.mes) },
    yAxis: [
      { type: 'value', name: 'novos', axisLabel: { formatter: fmt.compacto } },
      { type: 'value', name: 'voltam', min: 0, max: 1, axisLabel: { formatter: fmt.taxa }, splitLine: { show: false } },
    ],
    series: [
      { name: 'Clientes novos', type: 'bar', data: de('novo', 'clientes'), color: COR.secundaria, tooltip: { valueFormatter: fmt.contagem } },
      { name: 'Novos que voltam em 8 sem.', type: 'line', yAxisIndex: 1, data: de('novo', 'taxa_recompra_8s'), color: COR.serie, tooltip: { valueFormatter: fmt.taxa } },
      { name: 'Recorrentes que voltam', type: 'line', yAxisIndex: 1, data: de('recorrente', 'taxa_recompra_8s'), color: COR.anoAnterior, lineStyle: { type: 'dashed' }, tooltip: { valueFormatter: fmt.taxa } },
    ],
  });
}
