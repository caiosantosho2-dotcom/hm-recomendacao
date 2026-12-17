// Origem: retail-bi-dashboard/site/js/charts/tema.js (painel Dunnhumby v4.3), adaptado na fase 5 (decisão nº 38).
// Mudou: sem cores de segmento; paleta de séries própria (canais e grupos); sem quebra de rótulo medida.
export const cssVar = (nome) => getComputedStyle(document.documentElement).getPropertyValue(nome).trim();
const px = (nome) => parseFloat(cssVar(nome));

export const COR = {
  serie: cssVar('--data-primaria'),
  secundaria: cssVar('--data-secundaria'),
  anoAnterior: cssVar('--data-anterior'),
  textoPrimario: cssVar('--text-primary'),
  textoSecundario: cssVar('--text-secondary'),
  textoMudo: cssVar('--text-muted'),
  superficie: cssVar('--surface-panel'),
  sombreado: cssVar('--surface-raised'),
  destaqueSuave: cssVar('--surface-soft'),
  grade: cssVar('--grid'),
  eixo: cssVar('--axis'),
  sobe: cssVar('--status-good'),
  desce: cssVar('--status-critical'),
  // Séries categóricas (grupos, listas): primária, coral, rosa, cinza escuro, lavanda. Todas com 3:1 no branco.
  categorias: ['--data-primaria', '--seg-regulares', '--seg-esporadicos', '--seg-em-pausa', '--data-secundaria'].map(cssVar),
  sequencial: ['--seq-1', '--seq-2', '--seq-3', '--seq-4', '--seq-5', '--seq-6'].map(cssVar),
};
// Canais: loja na cor coral, online na primária, total em cinza escuro.
export const COR_CANAL = { 'canal 1': cssVar('--seg-regulares'), 'canal 2': cssVar('--data-primaria'), todos: cssVar('--seg-em-pausa') };

export const FONTE = {
  familia: cssVar('--font-ui'),
  eixo: px('--chart-fs-axis'),
  rotulo: px('--chart-fs-label'),
  legenda: px('--chart-fs-legend'),
  tooltip: px('--chart-fs-tooltip'),
  peso: Number(cssVar('--fw-body')),
  pesoForte: Number(cssVar('--fw-strong')),
};

const NOME_TEMA = 'hm-claro';
const eixo = () => ({
  axisLine: { lineStyle: { color: COR.eixo } },
  axisTick: { show: false },
  axisLabel: { color: COR.textoMudo, fontSize: FONTE.eixo, fontWeight: FONTE.peso },
  nameTextStyle: { color: COR.textoMudo, fontSize: FONTE.eixo },
  splitLine: { lineStyle: { color: COR.grade } },
});

function registrarTema() {
  echarts.registerTheme(NOME_TEMA, {
    color: COR.categorias,
    backgroundColor: 'transparent',
    textStyle: { color: COR.textoSecundario, fontFamily: FONTE.familia, fontSize: FONTE.rotulo, fontWeight: FONTE.peso },
    legend: { textStyle: { color: COR.textoSecundario, fontSize: FONTE.legenda }, icon: 'circle', itemWidth: 10, itemHeight: 10 },
    tooltip: {
      backgroundColor: COR.superficie,
      borderColor: cssVar('--border'),
      textStyle: { color: COR.textoPrimario, fontSize: FONTE.tooltip },
    },
    categoryAxis: eixo(),
    valueAxis: eixo(),
    timeAxis: eixo(),
    line: { lineStyle: { width: 2 }, symbol: 'none' },
    bar: { barMaxWidth: 28 },
  });
}

/** Opções comuns: título só para leitor de tela e aria ligado. */
export function base(titulo) {
  return { title: { text: titulo, show: false }, aria: { enabled: true }, animationDuration: 300 };
}

const graficos = new Map();
/** Um gráfico por elemento; desenhar de novo reaproveita a instância. */
export function desenhar(id, opcoes) {
  const el = document.getElementById(id);
  let g = graficos.get(id);
  if (!g || g.isDisposed()) {
    g = echarts.init(el, NOME_TEMA, { renderer: 'canvas' });
    graficos.set(id, g);
  }
  g.setOption(opcoes, { notMerge: true });
  return g;
}

let temporizador;
const redimensionar = () => graficos.forEach((g) => { if (!g.isDisposed() && g.getDom().offsetParent) g.resize(); });
window.addEventListener('resize', () => { clearTimeout(temporizador); temporizador = setTimeout(redimensionar, 150); });
window.addEventListener('aba-visivel', () => requestAnimationFrame(redimensionar));

if (typeof echarts !== 'undefined') registrarTema();
else console.warn('ECharts não carregou: tema não registrado.');
