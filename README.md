# Modelagem Dimensional entre Bancos de Dados (Produção e Homologação)

Projeto desenvolvido como entrega para a segunda nota da disciplina **Banco de Dados 2**, implementando um pipeline de **ETL em tempo real (Near Real-Time)** entre um ambiente transacional (OLTP) e um Data Mart dimensional (OLAP) no **PostgreSQL**.

## Integrantes
* **[Nome Completo do Integrante 1]**
* **[Nome Completo do Integrante 2]** *(remover se for individual)*

**Instituição:** [Nome da Faculdade/Universidade]  
**Disciplina:** Banco de Dados 2  
**SGBD:** PostgreSQL (testado via DBeaver)

---

## Arquitetura da Solução

O projeto divide a operação em dois bancos de dados independentes dentro do PostgreSQL, conectados nativamente através da extensão **`postgres_fdw` (Foreign Data Wrapper)**:

1. **`db_producao` (Ambiente Transacional / OLTP):**
   * Estrutura normalizada (`clientes`, `produtos`, `pedidos`, `itens_pedido`).
   * Contém **Views** responsáveis pela extração, limpeza e filtro das regras de negócio.
   * Contém **Trigger Functions** e **Triggers** (`AFTER INSERT`) que replicam automaticamente os novos dados para o ambiente dimensional.

2. **`db_homologacao` (Ambiente Dimensional / OLAP - Star Schema):**
   * Estrutura em **Esquema Estrela (Star Schema)** voltada para consultas analíticas.
   * **Tabela Fato:** `fato_vendas` (granularidade no nível de item de pedido, armazenando `quantidade_vendida` e `valor_faturado`).
   * **Tabelas Dimensão:** `dim_cliente`, `dim_produto` e `dim_tempo` (utilizando *Surrogate Keys* `sk_*` desacopladas das chaves naturais da produção).

---

## Conceitos de Banco de Dados 2 Aplicados

* **Views (Requisito Obrigatório):**
  * `vw_extracao_clientes`: Padroniza nomes em caixa alta (`UPPER`) antes da carga dimensional.
  * `vw_extracao_produtos`: Isola os atributos descritivos do catálogo de produtos.
  * `vw_consolidado_vendas`: Realiza o `INNER JOIN` entre pedidos e itens, filtrando apenas vendas com `status = 'Concluido'` para evitar que pedidos pendentes ou cancelados contaminem os indicadores.
* **Triggers e Trigger Functions (PL/pgSQL):**
  * `trg_sync_dim_cliente` / `fn_sync_dim_cliente()`: Sincroniza novos clientes na `dim_cliente` evitando duplicidades.
  * `trg_sync_dim_produto` / `fn_sync_dim_produto()`: Sincroniza novos produtos na `dim_produto`.
  * `trg_sync_fato_vendas` / `fn_sync_fato_vendas()`: Popula dinamicamente a `dim_tempo` (extraindo dia, mês, ano e trimestre), recupera as *Surrogate Keys* correspondentes e grava o registro consolidado na `fato_vendas`.
* **Foreign Data Wrapper (`postgres_fdw`):**
  * Mapeia o schema `public` do `db_homologacao` dentro do `db_producao` (`fdw_homologacao`), permitindo transações diretas entre os dois bancos de dados.

---

## Estrutura do Repositório

```text
├── README.md                          # Documentação do projeto
├── 01_criar_bancos.sql                # Criação dos bancos db_producao e db_homologacao
├── 02_homologacao_dimensional.sql     # Criação das tabelas Dimensão e Fato (Star Schema)
├── 03_producao_views_triggers.sql     # Tabelas OLTP, configuração postgres_fdw, Views e Triggers
└── 04_testes_simulacao.sql            # Massa de dados de teste e consulta analítica (OLAP)
```

---

## Como Executar no DBeaver (Passo a Passo)

> **⚠️ ATENÇÃO ANTES DE EXECUTAR O ARQUIVO `03`:**  
> No arquivo `03_producao_views_triggers.sql`, localize o comando `CREATE USER MAPPING` e altere `password 'postgres'` para a senha da sua instância local do PostgreSQL, caso seja diferente.

### 1. Criar os dois bancos de dados (`01_criar_bancos.sql`)
* Abra um Editor SQL conectado ao banco padrão (`postgres`).
* No PostgreSQL, comandos `CREATE DATABASE` devem ser executados **uma linha por vez** (fora de blocos de transação):
  1. Selecione `CREATE DATABASE db_producao;` e pressione **`Ctrl + Enter`**.
  2. Selecione `CREATE DATABASE db_homologacao;` e pressione **`Ctrl + Enter`**.
* *Dica no DBeaver:* Caso os novos bancos não apareçam no menu lateral esquerdo, clique com o botão direito na conexão -> **Edit Connection** -> aba **PostgreSQL** -> marque **"Show all databases"** e atualize (`F5`).

### 2. Criar o Banco Dimensional (`02_homologacao_dimensional.sql`)
* Na barra superior do Editor SQL, altere o banco ativo para **`db_homologacao`**.
* Execute o script completo (`Alt + X`) para criar `dim_cliente`, `dim_produto`, `dim_tempo` e `fato_vendas`.

### 3. Configurar Produção, Views e Triggers (`03_producao_views_triggers.sql`)
* Na barra superior do Editor SQL, altere o banco ativo para **`db_producao`**.
* Ajuste a senha no `CREATE USER MAPPING` (se necessário) e execute o script completo (`Alt + X`).

### 4. Validar a Integração (`04_testes_simulacao.sql`)
* Com o Editor SQL conectado ao **`db_producao`**, execute o bloco de `INSERT`s para simular clientes, produtos e vendas.
* Altere a conexão do Editor SQL para **`db_homologacao`** e execute a consulta analítica `SELECT` ao final do arquivo para confirmar que os dados foram transformados e carregados automaticamente no esquema estrela.
