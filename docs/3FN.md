# Modelagem: DER e justificativa de 3FN

## 1. DER conceitual

```mermaid
erDiagram
    USUARIO ||--o{ RESERVA : "faz"
    SALA    ||--o{ RESERVA : "recebe"
    SALA    }o--o{ RECURSO : "possui"
    RESERVA ||..o{ LOG_RESERVA : "é registrada em"
```

- Um usuário faz zero ou muitas reservas; cada reserva é de exatamente um usuário.
- Uma sala recebe zero ou muitas reservas; cada reserva é de exatamente uma sala.
- Sala e recurso: N:N (uma sala tem vários recursos; um recurso está em várias salas).
- Cada reserva gera um ou mais registros de log (linha tracejada: ligação lógica, sem FK).

## 2. DER lógico

```mermaid
erDiagram
    USUARIO {
        integer usuario_id PK
        varchar nome "NOT NULL"
        email email UK "DOMAIN, minúsculas"
        tipo_usuario tipo "ENUM"
        boolean ativo "DEFAULT true"
    }
    SALA {
        integer sala_id PK
        varchar codigo UK "padrão LETRAS-NN"
        varchar nome "NOT NULL"
        tipo_sala tipo "ENUM"
        smallint capacidade "1 a 500"
        boolean ativa "DEFAULT true"
    }
    RECURSO {
        integer recurso_id PK
        varchar nome UK
    }
    SALA_RECURSO {
        integer sala_id PK,FK "ON DELETE CASCADE"
        integer recurso_id PK,FK "ON DELETE RESTRICT"
        smallint quantidade "maior que 0"
    }
    RESERVA {
        integer reserva_id PK
        integer usuario_id FK "ON DELETE RESTRICT"
        integer sala_id FK "ON DELETE RESTRICT"
        tsrange periodo "[início, fim), EXCLUDE"
        smallint num_pessoas "maior que 0"
        varchar motivo "NOT NULL"
        status_reserva status "ENUM, DEFAULT ATIVA"
    }
    LOG_RESERVA {
        bigint log_id PK
        integer reserva_id "sem FK (auditoria)"
        varchar operacao "CHECK IN"
        jsonb dados_antigos
        jsonb dados_novos
        timestamptz executado_em
        varchar executado_por
    }
    USUARIO ||--o{ RESERVA : "usuario_id"
    SALA    ||--o{ RESERVA : "sala_id"
    SALA    ||--o{ SALA_RECURSO : "sala_id"
    RECURSO ||--o{ SALA_RECURSO : "recurso_id"
    RESERVA ||..o{ LOG_RESERVA : "reserva_id"
```

## 3. Justificativa de 3FN

### 1FN: valores atômicos
Toda coluna guarda um único valor. Os recursos de uma sala **não** ficam numa lista
dentro de `sala`: viraram a tabela associativa `sala_recurso`, uma linha por par.
O `periodo` (tsrange) é um valor único do tipo intervalo, tratado pelo PostgreSQL como uma
unidade (comparado com `&&`), não uma lista.
Exceção consciente: `dados_antigos`/`dados_novos` do log são `jsonb`, uma foto opaca para
auditoria, nunca usada para consultar ou relacionar dados.

### 2FN: dependência da chave inteira
A única PK composta é `sala_recurso (sala_id, recurso_id)`. A coluna `quantidade` depende
do **par**: "30 computadores" não é atributo do LAB-01 sozinho nem do recurso
"Computador" sozinho. As demais tabelas têm PK simples, então estão na 2FN automaticamente.

### 3FN: sem dependências transitivas
Em cada tabela, toda coluna não-chave depende **só da chave**, e de nenhuma outra coluna:
- `reserva` **não** guarda `capacidade`, nome da sala nem nome do usuário. Eles dependem
  de `sala_id`/`usuario_id`, não de `reserva_id` (seria a transitividade
  reserva_id → sala_id → capacidade). São obtidos por JOIN.
- `reserva` **não** guarda o status "CONCLUÍDA": ele é derivável (ATIVA e fim no passado).
- `sala.codigo` e `usuario.email` são chaves candidatas (UNIQUE), não dependências
  transitivas, porque determinam a linha inteira, assim como a PK.
- `log_reserva` repete dados da reserva **de propósito**: registra o estado num momento
  passado, que é um fato diferente do estado atual. Não é redundância, é histórico.

## 4. Como defender oralmente
- "Cada fato mora em um lugar só: a capacidade está na sala, quem reservou está no usuário."
- "Se eu mudar a capacidade do LAB-01, muda num lugar só, sem anomalia de atualização."
- "O que é derivável (ocupação, reserva concluída) é calculado, não armazenado."
