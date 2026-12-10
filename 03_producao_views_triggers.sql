-- ============================================================================
-- PASSO 3: BANCO DE PRODUÇÃO + FDW + VIEWS + TRIGGERS (ETL EM TEMPO REAL)
-- Instruções no DBeaver:
-- 1. Conecte-se ao banco 'db_producao'.
-- 2. IMPORTANTE: Ajuste a senha na linha do 'CREATE USER MAPPING' caso a senha
--    do seu usuário PostgreSQL local seja diferente de 'postgres'.
-- 3. Execute o script completo (Alt+X).
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. TABELAS TRANSACIONAIS (OLTP - PRODUÇÃO)
-- ----------------------------------------------------------------------------
CREATE TABLE clientes (
    id_cliente SERIAL PRIMARY KEY,
    nome VARCHAR(100) NOT NULL,
    cidade VARCHAR(50),
    estado CHAR(2)
);

CREATE TABLE produtos (
    id_produto SERIAL PRIMARY KEY,
    nome_produto VARCHAR(100) NOT NULL,
    categoria VARCHAR(50),
    preco_unitario NUMERIC(10, 2) NOT NULL
);

CREATE TABLE pedidos (
    id_pedido SERIAL PRIMARY KEY,
    id_cliente INT REFERENCES clientes(id_cliente),
    data_pedido DATE NOT NULL,
    status VARCHAR(20) DEFAULT 'Concluido'
);

CREATE TABLE itens_pedido (
    id_item SERIAL PRIMARY KEY,
    id_pedido INT REFERENCES pedidos(id_pedido),
    id_produto INT REFERENCES produtos(id_produto),
    quantidade INT NOT NULL,
    valor_total NUMERIC(10, 2) NOT NULL
);

-- ----------------------------------------------------------------------------
-- 2. INTEGRAÇÃO ENTRE BANCOS (FOREIGN DATA WRAPPER - NATIVO POSTGRESQL)
-- ----------------------------------------------------------------------------
CREATE EXTENSION IF NOT EXISTS postgres_fdw;

CREATE SERVER server_homologacao
    FOREIGN DATA WRAPPER postgres_fdw
    OPTIONS (host 'localhost', port '5432', dbname 'db_homologacao');

-- ATENÇÃO: Altere 'postgres' abaixo para a senha do seu PostgreSQL local
CREATE USER MAPPING FOR postgres
    SERVER server_homologacao
    OPTIONS (user 'postgres', password 'postgres');

CREATE SCHEMA fdw_homologacao;
IMPORT FOREIGN SCHEMA public FROM SERVER server_homologacao INTO fdw_homologacao;

-- ----------------------------------------------------------------------------
-- 3. VIEWS DE EXTRAÇÃO E TRANSFORMAÇÃO (ASSUNTO OBRIGATÓRIO)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE VIEW vw_extracao_clientes AS
SELECT 
    id_cliente,
    UPPER(nome) AS nome_padronizado,
    cidade,
    estado
FROM clientes;

CREATE OR REPLACE VIEW vw_extracao_produtos AS
SELECT 
    id_produto,
    nome_produto,
    categoria
FROM produtos;

CREATE OR REPLACE VIEW vw_consolidado_vendas AS
SELECT 
    p.id_pedido,
    p.id_cliente,
    ip.id_produto,
    p.data_pedido,
    ip.quantidade,
    ip.valor_total
FROM pedidos p
INNER JOIN itens_pedido ip ON p.id_pedido = ip.id_pedido
WHERE p.status = 'Concluido';

-- ----------------------------------------------------------------------------
-- 4. TRIGGER FUNCTIONS & TRIGGERS (SEGUNDO ASSUNTO - CARGA AUTOMÁTICA)
-- ----------------------------------------------------------------------------

-- Sincronização da Dimensão Cliente
CREATE OR REPLACE FUNCTION fn_sync_dim_cliente()
RETURNS TRIGGER AS $$
BEGIN
    INSERT INTO fdw_homologacao.dim_cliente (id_cliente_origem, nome, cidade, estado)
    SELECT v.id_cliente, v.nome_padronizado, v.cidade, v.estado
    FROM vw_extracao_clientes v
    WHERE v.id_cliente = NEW.id_cliente
      AND NOT EXISTS (
          SELECT 1 FROM fdw_homologacao.dim_cliente d 
          WHERE d.id_cliente_origem = v.id_cliente
      );
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_sync_dim_cliente
AFTER INSERT ON clientes
FOR EACH ROW EXECUTE FUNCTION fn_sync_dim_cliente();

-- Sincronização da Dimensão Produto
CREATE OR REPLACE FUNCTION fn_sync_dim_produto()
RETURNS TRIGGER AS $$
BEGIN
    INSERT INTO fdw_homologacao.dim_produto (id_produto_origem, nome_produto, categoria)
    SELECT v.id_produto, v.nome_produto, v.categoria
    FROM vw_extracao_produtos v
    WHERE v.id_produto = NEW.id_produto
      AND NOT EXISTS (
          SELECT 1 FROM fdw_homologacao.dim_produto d 
          WHERE d.id_produto_origem = v.id_produto
      );
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_sync_dim_produto
AFTER INSERT ON produtos
FOR EACH ROW EXECUTE FUNCTION fn_sync_dim_produto();

-- Sincronização da Dimensão Tempo e Tabela Fato Vendas
CREATE OR REPLACE FUNCTION fn_sync_fato_vendas()
RETURNS TRIGGER AS $$
DECLARE
    v_data DATE;
    v_id_cliente INT;
    v_sk_cliente INT;
    v_sk_produto INT;
    v_sk_tempo INT;
BEGIN
    SELECT data_pedido, id_cliente INTO v_data, v_id_cliente
    FROM vw_consolidado_vendas
    WHERE id_pedido = NEW.id_pedido AND id_produto = NEW.id_produto
    LIMIT 1;

    -- Só prossegue se o pedido estiver com status 'Concluido' na View
    IF v_data IS NOT NULL THEN
        -- Popula dim_tempo caso a data ainda não exista
        INSERT INTO fdw_homologacao.dim_tempo (data_completa, dia, mes, ano, trimestre)
        SELECT 
            v_data,
            EXTRACT(DAY FROM v_data)::INT,
            EXTRACT(MONTH FROM v_data)::INT,
            EXTRACT(YEAR FROM v_data)::INT,
            EXTRACT(QUARTER FROM v_data)::INT
        WHERE NOT EXISTS (
            SELECT 1 FROM fdw_homologacao.dim_tempo t 
            WHERE t.data_completa = v_data
        );

        -- Recupera Surrogate Keys na Homologação
        SELECT sk_cliente INTO v_sk_cliente FROM fdw_homologacao.dim_cliente WHERE id_cliente_origem = v_id_cliente;
        SELECT sk_produto INTO v_sk_produto FROM fdw_homologacao.dim_produto WHERE id_produto_origem = NEW.id_produto;
        SELECT sk_tempo INTO v_sk_tempo FROM fdw_homologacao.dim_tempo WHERE data_completa = v_data;

        -- Grava fato na Homologação
        INSERT INTO fdw_homologacao.fato_vendas (sk_cliente, sk_produto, sk_tempo, quantidade_vendida, valor_faturado)
        VALUES (v_sk_cliente, v_sk_produto, v_sk_tempo, NEW.quantidade, NEW.valor_total);
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_sync_fato_vendas
AFTER INSERT ON itens_pedido
FOR EACH ROW EXECUTE FUNCTION fn_sync_fato_vendas();
