// Origem: retail-bi-dashboard/site/js/dados.js (painel Dunnhumby v4.3), simplificado na fase 5 (decisão nº 38).
// Carrega cada JSON de site/data uma vez; falha passageira (5xx ou rede) tem mais uma tentativa.
const cache = new Map();
const TENTATIVAS = 2;
const ESPERA_MS = 800;

async function buscar(nome) {
  for (let tentativa = 1; ; tentativa += 1) {
    let resposta = null;
    try {
      resposta = await fetch(`data/${nome}.json`);
    } catch (erro) {
      if (tentativa >= TENTATIVAS) throw erro;
    }
    if (resposta?.ok) return resposta.json();
    if (resposta && (resposta.status < 500 || tentativa >= TENTATIVAS)) throw new Error(`data/${nome}.json: HTTP ${resposta.status}`);
    await new Promise((pronto) => { setTimeout(pronto, ESPERA_MS); });
  }
}

export function carregar(nome) {
  if (!cache.has(nome)) {
    const promessa = buscar(nome);
    promessa.catch(() => { if (cache.get(nome) === promessa) cache.delete(nome); });
    cache.set(nome, promessa);
  }
  return cache.get(nome);
}
