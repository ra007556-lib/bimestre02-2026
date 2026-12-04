/* =====================================================================
   TRABALHO PRÁTICO 01 - Gestão de Banco de Dados (PostgreSQL)
   TRIGGER + LOG DA TABELA equipamentos  ("TrilhaCerta")
   Aluno: Kauã Cesar da Silva        RA: 007556
   ---------------------------------------------------------------------
   TABELA ESCOLHIDA: equipamentos

   JUSTIFICATIVA
   É a tabela mais sensível do negócio: o preço da diária e o estoque
   mudam com frequência e afetam diretamente o faturamento da loja.
   Ter um histórico de quem alterou preço, estoque ou status (e quando)
   permite auditar mudanças e investigar erros.

   COMO USAR: execute DEPOIS do script_trabalho01.sql.
   ===================================================================== */

-- ---------------------------------------------------------------------
-- 0. LIMPEZA (permite executar várias vezes)
-- ---------------------------------------------------------------------
DROP TRIGGER  IF EXISTS trg_log_equipamentos ON equipamentos;
DROP FUNCTION IF EXISTS fn_log_equipamentos() CASCADE;
DROP TABLE    IF EXISTS log_equipamentos CASCADE;

-- ---------------------------------------------------------------------
-- 1. TABELA DE LOG
/* Objetivo: guardar o histórico de INSERT, UPDATE e DELETE feitos na
   tabela equipamentos.
   Finalidade: saber quem mudou o quê e quando. Guarda os valores
   antigos e novos de preço, estoque e status. O nome do equipamento é
   copiado para o log para continuar identificável mesmo após exclusão.
   Não há FK para equipamentos de propósito: o log deve sobreviver à
   exclusão do registro original. */
-- ---------------------------------------------------------------------
CREATE TABLE log_equipamentos (
    id_log              SERIAL        PRIMARY KEY,
    id_equipamento      INTEGER       NOT NULL,
    nome_equipamento    VARCHAR(100)  NOT NULL,
    operacao            VARCHAR(10)   NOT NULL,
    valor_diaria_antigo NUMERIC(8,2),
    valor_diaria_novo   NUMERIC(8,2),
    qtd_estoque_antigo  INTEGER,
    qtd_estoque_novo    INTEGER,
    status_antigo       VARCHAR(15),
    status_novo         VARCHAR(15),
    usuario             VARCHAR(100)  NOT NULL DEFAULT CURRENT_USER,
    data_hora           TIMESTAMP     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT ck_logequip_operacao CHECK (operacao IN ('INSERT','UPDATE','DELETE'))
);

-- ---------------------------------------------------------------------
-- 2. FUNÇÃO DA TRIGGER
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_log_equipamentos()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        INSERT INTO log_equipamentos
            (id_equipamento, nome_equipamento, operacao,
             valor_diaria_novo, qtd_estoque_novo, status_novo)
        VALUES
            (NEW.id_equipamento, NEW.nome, 'INSERT',
             NEW.valor_diaria, NEW.qtd_estoque, NEW.status);

    ELSIF TG_OP = 'UPDATE' THEN
        -- só registra se preço, estoque ou status realmente mudaram
        IF NEW.valor_diaria IS DISTINCT FROM OLD.valor_diaria
           OR NEW.qtd_estoque IS DISTINCT FROM OLD.qtd_estoque
           OR NEW.status      IS DISTINCT FROM OLD.status THEN
            INSERT INTO log_equipamentos
                (id_equipamento, nome_equipamento, operacao,
                 valor_diaria_antigo, valor_diaria_novo,
                 qtd_estoque_antigo,  qtd_estoque_novo,
                 status_antigo,       status_novo)
            VALUES
                (NEW.id_equipamento, NEW.nome, 'UPDATE',
                 OLD.valor_diaria, NEW.valor_diaria,
                 OLD.qtd_estoque,  NEW.qtd_estoque,
                 OLD.status,       NEW.status);
        END IF;

    ELSIF TG_OP = 'DELETE' THEN
        INSERT INTO log_equipamentos
            (id_equipamento, nome_equipamento, operacao,
             valor_diaria_antigo, qtd_estoque_antigo, status_antigo)
        VALUES
            (OLD.id_equipamento, OLD.nome, 'DELETE',
             OLD.valor_diaria, OLD.qtd_estoque, OLD.status);
    END IF;

    RETURN NULL;  -- trigger AFTER: o retorno é ignorado
END;
$$;

-- ---------------------------------------------------------------------
-- 3. TRIGGER
-- ---------------------------------------------------------------------
CREATE TRIGGER trg_log_equipamentos
AFTER INSERT OR UPDATE OR DELETE ON equipamentos
FOR EACH ROW EXECUTE FUNCTION fn_log_equipamentos();

-- ---------------------------------------------------------------------
-- 4. TESTES (os dados voltam ao estado original no final)
-- ---------------------------------------------------------------------

-- 4.1 INSERT: novo equipamento
INSERT INTO equipamentos (id_categoria, nome, marca, valor_diaria, qtd_estoque, status)
VALUES (5, 'Lampião a gás', 'Nautika', 14.00, 4, 'DISPONIVEL');

-- 4.2 UPDATE: reajuste de preço da barraca Iglu (id 1)
UPDATE equipamentos SET valor_diaria = 49.90 WHERE id_equipamento = 1;

-- 4.3 UPDATE: baixa de estoque e mudança de status do saco de dormir (id 3)
UPDATE equipamentos SET qtd_estoque = 0, status = 'MANUTENCAO' WHERE id_equipamento = 3;

-- 4.4 UPDATE sem mudança relevante (NÃO deve gerar log)
UPDATE equipamentos SET marca = 'Nautika' WHERE id_equipamento = 1;

-- 4.5 DELETE: remove o equipamento de teste
DELETE FROM equipamentos WHERE nome = 'Lampião a gás';

-- 4.6 Reverte as alterações de teste (também ficam registradas no log)
UPDATE equipamentos SET valor_diaria = 45.00 WHERE id_equipamento = 1;
UPDATE equipamentos SET qtd_estoque = 8, status = 'DISPONIVEL' WHERE id_equipamento = 3;

-- ---------------------------------------------------------------------
-- 5. CONSULTAS NO LOG
-- ---------------------------------------------------------------------

-- 5.1 Histórico completo (mais recente primeiro)
SELECT id_log, data_hora, usuario, operacao, id_equipamento, nome_equipamento,
       valor_diaria_antigo, valor_diaria_novo,
       qtd_estoque_antigo,  qtd_estoque_novo,
       status_antigo,       status_novo
FROM   log_equipamentos
ORDER  BY id_log DESC;

-- 5.2 Somente alterações de preço
SELECT data_hora, nome_equipamento, valor_diaria_antigo, valor_diaria_novo,
       (valor_diaria_novo - valor_diaria_antigo) AS diferenca
FROM   log_equipamentos
WHERE  operacao = 'UPDATE'
  AND  valor_diaria_antigo IS DISTINCT FROM valor_diaria_novo
ORDER  BY data_hora;

-- 5.3 Quantidade de operações por tipo
SELECT operacao, COUNT(*) AS qtd
FROM   log_equipamentos
GROUP  BY operacao
ORDER  BY operacao;

-- FIM DO SCRIPT
