-- =====================================================================
-- PROJET 01 : ENTREPÔT DE DONNÉES EMPLOI ET SALAIRES EN FRANCE
-- Fichier : sql/07_insert_referentiels.sql
-- Rôle    : remplir les référentiels qui ne viennent d'aucun fichier
--           source : les régions (avec chef-lieu), la ligne « France
--           entière » et le secteur « TOUS ».
-- Ordre   : à exécuter APRÈS la création des tables (01 à 06) et AVANT
--           le chargement des données (09).
-- Relance : script relançable sans doublon (ON CONFLICT).
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1) Régions : codes officiels à 2 chiffres (code officiel géographique)
--    - 01 à 06 : régions d'outre-mer ; 11 à 94 : régions métropolitaines.
--    - 'FR' : ligne ajoutée pour les séries nationales (France entière,
--      hors Mayotte pour les sources INSEE). Ce n'est pas une région.
--    - 06 (Mayotte) est conservée comme référentiel, mais aucune donnée
--      des sources utilisées ne la concerne.
--    - ON CONFLICT ... DO UPDATE : si la région existe déjà, on met à jour
--      son nom et son chef-lieu au lieu de la dupliquer.
-- ---------------------------------------------------------------------
INSERT INTO dim_region (code_region, nom_region, chef_lieu) VALUES
 ('01', 'Guadeloupe',                  'Basse-Terre'),
 ('02', 'Martinique',                  'Fort-de-France'),
 ('03', 'Guyane',                      'Cayenne'),
 ('04', 'La Réunion',                  'Saint-Denis'),
 ('06', 'Mayotte',                     'Mamoudzou'),
 ('11', 'Île-de-France',               'Paris'),
 ('24', 'Centre-Val de Loire',         'Orléans'),
 ('27', 'Bourgogne-Franche-Comté',     'Dijon'),
 ('28', 'Normandie',                   'Rouen'),
 ('32', 'Hauts-de-France',             'Lille'),
 ('44', 'Grand Est',                   'Strasbourg'),
 ('52', 'Pays de la Loire',            'Nantes'),
 ('53', 'Bretagne',                    'Rennes'),
 ('75', 'Nouvelle-Aquitaine',          'Bordeaux'),
 ('76', 'Occitanie',                   'Toulouse'),
 ('84', 'Auvergne-Rhône-Alpes',        'Lyon'),
 ('93', 'Provence-Alpes-Côte d''Azur', 'Marseille'),   -- '' = apostrophe échappée
 ('94', 'Corse',                       'Ajaccio'),
 ('FR', 'France entière',              NULL)
ON CONFLICT (code_region) DO UPDATE
SET nom_region = EXCLUDED.nom_region,
    chef_lieu  = EXCLUDED.chef_lieu;

-- ---------------------------------------------------------------------
-- 2) Secteur « TOUS » : sert aux données sans détail sectoriel (total tous
--    secteurs confondus, demandeurs d'emploi, salaires par région).
-- ---------------------------------------------------------------------
INSERT INTO dim_secteur (code_secteur, libelle_secteur)
VALUES ('TOUS', 'Ensemble des secteurs')
ON CONFLICT (code_secteur) DO UPDATE
SET libelle_secteur = EXCLUDED.libelle_secteur;

-- ---------------------------------------------------------------------
-- Vérification : 19 régions (17 + Mayotte + FR) et 1 secteur TOUS
-- ---------------------------------------------------------------------
-- SELECT COUNT(*) FROM dim_region;                                    -- attendu : 19
-- SELECT COUNT(*) FROM dim_secteur WHERE code_secteur = 'TOUS';       -- attendu : 1


SELECT conrelid::regclass AS table_nom, conname
FROM pg_constraint
WHERE conrelid IN ('fact_emploi'::regclass, 'fact_salaire'::regclass)
ORDER BY table_nom, conname;
