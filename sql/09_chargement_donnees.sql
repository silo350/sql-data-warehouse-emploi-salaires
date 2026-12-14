-- =====================================================================
-- PROJET 01 : ENTREPÔT DE DONNÉES EMPLOI ET SALAIRES EN FRANCE
-- Fichier : sql/09_chargement_donnees.sql
-- Rôle    : charger les dimensions et les tables de faits à partir des
--           tables de passage (stg_...).
-- Ordre   : à exécuter APRÈS :
--             01 à 06  création des tables
--             07       insertion des référentiels (régions, secteur TOUS)
--             08       création des tables de passage, puis import des csv
--           et AVANT le fichier de contrôles (10).
-- Relance : tous les chargements sont idempotents (ON CONFLICT) : relancer
--           le script ne crée pas de doublons.
-- Exécution : section par section (sélection, puis F5), en vérifiant le
--           message « INSERT 0 N » affiché par pgAdmin.
--
-- CONVENTIONS
--   dim_temps.trimestre : 0 = année complète (salaires annuels)
--                         4 = emploi de fin d'année (INSEE)
--                         1 à 4 = trimestres (demandeurs d'emploi)
--   secteur 'TOUS'      : total tous secteurs confondus
--   région 'FR'         : France entière (hors Mayotte pour l'INSEE)
--   valeurs « nd » (non disponibles) : conservées avec une valeur vide (NULL)
-- =====================================================================


-- =====================================================================
-- 1. DIMENSION TEMPS
-- On réunit les périodes de toutes les sources dans une sous-requête.
-- UNION supprime les doublons ; ON CONFLICT DO NOTHING ignore les
-- périodes déjà présentes.
-- Résultat attendu : 157 périodes au total dans dim_temps.
-- =====================================================================
INSERT INTO dim_temps (annee, trimestre)
SELECT annee, trimestre
FROM (
    -- Salaires par région et par secteur : années complètes (trimestre 0)
    SELECT annee1::INTEGER AS annee, 0 AS trimestre FROM stg_salaire_region
    UNION
    SELECT annee1::INTEGER, 0 FROM stg_salaire_secteur
    UNION
    -- Demandeurs d'emploi : date_periode a la forme '2020-T1'
    -- (4 premiers caractères = année, dernier caractère = trimestre)
    SELECT LEFT(date_periode, 4)::INTEGER, RIGHT(date_periode, 1)::INTEGER FROM stg_demandeurs
    UNION
    -- Emploi INSEE : fin d'année = trimestre 4
    SELECT annee4::INTEGER, 4 FROM stg_emploi
) p
ON CONFLICT (annee, trimestre) DO NOTHING;


-- =====================================================================
-- 2. DIMENSION SECTEUR
-- Deux nomenclatures coexistent (elles ne se croisent pas) :
--   * S1 à S4  : variable SECTEUR1 du fichier de salaires EQTP04
--                (4 grands secteurs, dictionnaire INSEE, édition déc. 2024)
--   * T...     : 17 secteurs détaillés de la variable NA17 du fichier
--                d'emploi T204a (dictionnaire INSEE, édition 2023).
--                Les regroupements TBE (industrie) et TGU (tertiaire
--                marchand) ne sont PAS chargés : ils feraient compter deux
--                fois les mêmes salariés.
-- ON CONFLICT DO UPDATE : met à jour le libellé si le code existe déjà.
-- Résultat attendu : 22 secteurs au total (avec 'TOUS' du fichier 07).
-- =====================================================================
INSERT INTO dim_secteur (code_secteur, libelle_secteur) VALUES
 -- Salaires (SECTEUR1)
 ('S1',    'Industrie'),
 ('S2',    'Construction'),
 ('S3',    'Commerce'),
 ('S4',    'Services'),
 -- Emploi (NA17)
 ('TAZ',   'Agriculture'),
 ('TBEDE', 'Industries extractives, énergie, eau, gestion des déchets et dépollution'),
 ('TBEC1', 'Fabrication de denrées alimentaires, de boissons et de produits à base de tabac'),
 ('TBEC2', 'Cokéfaction et raffinage'),
 ('TBEC3', 'Fabrication d''équipements électriques, électroniques, informatiques, fabrication de machines'),
 ('TBEC4', 'Fabrication de matériels de transport'),
 ('TBEC5', 'Fabrication d''autres produits industriels'),
 ('TFZ',   'Construction'),
 ('TGUGZ', 'Commerce, réparation d''automobiles et de motocycles'),
 ('TGUHZ', 'Transports et entreposage'),
 ('TGUIZ', 'Hébergement et restauration'),
 ('TGUJZ', 'Information et communication'),
 ('TGUKZ', 'Activités financières et d''assurance'),
 ('TGULZ', 'Activités immobilières'),
 ('TGUMN', 'Activités scientifiques et techniques, services administratifs et de soutien'),
 ('TGURU', 'Autres activités de services'),
 ('TOQ',   'Tertiaire non marchand')   -- administration publique, enseignement, santé, action sociale
ON CONFLICT (code_secteur) DO UPDATE
SET libelle_secteur = EXCLUDED.libelle_secteur;


-- =====================================================================
-- 3. DIMENSION DÉPARTEMENT
-- Codes, noms et région de chaque département, repris du fichier France
-- Travail. DISTINCT évite les doublons (le fichier répète chaque
-- département pour chaque période, sexe, âge...). La ligne 'Total' est exclue.
-- Résultat attendu : 100 départements (96 métropolitains + 4 d'outre-mer).
-- =====================================================================
INSERT INTO dim_departement (code_departement, nom_departement, id_region)
SELECT DISTINCT d.code_departement, d.departement, r.id_region
FROM stg_demandeurs d
JOIN dim_region r ON r.code_region = d.code_region
WHERE d.code_departement <> 'Total'
ON CONFLICT (code_departement) DO NOTHING;


-- =====================================================================
-- 4. TABLE DE FAITS fact_salaire
-- Salaire net annuel moyen en équivalent temps plein (euros courants).
-- La conversion en nombre n'est faite que si le texte ressemble à un
-- nombre ; sinon le résultat est NULL (cas des « nd »).
-- Résultat attendu : 1 782 lignes au total, dont 1 734 avec un salaire
-- et 48 sans salaire (« nd » des régions d'outre-mer).
-- =====================================================================

-- 4a) Salaires par région (fichier EQTP07), secteur « TOUS »
INSERT INTO fact_salaire (id_region, id_secteur, id_temps, sexe, salaire_moyen)
SELECT r.id_region, s.id_secteur, t.id_temps,
       -- Codes de sexe du fichier : E = Ensemble, F = Femmes, H = Hommes
       CASE e.sexe WHEN 'E' THEN 'Ensemble' WHEN 'F' THEN 'Femmes' WHEN 'H' THEN 'Hommes' END,
       -- Convertit en nombre seulement si le texte est un nombre ; sinon NULL
       CASE WHEN e.salaire ~ '^[0-9]+([.,][0-9]+)?$'
            THEN REPLACE(e.salaire, ',', '.')::NUMERIC
       END
FROM stg_salaire_region e
-- Code région : 'E' = France entière ('FR'). Sinon on retire le 'R' et on
-- complète à 2 caractères avec un zéro (LPAD) : R1 -> 01, R11 -> 11.
JOIN dim_region  r ON r.code_region =
        CASE WHEN e.region = 'E' THEN 'FR'
             ELSE LPAD(REPLACE(e.region, 'R', ''), 2, '0') END
JOIN dim_secteur s ON s.code_secteur = 'TOUS'
JOIN dim_temps   t ON t.annee = e.annee1::INTEGER AND t.trimestre = 0
-- Si la ligne existe déjà (même région, secteur, période, sexe), on la met à jour
ON CONFLICT (id_region, id_secteur, id_temps, sexe)
DO UPDATE SET salaire_moyen = EXCLUDED.salaire_moyen;

-- 4b) Salaires par secteur (fichier EQTP04), France entière
--     Le fichier contient aussi la ligne « France, tous secteurs » déjà
--     présente dans EQTP07 (81 lignes communes) : elle fusionne grâce à
--     ON CONFLICT, ce qui donne 1 458 + 405 - 81 = 1 782 lignes.
INSERT INTO fact_salaire (id_region, id_secteur, id_temps, sexe, salaire_moyen)
SELECT r.id_region, s.id_secteur, t.id_temps,
       CASE e.sexe WHEN 'E' THEN 'Ensemble' WHEN 'F' THEN 'Femmes' WHEN 'H' THEN 'Hommes' END,
       CASE WHEN e.salaire ~ '^[0-9]+([.,][0-9]+)?$'
            THEN REPLACE(e.salaire, ',', '.')::NUMERIC
       END
FROM stg_salaire_secteur e
JOIN dim_region  r ON r.code_region = 'FR'
-- Le secteur 'E' (ensemble) correspond au secteur 'TOUS'
JOIN dim_secteur s ON s.code_secteur = CASE WHEN e.secteur1 = 'E' THEN 'TOUS' ELSE e.secteur1 END
JOIN dim_temps   t ON t.annee = e.annee1::INTEGER AND t.trimestre = 0
ON CONFLICT (id_region, id_secteur, id_temps, sexe)
DO UPDATE SET salaire_moyen = EXCLUDED.salaire_moyen;


-- =====================================================================
-- 5. TABLE DE FAITS fact_emploi : DEMANDEURS D'EMPLOI (France Travail)
-- Stock d'inscrits, corrigé des variations saisonnières, par région et
-- par trimestre, rattaché au secteur « TOUS ».
-- Résultat attendu : 2 214 lignes avec des demandeurs d'emploi
-- (18 zones x 123 trimestres, de 1996-T1 à 2026-T3).
-- =====================================================================
INSERT INTO fact_emploi (id_region, id_secteur, id_temps, nb_demandeurs_emploi)
SELECT r.id_region, s.id_secteur, t.id_temps,
       -- Garde la valeur seulement si c'est un nombre entier, sinon NULL
       CASE WHEN d.nb_demandeurs ~ '^[0-9]+$' THEN d.nb_demandeurs::INTEGER END
FROM stg_demandeurs d
-- 'Total France' est rattaché à la région 'FR' ; 'Total France métropolitaine'
-- ne trouve aucune correspondance : la jointure l'écarte.
JOIN dim_region  r ON r.code_region =
        CASE WHEN d.code_region = 'Total France' THEN 'FR' ELSE d.code_region END
JOIN dim_secteur s ON s.code_secteur = 'TOUS'
JOIN dim_temps   t ON t.annee     = LEFT(d.date_periode, 4)::INTEGER
                  AND t.trimestre = RIGHT(d.date_periode, 1)::INTEGER
-- Une seule ligne par région et par trimestre : catégorie ABC, tous sexes,
-- tous âges, toute ancienneté, niveau région (département = 'Total')
WHERE d.categorie = 'ABC' AND d.sexe = 'Total' AND d.tranche_age = 'Total'
  AND d.anciennete = 'Total' AND d.code_departement = 'Total'
ON CONFLICT (id_region, id_secteur, id_temps)
DO UPDATE SET nb_demandeurs_emploi = EXCLUDED.nb_demandeurs_emploi;


-- =====================================================================
-- 6. TABLE DE FAITS fact_emploi : EFFECTIF SALARIÉ (INSEE, T204a)
-- Emploi salarié en fin d'année (trimestre 4), sexe « ensemble » (T).
-- Résultat attendu : INSERT 0 11340 (18 zones x 18 secteurs x 35 années,
-- de 1989 à 2023). La table fact_emploi compte alors 13 050 lignes.
-- Les deux chargements (5 et 6) peuvent s'exécuter dans n'importe quel
-- ordre : chacun ne met à jour que sa propre colonne.
-- =====================================================================
INSERT INTO fact_emploi (id_region, id_secteur, id_temps, effectif_salarie)
SELECT r.id_region, s.id_secteur, t.id_temps,
       -- 'nd' (non disponible) devient NULL ; sinon on convertit en entier
       CASE WHEN e.effsal ~ '^[0-9]+([.,][0-9]+)?$'
            THEN REPLACE(e.effsal, ',', '.')::NUMERIC::INTEGER
       END
FROM stg_emploi e
-- Zone géographique -> code région de dim_region :
--   FE = France entière -> 'FR' ; D971 à D974 = DOM -> 01 à 04 ;
--   F11, F24... (F + 2 chiffres) = régions métropolitaines -> 11, 24...
--   Les autres codes (départements F1175..., DO, FM) ne correspondent à
--   aucune région : la jointure les écarte.
JOIN dim_region r ON r.code_region = CASE
        WHEN e.geo = 'FE'   THEN 'FR'
        WHEN e.geo = 'D971' THEN '01'
        WHEN e.geo = 'D972' THEN '02'
        WHEN e.geo = 'D973' THEN '03'
        WHEN e.geo = 'D974' THEN '04'
        WHEN e.geo ~ '^F[0-9]{2}$' THEN SUBSTRING(e.geo FROM 2 FOR 2)
     END
-- Secteur : 'T' (total) devient 'TOUS'. TBE et TGU, absents de dim_secteur,
-- sont écartés par la jointure (ils feraient double compte).
JOIN dim_secteur s ON s.code_secteur = CASE WHEN e.na17 = 'T' THEN 'TOUS' ELSE e.na17 END
-- Emploi de fin d'année = trimestre 4
JOIN dim_temps   t ON t.annee = e.annee4::INTEGER AND t.trimestre = 4
-- fact_emploi n'a pas de colonne « sexe » : on ne garde que « T » (ensemble)
WHERE e.sexe = 'T'
-- Si la ligne (région, secteur, période) existe déjà (par exemple les
-- demandeurs d'emploi de la section 5), on complète l'effectif sans
-- toucher aux demandeurs
ON CONFLICT (id_region, id_secteur, id_temps)
DO UPDATE SET effectif_salarie = EXCLUDED.effectif_salarie;


