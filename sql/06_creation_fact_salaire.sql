-- =====================================================================
-- ÉTAPE 06 : CRÉATION DE LA TABLE DE FAITS fact_salaire
-- Contenu : salaire net annuel moyen en équivalent temps plein (euros
--           courants), par région, secteur, période et sexe.
-- Grain   : une ligne = une région x un secteur x une période x un sexe.
-- Prérequis : les dimensions dim_region, dim_secteur et dim_temps
--           doivent exister (scripts 01 à 04).
-- =====================================================================

create table if not exists fact_salaire (
	id_salaire     integer generated always as identity,
	id_region      integer not null,
	id_secteur     integer not null,
	id_temps       integer not null,
	sexe           varchar(10) not null,
	salaire_moyen  numeric(10,2),   -- NULL lorsque la source indique « nd » (non disponible)

	constraint pk_fact_salaire      primary key (id_salaire),
	-- Une seule ligne par région, secteur, période et sexe
	constraint uq_fact_salaire      unique (id_region, id_secteur, id_temps, sexe),
	-- Valeurs de sexe autorisées
	constraint ck_sexe              check (sexe in ('Femmes', 'Hommes', 'Ensemble')),
	constraint fk_salaires_region   foreign key (id_region)  references dim_region(id_region),
	constraint fk_salaires_secteur  foreign key (id_secteur) references dim_secteur(id_secteur),
	constraint fk_salaires_temps    foreign key (id_temps)   references dim_temps(id_temps)
);

-- Index sur les clés étrangères, pour accélérer les jointures.
create index if not exists idx_salaires_region on fact_salaire (id_region);
create index if not exists idx_salaires_temps  on fact_salaire (id_temps);
