-- =====================================================================
-- testes/dia2_constraints.sql
-- Testa cada constraint do 01_schema.sql: casos que DEVEM passar e casos
-- que DEVEM dar erro. Tudo roda dentro de uma transação desfeita no final
-- (ROLLBACK), então o banco continua vazio depois do teste.
-- Uso:  psql -U postgres -d reservas -f testes\dia2_constraints.sql
-- =====================================================================

-- ON_ERROR_ROLLBACK: cada comando ganha um "ponto de salvamento" automático.
-- Se um comando der erro, só ele é desfeito e o teste continua.
\set ON_ERROR_ROLLBACK on
\set VERBOSITY default
BEGIN;

\echo '============ DADOS VÁLIDOS (devem passar) ============'
INSERT INTO usuario (nome, email, tipo) VALUES
  ('Ana Souza',   'ana.souza@facul.edu',   'ALUNO'),
  ('Carlos Lima', 'carlos.lima@facul.edu', 'PROFESSOR'),
  ('João Reis',   'joao.reis@facul.edu',   'TECNICO');
INSERT INTO sala (codigo, nome, tipo, capacidade) VALUES
  ('LAB-01',  'Laboratório de Informática 1', 'LABORATORIO', 30),
  ('SALA-03', 'Sala de Aula 3',               'SALA_AULA',   45),
  ('AUD-01',  'Auditório Principal',          'AUDITORIO',  200);
INSERT INTO recurso (nome) VALUES ('Projetor'), ('Computador');
INSERT INTO sala_recurso (sala_id, recurso_id, quantidade) VALUES
  (1, 1, 1), (1, 2, 30), (2, 1, 1), (3, 1, 2);
-- 2026-12-07 é uma segunda-feira
INSERT INTO reserva (usuario_id, sala_id, periodo, num_pessoas, motivo) VALUES
  (2, 1, '[2026-12-07 08:00, 2026-12-07 10:00)', 28, 'Aula de BD');
SELECT u.nome, s.codigo, r.periodo, r.status
  FROM reserva r JOIN usuario u USING (usuario_id) JOIN sala s USING (sala_id);

\echo ''
\echo '============ DOMAIN email ============'
\echo '--- T01: e-mail com maiúscula (deve FALHAR: ck_email_formato)'
INSERT INTO usuario (nome, email, tipo) VALUES ('Bia', 'Bia@facul.edu', 'ALUNO');
\echo '--- T02: e-mail sem @ (deve FALHAR: ck_email_formato)'
INSERT INTO usuario (nome, email, tipo) VALUES ('Bia', 'bia.facul.edu', 'ALUNO');

\echo ''
\echo '============ UNIQUE / ENUM / CHECK em usuario ============'
\echo '--- T03: e-mail repetido (deve FALHAR: uq_usuario_email)'
INSERT INTO usuario (nome, email, tipo) VALUES ('Outra Ana', 'ana.souza@facul.edu', 'ALUNO');
\echo '--- T04: tipo fora do ENUM (deve FALHAR: valor inválido para tipo_usuario)'
INSERT INTO usuario (nome, email, tipo) VALUES ('Dir', 'dir@facul.edu', 'DIRETOR');
\echo '--- T05: nome só com espaços (deve FALHAR: ck_usuario_nome)'
INSERT INTO usuario (nome, email, tipo) VALUES ('   ', 'vazio@facul.edu', 'ALUNO');
\echo '--- T06: nome ausente (deve FALHAR: NOT NULL)'
INSERT INTO usuario (email, tipo) VALUES ('semnome@facul.edu', 'ALUNO');
\echo '--- T07: tentar escolher o id na mão (deve FALHAR: GENERATED ALWAYS)'
INSERT INTO usuario (usuario_id, nome, email, tipo) VALUES (99, 'X', 'x@facul.edu', 'ALUNO');

\echo ''
\echo '============ CHECK em sala ============'
\echo '--- T08: código fora do padrão LETRAS-NN (deve FALHAR: ck_sala_codigo)'
INSERT INTO sala (codigo, nome, tipo, capacidade) VALUES ('lab 1', 'Lab', 'LABORATORIO', 20);
\echo '--- T09: capacidade 0 (deve FALHAR: ck_sala_capacidade)'
INSERT INTO sala (codigo, nome, tipo, capacidade) VALUES ('LAB-09', 'Lab 9', 'LABORATORIO', 0);
\echo '--- T10: código repetido (deve FALHAR: uq_sala_codigo)'
INSERT INTO sala (codigo, nome, tipo, capacidade) VALUES ('LAB-01', 'Outro', 'LABORATORIO', 20);

\echo ''
\echo '============ sala_recurso (N:N) ============'
\echo '--- T11: mesmo par sala+recurso duas vezes (deve FALHAR: pk_sala_recurso)'
INSERT INTO sala_recurso (sala_id, recurso_id) VALUES (1, 1);
\echo '--- T12: recurso que não existe (deve FALHAR: fk_sala_recurso_recurso)'
INSERT INTO sala_recurso (sala_id, recurso_id) VALUES (1, 999);
\echo '--- T13: quantidade 0 (deve FALHAR: ck_sala_recurso_quantidade)'
INSERT INTO sala_recurso (sala_id, recurso_id, quantidade) VALUES (2, 2, 0);

\echo ''
\echo '============ CHECKs de horário em reserva ============'
\echo '--- T14: começa 14:30 (deve FALHAR: ck_reserva_horas_cheias)'
INSERT INTO reserva (usuario_id, sala_id, periodo, num_pessoas, motivo)
  VALUES (1, 2, '[2026-12-07 14:30, 2026-12-07 16:00)', 5, 'Estudo');
