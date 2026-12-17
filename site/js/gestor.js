// Página do gestor (fase 7, decisão nº 46): lê recomendacao.json e recomendacao_ic.json, nada novo.
// Única conta aqui: diferença em p.p. × 1.000 = clientes a mais por 100 mil compradores (mudança de escala).
import { carregar } from './dados.js';
import { fmt } from './formatar.js';
import { base, desenhar as grafico, COR } from './tema.js';

const POR_100_MIL = 1000; // 1 p.p. de 100 mil = 1.000 clientes
const SEMANAS = [5, 4, 3, 2, 0];
const LISTAS = { O1h: 'Lista personalizada', C0: '12 mais vendidas' };
const pp = (v) => fmt.decimal(v, 1);
// Contagem arredondada à centena: o número é uma estimativa e a centena já mostra a ordem de grandeza.
const clientes = (difPp) => fmt.contagem(Math.round((difPp * POR_100_MIL) / 100) * 100);

async function desenhar() {
  const [rec, ic, vendas] = await Promise.all([carregar('recomendacao'), carregar('recomendacao_ic'), carregar('vendas_semana')]);
  const de = (semana, lista) => rec.find((r) => r.semana === semana && r.lista === lista && r.corte === 'total');
  const icDe = (periodo, metrica) =>
    ic.find((r) => r.periodo === periodo && r.comparacao === 'O1h − C0' && r.metrica === metrica && r.corte === 'total');

  const o = de(0, 'O1h');
  const c = de(0, 'C0');
  const g0 = icDe('semana 0', 'acerto');
  const g25 = icDe('semanas 2-5', 'acerto');
  document.getElementById('destaque-gestor').innerHTML = `
    <div class="kpi"><p class="kpi__rotulo">Clientes com pelo menos 1 peça certa</p>
      <p class="kpi__valor">${fmt.pctDireto(o.taxa_acerto)} <span class="nota">contra ${fmt.pctDireto(c.taxa_acerto)} das 12 mais vendidas</span></p>
      <p class="kpi__variacao">Última semana da base (16 a 22/09/2020), ${fmt.contagem(o.clientes)} clientes que compraram</p></div>
    <div class="kpi"><p class="kpi__rotulo">A cada 100 mil clientes que compram</p>
      <p class="kpi__valor"><span class="sobe">+${clientes(g0.diferenca)}</span> <span class="nota">com peça certa</span></p>
      <p class="kpi__variacao">Cenário conservador: +${clientes(g0.ic_inf)} (limite inferior do intervalo de 95%, ${pp(g0.ic_inf)} a ${pp(g0.ic_sup)} p.p.)</p></div>
    <div class="kpi"><p class="kpi__rotulo">Nas 4 semanas de teste anteriores</p>
      <p class="kpi__valor"><span class="sobe">+${clientes(g25.diferenca)}</span> <span class="nota">por 100 mil</span></p>
      <p class="kpi__variacao">Intervalo de 95%: +${clientes(g25.ic_inf)} a +${clientes(g25.ic_sup)}; o ganho não depende de uma semana boa</p></div>`;

  const dataDe = Object.fromEntries(vendas.filter((r) => r.canal === 'todos').map((r) => [r.semana, r.data_ini]));
  grafico('g-gestor-semanas', {
    ...base('Clientes com pelo menos 1 peça certa por semana'),
    tooltip: { trigger: 'axis', axisPointer: { type: 'shadow' }, valueFormatter: (v) => fmt.pctDireto(v) },
    legend: { top: 0 },
    grid: { left: 8, right: 16, top: 36, bottom: 8, containLabel: true },
    xAxis: { type: 'category', data: SEMANAS.map((s) => `${fmt.dataCurta(dataDe[s])}${s === 0 ? ' (última)' : ''}`) },
    yAxis: { type: 'value', axisLabel: { formatter: (v) => `${v}%` } },
    series: Object.entries(LISTAS).map(([l, nome]) => ({
      name: nome, type: 'bar', data: SEMANAS.map((s) => de(s, l).taxa_acerto),
      color: l === 'O1h' ? COR.serie : COR.anoAnterior,
      label: { show: true, position: 'top', formatter: (p) => fmt.pctDireto(p.value, 0), color: COR.textoSecundario },
    })),
  });

  const m = await carregar('manifest');
  document.getElementById('manifest-nota').textContent =
    `Fonte: tabelas hm.gold.avaliacao e hm.gold.avaliacao_ic (Databricks), exportadas em ${fmt.data(m.gerado_em.slice(0, 10))}, commit ${m.commit}. `
    + 'Intervalos por bootstrap por cliente (200 réplicas). Detalhes na aba Recomendação e na Metodologia do painel.';
}

desenhar().catch((e) => {
  document.getElementById('destaque-gestor').innerHTML = `<p class="painel__erro">Não foi possível carregar os dados (${e.message}).</p>`;
  console.error(e);
});
window.addEventListener('resize', () => {
  const g = echarts.getInstanceByDom(document.getElementById('g-gestor-semanas'));
  if (g) g.resize();
});
