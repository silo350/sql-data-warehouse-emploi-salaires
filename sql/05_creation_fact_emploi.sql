-- =====================================================================
-- ÉTAPE 05 : CRÉATION DE LA TABLE DE FAITS fact_emploi
-- Contenu : effectif salarié (INSEE) et nombre de demandeurs d'emploi
--           (France Travail), par région, secteur et période.
-- Grain   : une ligne = une région x un secteur x une période.
-- Prérequis : les dimensions dim_region, dim_secteur et dim_temps
--           doivent exister (scripts 01 à 04).
-- =====================================================================

create table if not exists fact_emploi (
	id_emploi             integer generated always as identity,
	id_region             integer not null,
	id_secteur            integer not null,
	id_temps              integer not null,
	effectif_salarie      integer,   -- emploi salarié (INSEE), trimestre 4 de chaque année
	nb_demandeurs_emploi  integer,   -- demandeurs d'emploi (France Travail), tous trimestres

	constraint pk_fact_emploi     primary key (id_emploi),
	-- Une seule ligne par région, secteur et période : évite les doublons
	-- au chargement et permet les mises à jour par ON CONFLICT
	constraint uq_fact_emploi     unique (id_region, id_secteur, id_temps),
	constraint fk_emploi_region   foreign key (id_region)  references dim_region(id_region),
	constraint fk_emploi_secteur  foreign key (id_secteur) references dim_secteur(id_secteur),
	constraint fk_emploi_temps    foreign key (id_temps)   references dim_temps(id_temps)
);

-- Index sur les clés étrangères, pour accélérer les jointures.
-- Remarque : l'index créé par la contrainte uq_fact_emploi commence par
-- id_region ; idx_emploi_region est donc redondant (voir le script 13).
create index if not exists idx_emploi_region on fact_emploi (id_region);
create index if not exists idx_emploi_temps  on fact_emploi (id_temps);
