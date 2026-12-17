# Rascunho do post (LinkedIn)

> Rascunho para o Caio reescrever no tom dele (decisão nº 50). Números conferidos com `site/data/recomendacao*.json` em 17/12/2026.
> Antes de postar: trocar o que não soar como você, pôr o link do painel e, se quiser, uma imagem da página do gestor.

---

Na área comercial do varejo, eu via a mesma vitrine para todo mundo: as peças que mais vendem. Neste projeto fui medir quanto se ganha trocando isso por uma lista diferente para cada cliente.

Usei a base pública da H&M no Kaggle: 31,8 milhões de peças vendidas para 1,36 milhão de clientes em dois anos. A pergunta é quais 12 peças cada cliente vai comprar na semana seguinte.

O que fiz, no Databricks gratuito:
- limpei e conferi a base até a conta fechar com o bruto;
- montei as candidatas de cada cliente: o que ele já comprou, outras cores das mesmas peças, o que costuma ser comprado junto e as mais vendidas da faixa etária dele;
- ordenei primeiro por uma regra simples e depois com um modelo (LightGBM);
- testei sempre em semanas que o modelo não tinha visto, com margem de erro.

Resultado na última semana da base: com as 12 mais vendidas, 6,4% dos clientes que compraram tinham pelo menos 1 peça certa na lista. Com a lista própria, 12,7%. A cada 100 mil clientes, uns 6 mil a mais.

O que mais me ensinou foi um resultado ruim. O modelo ganhava da regra no geral, mas era pior com cliente novo, que chega sem histórico. A lista final usa o modelo só para quem já comprou e a regra para quem é novo, e essa escolha foi feita antes de olhar o teste.

O que isso não prova: que a lista aumenta a venda. Para isso é preciso um piloto com grupo de controle, e deixei descrito como faria.

Painel e código: [link]

#dados #varejo #python #databricks