\echo '--- T15: começa 06:00, antes de abrir (deve FALHAR: ck_reserva_funcionamento)'
INSERT INTO reserva (usuario_id, sala_id, periodo, num_pessoas, motivo)
  VALUES (1, 2, '[2026-12-07 06:00, 2026-12-07 08:00)', 5, 'Estudo');
\echo '--- T16: termina 23:00, depois de fechar (deve FALHAR: ck_reserva_funcionamento)'
INSERT INTO reserva (usuario_id, sala_id, periodo, num_pessoas, motivo)
  VALUES (1, 2, '[2026-12-07 21:00, 2026-12-07 23:00)', 5, 'Estudo');
\echo '--- T17: domingo 2026-12-06 (deve FALHAR: ck_reserva_funcionamento)'
INSERT INTO reserva (usuario_id, sala_id, periodo, num_pessoas, motivo)
  VALUES (1, 2, '[2026-12-06 10:00, 2026-12-06 12:00)', 5, 'Estudo');
\echo '--- T18: 5 horas de duração (deve FALHAR: ck_reserva_duracao_max)'
INSERT INTO reserva (usuario_id, sala_id, periodo, num_pessoas, motivo)
  VALUES (1, 2, '[2026-12-07 08:00, 2026-12-07 13:00)', 5, 'Estudo');
\echo '--- T19: intervalo fechado [] (deve FALHAR: ck_reserva_periodo_formato)'
INSERT INTO reserva (usuario_id, sala_id, periodo, num_pessoas, motivo)
  VALUES (1, 2, '[2026-12-07 08:00, 2026-12-07 10:00]', 5, 'Estudo');
\echo '--- T20: fim antes do início (deve FALHAR: o próprio tsrange recusa)'
INSERT INTO reserva (usuario_id, sala_id, periodo, num_pessoas, motivo)
  VALUES (1, 2, '[2026-12-07 10:00, 2026-12-07 08:00)', 5, 'Estudo');
\echo '--- T21: 0 pessoas (deve FALHAR: ck_reserva_num_pessoas)'
INSERT INTO reserva (usuario_id, sala_id, periodo, num_pessoas, motivo)
  VALUES (1, 2, '[2026-12-07 08:00, 2026-12-07 10:00)', 0, 'Estudo');
\echo '--- T22: usuário que não existe (deve FALHAR: fk_reserva_usuario)'
INSERT INTO reserva (usuario_id, sala_id, periodo, num_pessoas, motivo)
  VALUES (999, 2, '[2026-12-07 08:00, 2026-12-07 10:00)', 5, 'Estudo');

\echo ''
\echo '============ EXCLUDE sem_conflito ============'
\echo '--- T23: LAB-01 09:00-11:00 sobrepõe 08:00-10:00 (deve FALHAR: sem_conflito)'
INSERT INTO reserva (usuario_id, sala_id, periodo, num_pessoas, motivo)
  VALUES (1, 1, '[2026-12-07 09:00, 2026-12-07 11:00)', 5, 'Estudo em grupo');
\echo '--- T24: LAB-01 10:00-12:00, colada na anterior (deve PASSAR graças ao [) )'
INSERT INTO reserva (usuario_id, sala_id, periodo, num_pessoas, motivo)
  VALUES (1, 1, '[2026-12-07 10:00, 2026-12-07 12:00)', 5, 'Estudo em grupo');
\echo '--- T25: SALA-03 08:00-10:00, mesmo horário mas OUTRA sala (deve PASSAR)'
INSERT INTO reserva (usuario_id, sala_id, periodo, num_pessoas, motivo)
  VALUES (3, 2, '[2026-12-07 08:00, 2026-12-07 10:00)', 10, 'Treinamento');
\echo '--- T26: cancelar a reserva 08-10 do LAB-01 e reservar 08-09 (deve PASSAR: CANCELADA não bloqueia)'
UPDATE reserva SET status = 'CANCELADA'
 WHERE sala_id = 1 AND periodo = '[2026-12-07 08:00, 2026-12-07 10:00)';
INSERT INTO reserva (usuario_id, sala_id, periodo, num_pessoas, motivo)
  VALUES (2, 1, '[2026-12-07 08:00, 2026-12-07 09:00)', 20, 'Reposição');
\echo '--- T27: reativar a reserva cancelada, que agora conflita (deve FALHAR: sem_conflito)'
UPDATE reserva SET status = 'ATIVA'
 WHERE sala_id = 1 AND periodo = '[2026-12-07 08:00, 2026-12-07 10:00)';

\echo ''
\echo '============ ON DELETE ============'
\echo '--- T28: apagar o recurso Projetor, que está em salas (deve FALHAR: RESTRICT)'
DELETE FROM recurso WHERE nome = 'Projetor';
\echo '--- T29: apagar a usuária Ana, que tem reservas (deve FALHAR: RESTRICT)'
DELETE FROM usuario WHERE email = 'ana.souza@facul.edu';
\echo '--- T30: apagar o AUD-01 (sem reservas): os vínculos de recurso somem junto (CASCADE)'
SELECT count(*) AS vinculos_aud_antes FROM sala_recurso WHERE sala_id = 3;
DELETE FROM sala WHERE codigo = 'AUD-01';
SELECT count(*) AS vinculos_aud_depois FROM sala_recurso WHERE sala_id = 3;

\echo ''
\echo '============ ESTADO FINAL DAS RESERVAS (antes do ROLLBACK) ============'
SELECT r.reserva_id, s.codigo, r.periodo, r.status
  FROM reserva r JOIN sala s USING (sala_id) ORDER BY s.codigo, r.periodo;

ROLLBACK;  -- desfaz tudo: o banco volta a ficar vazio
\echo 'ROLLBACK feito: banco limpo novamente.'
