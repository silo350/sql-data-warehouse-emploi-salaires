-- ====================================================
-- ETAPE 03 : CREATION DE LA TABLE Secteurs d'activité
-- ====================================================

create table if not exists dim_secteur(
	id_secteur integer generated always as IDENTITY,
	code_secteur varchar(10) not null,
	libelle_secteur varchar(200) not null,

	constraint pk_dim_secteur primary key (id_secteur),
	constraint uq_code_secteur unique (code_secteur)
	
);
