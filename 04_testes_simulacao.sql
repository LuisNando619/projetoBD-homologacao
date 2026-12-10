-- ============================================================================
-- PASSO 4: SIMULAÇÃO DE VENDAS E CONSULTA ANALÍTICA (TESTE NO DBEAVER)
-- ============================================================================

-- ----------------------------------------------------------------------------
-- PARTE A: EXECUTE ESTES INSERTS CONECTADO NO BANCO 'db_producao'
-- (Dispara automaticamente as Triggers para o 'db_homologacao')
-- ----------------------------------------------------------------------------
INSERT INTO clientes (nome, cidade, estado) VALUES 
('Ana Silva', 'João Pessoa', 'PB'),
('Carlos Souza', 'Cabedelo', 'PB'),
('Mariana Lima', 'Recife', 'PE');

INSERT INTO produtos (nome_produto, categoria, preco_unitario) VALUES 
('Notebook Pro', 'Eletrônicos', 4500.00),
('Mouse Sem Fio', 'Acessórios', 120.00),
('Monitor 24pol', 'Eletrônicos', 950.00);

INSERT INTO pedidos (id_cliente, data_pedido, status) VALUES 
(1, '2026-12-08', 'Concluido'),
(2, '2026-12-08', 'Concluido'),
(3, '2026-12-09', 'Cancelado'); -- Não deve ir para a homologação (filtrado pela View)

INSERT INTO itens_pedido (id_pedido, id_produto, quantidade, valor_total) VALUES 
(1, 1, 1, 4500.00),
(1, 2, 2, 240.00),
(2, 3, 1, 950.00),
(3, 1, 1, 4500.00); -- Ignorado pela View por ser de pedido cancelado

-- ----------------------------------------------------------------------------
-- PARTE B: EXECUTE ESTE SELECT CONECTADO NO BANCO 'db_homologacao'
-- (Valida que os dados chegaram automaticamente no Esquema Estrela)
-- ----------------------------------------------------------------------------
SELECT 
    t.ano,
    t.mes,
    t.trimestre,
    c.nome AS cliente,
    c.cidade,
    c.estado,
    p.categoria,
    p.nome_produto,
    f.quantidade_vendida,
    f.valor_faturado
FROM fato_vendas f
JOIN dim_cliente c ON f.sk_cliente = c.sk_cliente
JOIN dim_produto p ON f.sk_produto = p.sk_produto
JOIN dim_tempo t ON f.sk_tempo = t.sk_tempo;
