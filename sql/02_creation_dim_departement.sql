-- ==========================================
-- ETAPE 02 : CREATION DE LA TABLE DEPARTEMENT
-- ==========================================

CREATE TABLE IF NOT EXISTS dim_departement (
	id_departement INTEGER generated always as identity,
	code_departement varchar(3) not null,
	nom_departement varchar(100) not null,
	id_region integer not null,

	constraint pk_dim_departement primary key (id_departement),
	constraint uq_code_departement unique (code_departement),
	constraint fk_departement_region foreign key (id_region) references dim_region(id_region)

);
