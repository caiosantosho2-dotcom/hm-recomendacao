// Aba 4 · Recomendação: lista própria (O0a) contra as 12 mais vendidas (C0), e a lista final O1h (modelo O1 para
// recorrentes, O0a para novos; decisão nº 45) contra a O0a (fases 4 e 6).
import { carregar } from '../dados.js';
import { fmt, NOME_CANAL } from '../formatar.js';
import { base, desenhar as grafico, COR } from '../tema.js';

const NOME_LISTA = {
  O1h: 'O1h · lista final (modelo + regra)', O1: 'O1 · modelo LightGBM', O0a: 'O0a · lista própria', O0b: 'O0b · ordem alternativa', C0: 'C0 · 12 mais vendidas',
  C1: 'C1 · faixa etária', C2: 'C2 · recompra', C3: 'C3 · outra cor', C4: 'C4 · comprou X levou Y',
};
const NOME_CORTE = { total: 'Todos', novo: 'Clientes novos', recorrente: 'Recorrentes', ...NOME_CANAL };
const map = (v) => fmt.decimal(v, 4);

export async function desenhar(estado) {
  const [rec, ic, vendas] = await Promise.all([carregar('recomendacao'), carregar('recomendacao_ic'), carregar('vendas_semana')]);
  const de = (semana, lista, corte) => rec.find((r) => r.semana === semana && r.lista === lista && r.corte === corte);
  const icDe = (periodo, metrica, corte, comparacao = 'O0a − C0') =>
    ic.find((r) => r.periodo === periodo && r.metrica === metrica && r.corte === corte && r.comparacao === comparacao);

  // Destaque
  const o = de(0, 'O0a', 'total');
  const c = de(0, 'C0', 'total');
  const gMap = icDe('semana 0', 'map12', 'total');
  const gAc = icDe('semana 0', 'acerto', 'total');
  const m1 = de(0, 'O1h', 'total');
  const gO1 = icDe('semana 0', 'map12', 'total', 'O1h − O0a');
  const gO1nov = icDe('semanas 2-5', 'map12', 'novo', 'O1 − O0a');
  const casa = (v) => fmt.decimal(v, 1);
  document.getElementById('destaque-rec').innerHTML = `
    <div class="kpi"><p class="kpi__rotulo">MAP@12 no teste final</p>
      <p class="kpi__valor">${map(o.map12)} <span class="nota">contra ${map(c.map12)}</span></p>
      <p class="kpi__variacao"><span class="sobe">+${fmt.decimal(gMap.ganho_relativo_pct, 0)}%</span> sobre as 12 mais vendidas;
      IC 95% da diferença: ${map(gMap.ic_inf)} a ${map(gMap.ic_sup)}</p></div>
    <div class="kpi"><p class="kpi__rotulo">Clientes com pelo menos 1 peça certa</p>
      <p class="kpi__valor">${fmt.pctDireto(o.taxa_acerto)} <span class="nota">contra ${fmt.pctDireto(c.taxa_acerto)}</span></p>
      <p class="kpi__variacao"><span class="sobe">+${casa(gAc.diferenca)} p.p.</span> (IC 95%: ${casa(gAc.ic_inf)} a ${casa(gAc.ic_sup)}),
      ${fmt.decimal(gAc.ganho_relativo_pct, 0)}% mais clientes acertados</p></div>
    <div class="kpi"><p class="kpi__rotulo">Lista final (O1h) sobre a lista própria</p>
      <p class="kpi__valor">${map(m1.map12)} <span class="nota">contra ${map(o.map12)}</span></p>
      <p class="kpi__variacao"><span class="sobe">+${fmt.decimal(gO1.ganho_relativo_pct, 0)}%</span> (IC 95% da diferença: ${map(gO1.ic_inf)} a ${map(gO1.ic_sup)});
      modelo para recorrentes e regra para novos, com quem o modelo perdia (<span class="desce">${fmt.decimal(gO1nov.ganho_relativo_pct, 0)}%</span> nas semanas 2–5)</p></div>`;

  // MAP@12 por lista, semana 0
  const listas = rec.filter((r) => r.semana === 0 && r.corte === 'total').sort((a, b) => b.map12 - a.map12);
  const corLista = (l) => (l === 'O1h' ? COR.textoPrimario : l === 'O0a' ? COR.serie : l === 'C0' ? COR.categorias[1] : COR.secundaria);
  grafico('g-listas', {
    ...base('MAP@12 por lista no teste final'),
    tooltip: { trigger: 'axis', axisPointer: { type: 'shadow' },
      formatter: (p) => { const r = listas[p[0].dataIndex]; return `<strong>${NOME_LISTA[r.lista]}</strong><br>MAP@12: ${map(r.map12)}<br>Acerto: ${fmt.pctDireto(r.taxa_acerto)}`; } },
    grid: { left: 8, right: 56, top: 8, bottom: 8, containLabel: true },
    xAxis: { type: 'value', axisLabel: { formatter: (v) => fmt.decimal(v, 3) } },
    yAxis: { type: 'category', inverse: true, data: listas.map((r) => NOME_LISTA[r.lista]) },
    series: [{ type: 'bar', name: 'MAP@12', data: listas.map((r) => ({ value: r.map12, itemStyle: { color: corLista(r.lista) } })),
      label: { show: true, position: 'right', formatter: (p) => map(p.value), color: COR.textoSecundario } }],
  });

  // Seis semanas
  const dataDe = Object.fromEntries(vendas.filter((r) => r.canal === 'todos').map((r) => [r.semana, r.data_ini]));
  const semanas = [5, 4, 3, 2, 1, 0];
  grafico('g-semanas', {
    ...base('MAP@12 por semana'),
    tooltip: { trigger: 'axis', valueFormatter: map },
    legend: { top: 0 },
    grid: { left: 56, right: 16, top: 36, bottom: 32 },
    xAxis: { type: 'category', data: semanas.map((s) => `${fmt.dataCurta(dataDe[s])}${s === 0 ? ' (teste)' : s === 1 ? ' (valid.)' : ''}`) },
    yAxis: { type: 'value', axisLabel: { formatter: (v) => fmt.decimal(v, 3) } },
    series: ['O1h', 'O0a', 'C0'].map((l) => ({
      name: NOME_LISTA[l], type: 'line', symbol: 'circle', symbolSize: 7, data: semanas.map((s) => de(s, l, 'total')?.map12 ?? null),
      color: l === 'O1h' ? COR.textoPrimario : l === 'O0a' ? COR.serie : COR.categorias[1],
      ...(l === 'C0' ? { lineStyle: { type: 'dashed' } } : {}),
    })),
  });

  // Diferenças com IC (MAP@12)
  const linhasIc = ic.filter((r) => r.periodo === estado.ic && r.metrica === 'map12');
  const rotuloIc = (r) => `${r.comparacao}${r.corte === 'total' ? '' : ` · ${NOME_CORTE[r.corte].toLowerCase()}`}`;
  grafico('g-ic', {
    ...base('Diferença de MAP@12 com intervalo de confiança'),
    tooltip: { trigger: 'item', formatter: (p) => { const r = linhasIc[p.dataIndex]; return `<strong>${rotuloIc(r)}</strong><br>diferença ${map(r.diferenca)}<br>IC 95%: ${map(r.ic_inf)} a ${map(r.ic_sup)}<br>${fmt.contagem(r.clientes)} clientes${r.ganho_relativo_pct === null ? '' : `<br>ganho relativo: +${fmt.decimal(r.ganho_relativo_pct, 0)}%`}`; } },
    grid: { left: 8, right: 24, top: 8, bottom: 32, containLabel: true },
    xAxis: { type: 'value', axisLabel: { formatter: (v) => fmt.decimal(v, 3) } },
    yAxis: { type: 'category', inverse: true, data: linhasIc.map(rotuloIc) },
    series: [{
      type: 'custom', name: 'IC 95%',
      data: linhasIc.map((r, i) => [i, r.ic_inf, r.ic_sup, r.diferenca]),
      encode: { x: [1, 2, 3], y: 0 },
      renderItem: (params, api) => {
        const y = api.value(0);
        const [x0, yc] = api.coord([api.value(1), y]);
        const [x1] = api.coord([api.value(2), y]);
        const [xm] = api.coord([api.value(3), y]);
        const cor = api.value(1) > 0 ? COR.serie : api.value(2) < 0 ? COR.desce : COR.anoAnterior;
        return { type: 'group', children: [
          { type: 'line', shape: { x1: x0, y1: yc, x2: x1, y2: yc }, style: { stroke: cor, lineWidth: 2 } },
          { type: 'line', shape: { x1: x0, y1: yc - 7, x2: x0, y2: yc + 7 }, style: { stroke: cor, lineWidth: 2 } },
          { type: 'line', shape: { x1: x1, y1: yc - 7, x2: x1, y2: yc + 7 }, style: { stroke: cor, lineWidth: 2 } },
          { type: 'circle', shape: { cx: xm, cy: yc, r: 5 }, style: { fill: cor } },
        ] };
      },
    }],
  });

  // Cortes da semana 0
  const cortes = ['novo', 'recorrente', 'canal 1', 'canal 2', 'os dois'];
  grafico('g-cortes', {
    ...base('MAP@12 por tipo de cliente e canal'),
    tooltip: { trigger: 'axis', axisPointer: { type: 'shadow' }, valueFormatter: map },
    legend: { top: 0 },
    grid: { left: 8, right: 16, top: 36, bottom: 8, containLabel: true },
    xAxis: { type: 'category', data: cortes.map((k) => `${NOME_CORTE[k]}\n${fmt.compacto(de(0, 'O0a', k).clientes)} clientes`) },
    yAxis: { type: 'value', axisLabel: { formatter: (v) => fmt.decimal(v, 3) } },
    series: ['O1h', 'O0a', 'C0'].map((l) => ({
      name: NOME_LISTA[l], type: 'bar', data: cortes.map((k) => de(0, l, k).map12),
      color: l === 'O1h' ? COR.textoPrimario : l === 'O0a' ? COR.serie : COR.categorias[1],
    })),
  });
}
