// Aba 2 · Sortimento: ranking por parcela do valor, quem ganhou ou perdeu espaço e o ciclo de vida da peça.
import { carregar } from '../dados.js';
import { fmt, NOME_CANAL } from '../formatar.js';
import { base, desenhar as grafico, COR } from '../tema.js';

const NOME_DIMENSAO = { grupo: 'grupo', linha: 'linha', departamento: 'departamento', tipo: 'tipo de peça', cor: 'cor' };
const SEMANAS = { ultimas_4s: 4, ultimas_13s: 13, ultimas_26s: 26, ultimas_52s: 52 };
const TOP = 15;
const LADO = 8;

export async function desenhar(estado) {
  const [mix, ciclo] = await Promise.all([carregar('mix'), carregar('ciclo_vida')]);
  const linhas = mix.filter((r) => r.periodo === estado.periodo && r.canal === estado.canal && r.dimensao === estado.dimensao);
  const top = linhas.filter((r) => r.posicao <= TOP).sort((a, b) => a.posicao - b.posicao);
  const parcial = ['departamento', 'tipo'].includes(estado.dimensao);

  document.getElementById('sub-mix').textContent =
    `${NOME_CANAL[estado.canal]}, últimas ${SEMANAS[estado.periodo]} semanas: parcela do valor por ${NOME_DIMENSAO[estado.dimensao]} `
    + `(${Math.min(TOP, top.length)} maiores). Marcador = parcela nas mesmas semanas do ano anterior.`;

  grafico('g-mix', {
    ...base('Parcela do valor por item'),
    tooltip: {
      trigger: 'axis', axisPointer: { type: 'shadow' },
      formatter: (p) => {
        const r = top[p[0].dataIndex];
        return `<strong>${r.item}</strong><br>Parcela: ${fmt.taxa(r.part_valor)} (ano anterior ${fmt.taxa(r.part_valor_aa)})`
          + `<br>Valor: ${fmt.valor(r.valor)} · ${fmt.variacao(r.var_valor_aa)}`;
      },
    },
    legend: { top: 0 },
    grid: { left: 8, right: 48, top: 32, bottom: 8, containLabel: true },
    xAxis: { type: 'value', axisLabel: { formatter: fmt.taxa } },
    yAxis: { type: 'category', inverse: true, data: top.map((r) => r.item), axisLabel: { width: 190, overflow: 'truncate' } },
    series: [
      { name: 'Período', type: 'bar', data: top.map((r) => r.part_valor), color: COR.serie,
        label: { show: true, position: 'right', formatter: (p) => fmt.taxa(p.value), color: COR.textoSecundario } },
      { name: 'Ano anterior', type: 'scatter', data: top.map((r) => r.part_valor_aa), color: COR.anoAnterior,
        symbol: 'rect', symbolSize: [3, 18] },
    ],
  });

  // Ganho e perda de parcela (p.p.), entre os itens exportados com ano anterior
  const comAa = linhas.filter((r) => r.dif_part_valor_aa !== null).sort((a, b) => b.dif_part_valor_aa - a.dif_part_valor_aa);
  const escolhidos = comAa.length <= 2 * LADO ? comAa : [...comAa.slice(0, LADO), ...comAa.slice(-LADO)];
  grafico('g-mix-dif', {
    ...base('Mudança de parcela contra o ano anterior'),
    tooltip: { trigger: 'axis', axisPointer: { type: 'shadow' }, valueFormatter: fmt.pp },
    grid: { left: 8, right: 16, top: parcial ? 28 : 8, bottom: 8, containLabel: true },
    title: parcial ? { show: true, text: `entre os 20 maiores ${NOME_DIMENSAO[estado.dimensao]}s`, textStyle: { fontSize: 13, color: COR.textoMudo, fontWeight: 500 }, left: 0, top: 0 } : { show: false },
    xAxis: { type: 'value', axisLabel: { formatter: fmt.pp } },
    yAxis: { type: 'category', inverse: true, data: escolhidos.map((r) => r.item), axisLabel: { width: 150, overflow: 'truncate' } },
    series: [{
      type: 'bar', name: 'Mudança de parcela',
      data: escolhidos.map((r) => ({ value: r.dif_part_valor_aa, itemStyle: { color: r.dif_part_valor_aa >= 0 ? COR.sobe : COR.desce } })),
    }],
  });

  // Ciclo de vida
  const itens = ['total', ...new Set(ciclo.filter((r) => r.dimensao === 'grupo').map((r) => r.item))];
  const serie = (item, campo) => ciclo.filter((r) => (item === 'total' ? r.dimensao === 'total' : r.dimensao === 'grupo' && r.item === item))
    .sort((a, b) => a.semana_vida - b.semana_vida).map((r) => r[campo]);
  const eixoVida = { type: 'category', name: 'semanas desde a 1ª venda', nameLocation: 'middle', nameGap: 26,
    data: Array.from({ length: 26 }, (_, i) => String(i)), boundaryGap: false };
  grafico('g-ciclo', {
    ...base('Venda acumulada por semana de vida'),
    tooltip: { trigger: 'axis', valueFormatter: fmt.taxa },
    legend: { top: 0, type: 'scroll' },
    grid: { left: 48, right: 16, top: 40, bottom: 40 },
    xAxis: eixoVida,
    yAxis: { type: 'value', min: 0, max: 1, axisLabel: { formatter: fmt.taxa } },
    series: itens.map((item) => ({
      name: item === 'total' ? 'Todas as peças' : item, type: 'line', data: serie(item, 'part_valor_vida_acum'),
      lineStyle: { width: item === 'total' ? 3 : 1.5 },
      ...(item === 'total' ? { color: COR.textoPrimario, z: 5 } : {}),
    })),
  });

  grafico('g-ciclo-abaixo', {
    ...base('Peças ainda vendendo e remarcadas por semana de vida'),
    tooltip: { trigger: 'axis', valueFormatter: fmt.taxa },
    legend: { top: 0 },
    grid: { left: 48, right: 16, top: 40, bottom: 40 },
    xAxis: eixoVida,
    yAxis: { type: 'value', min: 0, max: 1, axisLabel: { formatter: fmt.taxa } },
    series: [
      { name: 'Peças lançadas que ainda vendem', type: 'line', data: serie('total', 'part_artigos_com_venda'), color: COR.serie },
      { name: 'Peças vendidas abaixo do preço cheio', type: 'line', data: serie('total', 'part_pecas_abaixo'), color: COR.categorias[1] },
    ],
  });
}
