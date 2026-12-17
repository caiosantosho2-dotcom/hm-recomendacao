// Painel H&M (fase 5): abas, filtros e quem desenha cada aba. Nenhuma conta de métrica aqui: os números vêm prontos da gold.
import { carregar } from './dados.js';
import { fmt } from './formatar.js';
import * as visao from './abas/visao_geral.js';
import * as sortimento from './abas/sortimento.js';
import * as preco from './abas/preco.js';
import * as recomendacao from './abas/recomendacao.js';

export const estado = { aba: 'visao', periodo: 'ultimas_52s', canal: 'todos', dimensao: 'grupo', ic: 'semana 0' };

const ABAS = {
  visao: { modulo: visao, filtros: true },
  sortimento: { modulo: sortimento, filtros: true },
  preco: { modulo: preco, filtros: true },
  recomendacao: { modulo: recomendacao, filtros: false },
  metodologia: { modulo: null, filtros: false },
};

function erro(id, e) {
  const el = document.getElementById(id);
  if (el) el.innerHTML = `<p class="painel__erro">Não foi possível carregar os dados (${e.message}).</p>`;
  console.error(e);
}

async function desenharAba() {
  const { modulo, filtros } = ABAS[estado.aba];
  document.getElementById('filtros').hidden = !filtros;
  if (!modulo) return;
  try {
    await modulo.desenhar(estado);
  } catch (e) {
    erro(`painel-${estado.aba}`, e);
  }
  window.dispatchEvent(new Event('aba-visivel'));
}

function trocarAba(nome) {
  estado.aba = nome;
  document.querySelectorAll('.aba').forEach((b) => {
    const ativa = b.id === `aba-${nome}`;
    b.setAttribute('aria-selected', String(ativa));
    b.tabIndex = ativa ? 0 : -1;
  });
  document.querySelectorAll('.aba-painel').forEach((p) => { p.hidden = p.id !== `painel-${nome}`; });
  history.replaceState(null, '', `#${nome}`);
  desenharAba();
}

/** Liga um grupo de botões que funciona como escolha única (aria-pressed). */
function grupo(seletor, atributo, chave) {
  document.querySelectorAll(seletor).forEach((botao) => {
    botao.addEventListener('click', () => {
      document.querySelectorAll(seletor).forEach((b) => b.setAttribute('aria-pressed', String(b === botao)));
      estado[chave] = botao.dataset[atributo];
      desenharAba();
    });
  });
}

function iniciar() {
  document.querySelectorAll('.aba').forEach((b) => b.addEventListener('click', () => trocarAba(b.id.replace('aba-', ''))));
  document.querySelector('.abas').addEventListener('keydown', (ev) => {
    if (!['ArrowRight', 'ArrowLeft'].includes(ev.key)) return;
    const nomes = Object.keys(ABAS);
    const i = nomes.indexOf(estado.aba) + (ev.key === 'ArrowRight' ? 1 : -1);
    const nome = nomes[(i + nomes.length) % nomes.length];
    trocarAba(nome);
    document.getElementById(`aba-${nome}`).focus();
  });
  grupo('[data-periodo]', 'periodo', 'periodo');
  grupo('[data-canal]', 'canal', 'canal');
  grupo('[data-dimensao]', 'dimensao', 'dimensao');
  grupo('[data-ic]', 'ic', 'ic');

  carregar('manifest').then((m) => {
    const quando = fmt.data(m.gerado_em.slice(0, 10));
    document.getElementById('periodo-base').textContent = `Base: 20/09/2018 a 22/09/2020 · dados exportados em ${quando}`;
    document.getElementById('manifest-nota').textContent =
      `Dados exportados em ${quando} (commit ${m.commit}, contrato ${m.versao_contrato}), lidos das tabelas hm.gold.*.`;
  }).catch((e) => console.error(e));

  const inicial = location.hash.replace('#', '');
  trocarAba(ABAS[inicial] ? inicial : 'visao');
}

iniciar();
