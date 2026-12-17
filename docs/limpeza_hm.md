# Limpeza — H&M silver (17/12/2026)

> Para que serve: transformar a bronze (tudo texto) em tabelas tipadas e com significado, sem sumir com nenhuma linha.
> Entrada: `docs/perfil_hm.md` (regras aprovadas na decisão nº 11) e decisões nº 3, 4, 12 a 15.
> Código: `sql/silver/articles.sql`, `customers.sql`, `transactions.sql`; conferência em `sql/silver/conferencia.sql`; parâmetros em `config/limpeza.yaml`.
> Ambiente: Databricks SQL warehouse (Free Edition), via MCP `dbsql`. Gerado com a skill `/limpeza` (modo Databricks).

**Resumo:** as três tabelas passaram sem nenhuma rejeição (0%, limite 1%). Em `transactions`, as 31.788.324 unidades viraram 28.813.419 linhas com `quantidade`, e unidades e valor batem com a bronze em todas as 105 semanas. Toda contagem de regra bateu com o perfil, os órfãos são 0 e uma segunda execução deu tabelas idênticas.

## 1. Reconciliação: bruto = limpo + rejeitado
| tabela | bruto (bronze) | limpo (silver) | rejeitado | % rejeitado | conta fecha? |
|---|---:|---:|---:|---:|---|
| articles | 105.542 linhas | 105.542 linhas | 0 | 0% | ✅ |
| customers | 1.371.980 linhas | 1.371.980 linhas | 0 | 0% | ✅ |
| transactions | 31.788.324 unidades | 28.813.419 linhas · **31.788.324 unidades** (soma de `quantidade`) | 0 | 0% | ✅ |

**Conferência por outro caminho** (`conferencia.sql`, bloco 2): direto da bronze, com `CAST` para DECIMAL próprio, sem reaproveitar o SQL da limpeza, semana a semana.
| medida | bronze | silver + rejeitados | semanas com diferença (de 105) |
|---|---:|---:|---:|
| unidades | 31.788.324 | 31.788.324 | 0 |
| valor (preço × 59.000) | 52.194.112.469 | 52.194.112.469 | 0 |

## 2. Regras aplicadas, linhas afetadas e comparação com o perfil
| tabela | regra (decisão nº 11) | ação | linhas afetadas | perfil | bate? |
|---|---|---|---:|---:|---|
| articles | 1. códigos numéricos → INT (`invalid_number`) | rejeitar (trava) | 0 | 0 | ✅ |
| articles | 2–5. `-1` → `desconhecido`: família de cor / tipo / grupo de produto / estampa / cor / tom | corrigir rótulo | 685 / 121 / 121 / 52 / 28 / 28 | iguais | ✅ |
| articles | 6. `Other`/`Undefined`/`undefined` → `indefinido`: cor / tom / família | corrigir rótulo | 105 / 105 / 105 | iguais | ✅ |
| articles | 7. `departamento_rotulo` = nome · seção | nova coluna | 299 rótulos para 299 códigos | 299 códigos | ✅ (rótulo único por código) |
| articles | 8 e 9. agrupar por código; `detail_desc` nulo fica nulo | manter | — | — | ✅ |
| customers | 10. `fn`, `active`: `1.0` → verdadeiro, vazio → falso | corrigir | 476.930 / 464.404 verdadeiros | 1.371.980 − 895.050 / − 907.576 | ✅ |
| customers | 10. `invalid_flag` (FN/Active com outro valor) | rejeitar (trava) | 0 | 0 | ✅ |
| customers | 11. `None` → `NONE` | corrigir | 2 | 2 | ✅ |
| customers | 12. idade vazia fica vazia, `idade_informada` | manter e sinalizar | 15.861 | 15.861 | ✅ (idade 16 a 99) |
| customers | 13. `cep_suspeito` (> 10.000 clientes, decisão nº 15) | sinalizar | 120.303 (1 código) | 120.303 | ✅ |
| transactions | 14. `t_dat` DATE, `preco_x59000` INT, canal INT, preço > 0 | rejeitar (trava) | 0 | 0 | ✅ |
| transactions | 15. linhas idênticas → `quantidade` | agrupar | 28.813.419 linhas | 28.813.419 distintos | ✅ |
| transactions | 16. `quantidade_atipica` (≥ 6) | sinalizar | 16.927 (máx. 569) | 16.927 · 569 | ✅ |
| transactions | 17. `preco_relativo` até a data (decisão nº 13) | nova coluna | 0 nulos; mín 0,00067, máx 1 | — | ✅ |

**Órfãos na silver** (bloco 4): vendas sem cliente 0, vendas sem peça 0.

## 3. Garantias testadas
- **Trava do limite:** a gravação da final usa `assert_true(% rejeitado ≤ limite)`, ligada ao filtro para o otimizador não descartá-la. Teste: a mesma consulta com limite −1 **falhou** com "rejeicao acima do limite". Ou seja, acima do limite a tabela final não é gravada.
- **Idempotência:** os passos 1 a 4 das três tabelas rodaram duas vezes. Linhas e soma de hash (todas as colunas menos `_processado_em`) idênticas:

| tabela | linhas | soma de hash (1ª = 2ª execução) |
|---|---:|---|
| articles | 105.542 | −912.981.982.520.370.917.667 |
| customers | 1.371.980 | 6.304.269.236.051.555.904.467 |
| transactions | 28.813.419 | −22.819.584.969.887.830.451.998 |

- **Parâmetros:** os valores de `config/limpeza.yaml` (0,01; 6; 10.000; 59.000) são os mesmos dos CTEs `params` dos SQLs.
- Tabelas de passagem (`*_stg`) apagadas. Tabelas `*_rejected` existem e estão vazias.

## 4. E daí?
- **Conclusão:** a silver está pronta para a exploração e para as fontes de candidatas. Nenhuma linha se perdeu: a diferença de linhas em `transactions` (2.974.905) é só a repetição virando `quantidade`.
- **Ação:** daqui em diante, todo trabalho lê de `hm.silver.*`, e a amostra de 10% (decisão nº 10) é tirada da silver.
- **Impacto:** preço inteiro (`preco_x59000`) torna exatos os agrupamentos e as somas de valor do painel.

## 5. Limitações
- `preco_relativo` olha até o próprio dia da venda. É **descritivo**; o modelo recalcula na data de corte (decisão nº 13). Com o maior preço até a data, 51,29% das linhas ficam no maior preço (contra 50,15% usando a base inteira) e p25 = 0,75 (contra 0,72).
- `fn`/`active` falso = "sem marcação"; a leitura "não" é hipótese (pergunta 1 do perfil).
- `age` é tratada como a idade no fim da base (limitação registrada na decisão nº 11).
- O canal segue sem rótulo confirmado (`2` provavelmente online).
- A versão Delta de cada tabela está em `DESCRIBE HISTORY hm.silver.<tabela>`. Ao copiar para relatório, só `version` e `timestamp`.
