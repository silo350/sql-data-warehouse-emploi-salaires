-- ====================================================
-- ETAPE 04 : CREATION DE LA TABLE Année et trimestre
-- ====================================================
create table if not exists dim_temps (
	id_temps  integer generated always as IDENTITY,
	annee 	  integer not null,
	trimestre integer not null,

	constraint pk_id_temps        primary key (id_temps),
	constraint uq_annee_trimestre unique (annee, trimestre),
	constraint ck_trimestre       check (trimestre between 0 and 4)
		
);
