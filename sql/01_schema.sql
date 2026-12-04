CREATE EXTENSION IF NOT EXISTS btree_gist; -- precisa disso pro EXCLUDE usar = e && juntos

CREATE DOMAIN email AS varchar(254)
  CONSTRAINT ck_email_formato
  CHECK (VALUE ~ '^[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,}$'); -- força minúsculo e formato básico de e-mail

CREATE TYPE tipo_usuario AS ENUM ('ALUNO', 'PROFESSOR', 'TECNICO');
CREATE TYPE tipo_sala AS ENUM ('SALA_AULA', 'LABORATORIO', 'AUDITORIO');
CREATE TYPE status_reserva AS ENUM ('ATIVA', 'CANCELADA'); -- concluída dá pra saber pela data, então nem coloquei

CREATE TABLE usuario (
  usuario_id integer GENERATED ALWAYS AS IDENTITY,
  nome varchar(100) NOT NULL,
  email email NOT NULL, -- usa o domain criado acima
  tipo tipo_usuario NOT NULL,
  ativo boolean NOT NULL DEFAULT true, -- soft delete pra não quebrar histórico

  CONSTRAINT pk_usuario PRIMARY KEY (usuario_id),
  CONSTRAINT uq_usuario_email UNIQUE (email), -- e-mail único já que é o login
  CONSTRAINT ck_usuario_nome CHECK (btrim(nome) <> '') -- não deixa passar só espaço em branco
);

CREATE TABLE sala (
  sala_id integer GENERATED ALWAYS AS IDENTITY,
  codigo varchar(10) NOT NULL, -- ex: LAB-01
  nome varchar(100) NOT NULL,
  tipo tipo_sala NOT NULL,
  capacidade smallint NOT NULL,
  ativa boolean NOT NULL DEFAULT true, -- mesma ideia: desativa se tiver em reforma

  CONSTRAINT pk_sala PRIMARY KEY (sala_id),
  CONSTRAINT uq_sala_codigo UNIQUE (codigo),
  CONSTRAINT ck_sala_codigo CHECK (codigo ~ '^[A-Z]+-[0-9]{2}$'), -- padrão tipo SALA-01 ou LAB-02
  CONSTRAINT ck_sala_nome CHECK (btrim(nome) <> ''),
  CONSTRAINT ck_sala_capacidade CHECK (capacidade BETWEEN 1 AND 500) -- evita chutar capacidade absurda ou 0
);

CREATE TABLE recurso (
  recurso_id integer GENERATED ALWAYS AS IDENTITY,
  nome varchar(60) NOT NULL, -- projetor, ar-condicionado, pc etc

  CONSTRAINT pk_recurso PRIMARY KEY (recurso_id),
  CONSTRAINT uq_recurso_nome UNIQUE (nome),
  CONSTRAINT ck_recurso_nome CHECK (btrim(nome) <> '')
);

CREATE TABLE sala_recurso (
  sala_id integer NOT NULL,
  recurso_id integer NOT NULL,
  quantidade smallint NOT NULL DEFAULT 1, -- quantos desse recurso tem na sala

  CONSTRAINT pk_sala_recurso PRIMARY KEY (sala_id, recurso_id), -- não repete o mesmo recurso na mesma sala
  CONSTRAINT fk_sala_recurso_sala
    FOREIGN KEY (sala_id) REFERENCES sala (sala_id) ON DELETE CASCADE, -- apagou a sala, apaga o vínculo
  CONSTRAINT fk_sala_recurso_recurso
    FOREIGN KEY (recurso_id) REFERENCES recurso (recurso_id) ON DELETE RESTRICT, -- não deixa apagar recurso em uso
  CONSTRAINT ck_sala_recurso_quantidade CHECK (quantidade > 0) -- tem que ter pelo menos 1
);

CREATE TABLE reserva (
  reserva_id integer GENERATED ALWAYS AS IDENTITY,
  usuario_id integer NOT NULL,
  sala_id integer NOT NULL,
  periodo tsrange NOT NULL, -- intervalo de início e fim
  num_pessoas smallint NOT NULL,
  motivo varchar(200) NOT NULL,
  status status_reserva NOT NULL DEFAULT 'ATIVA', -- cancelar = só muda status

  CONSTRAINT pk_reserva PRIMARY KEY (reserva_id),
  CONSTRAINT fk_reserva_usuario
    FOREIGN KEY (usuario_id) REFERENCES usuario (usuario_id) ON DELETE RESTRICT, -- mantém histórico
  CONSTRAINT fk_reserva_sala
    FOREIGN KEY (sala_id) REFERENCES sala (sala_id) ON DELETE RESTRICT, -- mantém histórico
  CONSTRAINT ck_reserva_num_pessoas CHECK (num_pessoas > 0),
  CONSTRAINT ck_reserva_motivo CHECK (btrim(motivo) <> ''),
  CONSTRAINT ck_reserva_periodo_formato CHECK (
    lower_inc(periodo) AND NOT upper_inc(periodo) -- intervalo [inicio, fim), assim 08-10 e 10-12 não batem
    AND lower(periodo) < upper(periodo) -- fim tem que ser depois do início
  ),
  CONSTRAINT ck_reserva_horas_cheias CHECK (
    date_trunc('hour', lower(periodo)) = lower(periodo) -- só hora cheia, sem quebrado tipo 08:30
    AND date_trunc('hour', upper(periodo)) = upper(periodo)
  ),
  CONSTRAINT ck_reserva_funcionamento CHECK (
    lower(periodo)::time >= time '07:00' -- abre às 7h
    AND upper(periodo)::time <= time '22:00' -- fecha às 22h
    AND upper(periodo)::date = lower(periodo)::date -- não vira o dia
    AND extract(isodow FROM lower(periodo)) <> 7 -- 7 é domingo, não abre
  ),
  CONSTRAINT ck_reserva_duracao_max CHECK (
    upper(periodo) - lower(periodo) <= interval '4 hours' -- no máximo 4h seguida
  ),
  CONSTRAINT sem_conflito EXCLUDE USING gist (
    sala_id WITH =,
    periodo WITH &&
  ) WHERE (status = 'ATIVA') -- ignora cancelada pra liberar o horário de novo
);

CREATE TABLE log_reserva (
  log_id bigint GENERATED ALWAYS AS IDENTITY, -- bigint pq log enche rápido
  reserva_id integer NOT NULL, -- sem FK de propósito pra não perder log
  operacao varchar(12) NOT NULL,
  dados_antigos jsonb, -- fica null no insert
  dados_novos jsonb,
  executado_em timestamptz NOT NULL DEFAULT now(),
  executado_por varchar(63) NOT NULL DEFAULT current_user, -- quem rodou no banco

  CONSTRAINT pk_log_reserva PRIMARY KEY (log_id),
  CONSTRAINT ck_log_operacao
    CHECK (operacao IN ('INSERCAO', 'ALTERACAO', 'CANCELAMENTO'))
);