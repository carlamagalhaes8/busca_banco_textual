/*Busca em banco de dados textual - producoes e pesquisadores*/


/*1. EXTENSÕES NECESSÁRIAS*/

-- Geração automática de UUID
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- Pesquisas ignorando acentos
CREATE EXTENSION IF NOT EXISTS unaccent;

-- Pesquisas aproximadas (erros de digitação)
CREATE EXTENSION IF NOT EXISTS pg_trgm;


/*2. CRIAÇÃO DAS TABELAS*/

CREATE TABLE IF NOT EXISTS pesquisadores (

    pesquisadores_id UUID PRIMARY KEY
        DEFAULT uuid_generate_v4(),

    lattes_id VARCHAR(16) NOT NULL,

    nome VARCHAR(200) NOT NULL

);

CREATE TABLE IF NOT EXISTS producoes (

    producoes_id UUID PRIMARY KEY
        DEFAULT uuid_generate_v4(),

    pesquisadores_id UUID NOT NULL,

    issn VARCHAR(16) NOT NULL,

    nomeArtigo TEXT NOT NULL,

    anoArtigo INTEGER NOT NULL,

    idioma VARCHAR(20),

    CONSTRAINT fk_pesquisador
        FOREIGN KEY (pesquisadores_id)
        REFERENCES pesquisadores(pesquisadores_id)

);


/*3. INSERINDO DADOS DE EXEMPLO*/

INSERT INTO pesquisadores
(lattes_id, nome)

VALUES

('1111111111111111',
'João Silva'),

('2222222222222222',
'Maria Oliveira'),

('3333333333333333',
'Carlos Souza');


INSERT INTO producoes
(pesquisadores_id,
issn,
nomeArtigo,
anoArtigo,
idioma)

SELECT pesquisadores_id,
'1234-5678',
'Estudo sobre Dengue na Bahia',
2024,
'portuguese'

FROM pesquisadores

WHERE nome='João Silva';


INSERT INTO producoes
(pesquisadores_id,
issn,
nomeArtigo,
anoArtigo,
idioma)

SELECT pesquisadores_id,
'9876-5432',
'Artificial Intelligence in Healthcare',
2025,
'english'

FROM pesquisadores

WHERE nome='Maria Oliveira';


INSERT INTO producoes
(pesquisadores_id,
issn,
nomeArtigo,
anoArtigo,
idioma)

SELECT pesquisadores_id,
'4444-5555',
'Indicação Geográfica e Desenvolvimento Regional',
2023,
'portuguese'

FROM pesquisadores

WHERE nome='Carlos Souza';


/*4. CRIANDO UM DOCUMENTO TEXTUAL - Concatena informações das duas tabelas em um único texto.*/

SELECT

p.nomeArtigo
|| ' '
|| pe.nome
|| ' '
|| p.issn
|| ' '
|| p.anoArtigo

AS documento

FROM producoes p

JOIN pesquisadores pe

ON pe.pesquisadores_id =
p.pesquisadores_id;


/*5. GERANDO TSVECTOR - Transforma o texto em lexemas.*/

SELECT

to_tsvector('portuguese', p.nomeArtigo)

||

to_tsvector('simple', pe.nome)

AS documento

FROM producoes p

JOIN pesquisadores pe

ON pe.pesquisadores_id =
p.pesquisadores_id;


/*6. PESQUISA UTILIZANDO TSQUERY*/

SELECT

nomeArtigo

FROM producoes

WHERE

to_tsvector('portuguese', nomeArtigo)

@@

to_tsquery('portuguese', 'dengue');


/*7. PESQUISA IGNORANDO ACENTOS*/

SELECT

nomeArtigo

FROM producoes

WHERE

to_tsvector(

'portuguese',

unaccent(nomeArtigo)

)

@@

to_tsquery(

'portuguese',

unaccent('indicação')

);


/*8. CONFIGURAÇÕES DE IDIOMA*/

CREATE TEXT SEARCH CONFIGURATION pt

(COPY = portuguese);

ALTER TEXT SEARCH CONFIGURATION pt

ALTER MAPPING

FOR

hword,

hword_part,

word

WITH

unaccent,

portuguese_stem;



CREATE TEXT SEARCH CONFIGURATION en

(COPY = english);

ALTER TEXT SEARCH CONFIGURATION en

ALTER MAPPING

FOR

hword,

hword_part,

word

WITH

unaccent,

english_stem;


/*9. PESQUISA AUTOMÁTICA CONFORME O IDIOMA*/

SELECT

nomeArtigo

FROM producoes

WHERE

to_tsvector(

CASE idioma

WHEN 'english'
THEN 'en'

WHEN 'portuguese'
THEN 'pt'

END::regconfig,

nomeArtigo

)

@@

to_tsquery(

'pt',

unaccent('dengue')

);


/*10. PESQUISA COM PESOS*/

SELECT

p.producoes_id,

p.nomeArtigo

FROM producoes p

JOIN pesquisadores pe

ON pe.pesquisadores_id =
p.pesquisadores_id

WHERE

(

setweight(

to_tsvector(

'portuguese',

p.nomeArtigo),

'A')

||

setweight(

to_tsvector(

'simple',

pe.nome),

'C')

)

@@

to_tsquery(

'portuguese',

'dengue')

ORDER BY

ts_rank(

(

setweight(

to_tsvector(

'portuguese',

p.nomeArtigo),

'A')

||

setweight(

to_tsvector(

'simple',

pe.nome),

'C')

),

to_tsquery(

'portuguese',

'dengue')

)

DESC;


/*11. MATERIALIZED VIEW - Armazena previamente o índice textual.*/

CREATE MATERIALIZED VIEW search_index AS

SELECT

p.producoes_id,

p.nomeArtigo,

(

setweight(

to_tsvector(

'portuguese',

p.nomeArtigo),

'A')

||

setweight(

to_tsvector(

'simple',

pe.nome),

'C')

)

AS documento

FROM producoes p

JOIN pesquisadores pe

ON pe.pesquisadores_id =
p.pesquisadores_id;


/*12. ÍNDICE GIN - Acelera significativamente a pesquisa.*/

CREATE INDEX idx_fts_search

ON search_index

USING GIN(documento);


/*13. CONSULTA UTILIZANDO O ÍNDICE*/

SELECT

producoes_id,

nomeArtigo

FROM search_index

WHERE

documento

@@

to_tsquery('portuguese','dengue');


/*14. ORDENAÇÃO POR RELEVÂNCIA*/

SELECT

producoes_id,

nomeArtigo,

ts_rank(

documento,

to_tsquery('portuguese','dengue')

)

AS relevancia

FROM search_index

WHERE

documento

@@

to_tsquery('portuguese','dengue')

ORDER BY relevancia DESC;


/*15. ATUALIZAÇÃO DA MATERIALIZED VIEW*/

REFRESH MATERIALIZED VIEW search_index;


/*16. CORREÇÃO DE ERROS DE DIGITAÇÃO*/

CREATE MATERIALIZED VIEW unique_lexeme AS

SELECT word

FROM ts_stat(

$$

SELECT

to_tsvector('portuguese', nomeArtigo)

FROM producoes

$$

);

CREATE INDEX words_idx

ON unique_lexeme

USING GIN(word gin_trgm_ops);

SELECT *

FROM unique_lexeme

LIMIT 20;