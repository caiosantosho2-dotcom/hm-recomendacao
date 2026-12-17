// Aba 3 · Preço e remarcação: parcela do valor vendida abaixo do preço cheio, no tempo, por grupo e por linha.
import { carregar } from '../dados.js';
import { fmt, NOME_CANAL } from '../formatar.js';
import { base, desenhar as grafico, COR } from '../tema.js';
import { cartao, faixaPeriodo } from './visao_geral.js';

const SEMANAS = { ultimas_4s: 4, ultimas_13s: 13, ultimas_26s: 26, ultimas_52s: 52 };

export async function desenhar(estado) {
  const [preco, vendas] = await Promise.all([carregar('preco_semana'), carregar('vendas_semana')]);
  const n = SEMANAS[estado.periodo];
  const dataDe = Object.fromEntries(vendas.filter((r) => r.canal === 'todos').map((r) => [r.semana, r.data_ini]));

  // Série total do canal: semanas 0–103 em ordem cronológica
  const total = preco.filter((r) => r.canal === estado.canal && r.dimensao === 'total').sort((a, b) => b.semana - a.semana);
  const rotulos = total.map((r) => fmt.dataCurta(dataDe[r.semana]));
  const noPeriodo = total.filter((r) => r.semana < n);
  const pico = noPeriodo.reduce((m, r) => (r.part_valor_abaixo > m.part_valor_abaixo ? r : m), noPeriodo[0]);
  const recente = total.find((r) => r.semana === 0);

  document.getElementById('kpis-preco').innerHTML = [
    cartao('Semana mais recente', fmt.taxa(recente.part_valor_abaixo), undefined,
      `do valor abaixo do preço cheio (${fmt.dataCurta(dataDe[0])} a 22/09/20)`),
    cartao('Desconto médio', fmt.taxa(recente.desconto_medio_abaixo), undefined, 'no que vendeu abaixo, semana mais recente'),
    cartao(`Maior semana em ${n} semanas`, fmt.taxa(pico.part_valor_abaixo), undefined, `semana de ${fmt.data(dataDe[pico.semana])}`),
    cartao('Peças abaixo do preço cheio', fmt.taxa(recente.part_pecas_abaixo), undefined, 'das peças vendidas, semana mais recente'),
  ].join('');

  grafico('g-abaixo', {
    ...base('Parcela do valor abaixo do preço cheio por semana'),
    tooltip: { trigger: 'axis', valueFormatter: fmt.taxa },
    legend: { top: 0 },
    grid: { left: 48, right: 16, top: 36, bottom: 32 },
    xAxis: { type: 'category', data: rotulos, boundaryGap: false },
    yAxis: { type: 'value', min: 0, max: 1, axisLabel: { formatter: fmt.taxa } },
    series: [
      { name: `${NOME_CANAL[estado.canal]}: valor abaixo do preço cheio`, type: 'line', data: total.map((r) => r.part_valor_abaixo),
        color: COR.serie, markArea: faixaPeriodo(rotulos, n),
        markPoint: { symbol: 'pin', symbolSize: 44, itemStyle: { color: COR.categorias[1] },
          label: { formatter: (p) => fmt.taxa(p.value), color: '#fff', fontSize: 12 }, data: [{ type: 'max', name: 'pico' }] } },
      { name: 'Desconto médio no que vendeu abaixo', type: 'line', data: total.map((r) => r.desconto_medio_abaixo),
        color: COR.anoAnterior, lineStyle: { type: 'dashed' } },
    ],
  });

  // Por grupo, semanas do período
  const grupos = [...new Set(preco.filter((r) => r.dimensao === 'grupo').map((r) => r.item))].sort();
  const semanas = Array.from({ length: n }, (_, i) => n - 1 - i);
  const rotPeriodo = semanas.map((s) => fmt.dataCurta(dataDe[s]));
  const valor = (dimensao, canal, item, s) => preco.find((r) => r.dimensao === dimensao && r.canal === canal && r.item === item && r.semana === s)?.part_valor_abaixo ?? null;
  grafico('g-abaixo-grupo', {
    ...base('Parcela abaixo do preço cheio por grupo'),
    tooltip: { trigger: 'axis', valueFormatter: fmt.taxa },
    legend: { top: 0, type: 'scroll' },
    grid: { left: 48, right: 16, top: 40, bottom: 32 },
    xAxis: { type: 'category', data: rotPeriodo, boundaryGap: n <= 4 },
    yAxis: { type: 'value', min: 0, axisLabel: { formatter: fmt.taxa } },
    series: grupos.map((g) => ({ name: g, type: 'line', data: semanas.map((s) => valor('grupo', estado.canal, g, s)),
      symbol: n <= 13 ? 'circle' : 'none' })),
  });

  // Mapa de calor: linha × semana (só todos os canais)
  const linhasProd = [...new Set(preco.filter((r) => r.dimensao === 'linha').map((r) => r.item))].sort();
  const celulas = [];
  semanas.forEach((s, x) => linhasProd.forEach((l, y) => celulas.push([x, y, valor('linha', 'todos', l, s)])));
  grafico('g-abaixo-linha', {
    ...base('Remarcação por linha e semana'),
    tooltip: { formatter: (p) => `${linhasProd[p.value[1]]}<br>${rotPeriodo[p.value[0]]}: ${fmt.taxa(p.value[2])}` },
    grid: { left: 8, right: 16, top: 8, bottom: 72, containLabel: true },
    xAxis: { type: 'category', data: rotPeriodo, splitArea: { show: false } },
    yAxis: { type: 'category', data: linhasProd, axisLabel: { width: 150, overflow: 'truncate' } },
    visualMap: { min: 0, max: 1, calculable: false, orient: 'horizontal', left: 'center', bottom: 0,
      inRange: { color: COR.sequencial }, formatter: (v) => fmt.taxa(v), text: ['mais remarcado', 'menos'] },
    series: [{ type: 'heatmap', data: celulas, name: 'Parcela abaixo do preço cheio' }],
  });
}
