-- =====================================================================
-- PROJET 01 : ENTREPÔT DE DONNÉES EMPLOI ET SALAIRES EN FRANCE
-- Fichier : sql/10_controle_qualite_donnees.sql
-- Rôle    : vérifier la structure de la base et la qualité des données
--           chargées par 09_chargement_donnees.sql.
-- Exécution : une requête à la fois (sélection, puis F5), sauf les blocs
--           UNION ALL, qui s'exécutent d'un coup.
-- Les valeurs « attendues » sont celles obtenues lors du chargement
-- réel du projet (voir README, section « Contrôles qualité »).
-- =====================================================================


-- =====================================================================
-- 1. STRUCTURE DES TABLES DU MODÈLE
-- information_schema.columns est un catalogue système : il décrit, pour
-- chaque colonne de la base, son type et si elle accepte les valeurs
-- vides. is_nullable = 'NO' signifie que la colonne est obligatoire.
-- À comparer avec le schéma relationnel (docs/schema_relationnel.png).
-- =====================================================================
SELECT table_name,
       ordinal_position,           -- position de la colonne dans la table
       column_name,
       data_type,
       character_maximum_length,   -- longueur maximale pour les colonnes varchar
       is_nullable
FROM information_schema.columns
WHERE table_schema = 'public'
  AND table_name IN ('dim_region', 'dim_departement', 'dim_secteur',
                     'dim_temps', 'fact_emploi', 'fact_salaire')
ORDER BY table_name, ordinal_position;

-- Contraintes d'intégrité (clés primaires, étrangères, unicité, contrôles)
SELECT conrelid::regclass AS table_nom,
       conname            AS nom_contrainte,
       CASE contype WHEN 'p' THEN 'clé primaire'
                    WHEN 'f' THEN 'clé étrangère'
                    WHEN 'u' THEN 'unicité'
                    WHEN 'c' THEN 'contrôle (CHECK)' END AS type_contrainte
FROM pg_constraint
WHERE connamespace = 'public'::regnamespace
  AND conrelid::regclass::text IN ('dim_region', 'dim_departement', 'dim_secteur',
                                   'dim_temps', 'fact_emploi', 'fact_salaire')
ORDER BY table_nom, type_contrainte, nom_contrainte;


-- =====================================================================
-- 2. VOLUMES : nombre de lignes de chaque table
-- Comparer chaque résultat à la valeur attendue.
-- =====================================================================
SELECT 'dim_region (attendu 19)'          AS controle, COUNT(*)::text AS resultat FROM dim_region
UNION ALL SELECT 'dim_departement (attendu 100)',  COUNT(*)::text FROM dim_departement
UNION ALL SELECT 'dim_secteur (attendu 22)',       COUNT(*)::text FROM dim_secteur
UNION ALL SELECT 'dim_temps (attendu 157)',        COUNT(*)::text FROM dim_temps
UNION ALL SELECT 'fact_emploi (attendu 13050)',    COUNT(*)::text FROM fact_emploi
UNION ALL SELECT 'fact_salaire (attendu 1782)',    COUNT(*)::text FROM fact_salaire;


-- =====================================================================
-- 3. VALEURS RENSEIGNÉES ET VALEURS MANQUANTES
-- COUNT(colonne) ignore les NULL : l'écart avec COUNT(*) donne le nombre
-- de valeurs manquantes.
-- =====================================================================
-- Salaires : 1 734 renseignés et 48 « nd » (régions d'outre-mer)
SELECT COUNT(*)                         AS nb_lignes,
       COUNT(salaire_moyen)             AS nb_avec_salaire,
       COUNT(*) - COUNT(salaire_moyen)  AS nb_nd
FROM fact_salaire;

-- Emploi : 11 340 effectifs, 2 214 nombres de demandeurs d'emploi.
-- Les 1 710 lignes sans effectif sont les trimestres de France Travail
-- qui n'ont pas d'emploi INSEE correspondant.
SELECT COUNT(*)                                          AS nb_lignes,
       COUNT(effectif_salarie)                           AS effectifs_renseignes,
       COUNT(nb_demandeurs_emploi)                       AS demandeurs_renseignes,
       COUNT(*) FILTER (WHERE effectif_salarie IS NULL)  AS sans_effectif
FROM fact_emploi;

-- Répartition des salaires manquants par région : ils ne doivent concerner
-- que les régions d'outre-mer (codes 01 à 04)
SELECT r.code_region, r.nom_region, COUNT(*) AS nb_nd
FROM fact_salaire f
JOIN dim_region r ON r.id_region = f.id_region
WHERE f.salaire_moyen IS NULL
GROUP BY r.code_region, r.nom_region
ORDER BY r.code_region;


-- =====================================================================
-- 4. RAPPROCHEMENT SOURCE / CIBLE (tant que les tables de passage existent)
-- Principe : chercher les lignes de la source qui n'ont PAS trouvé de
-- correspondance dans la dimension. LEFT JOIN ... WHERE ... IS NULL
-- renvoie ce qui manque. Chaque requête doit renvoyer 0 ligne.
-- =====================================================================
-- Régions des salaires sans correspondance dans dim_region (attendu : aucune)
SELECT DISTINCT e.region
FROM stg_salaire_region e
LEFT JOIN dim_region r
       ON r.code_region = CASE WHEN e.region = 'E' THEN 'FR'
                               ELSE LPAD(REPLACE(e.region, 'R', ''), 2, '0') END
WHERE r.id_region IS NULL;

-- Régions de France Travail sans correspondance. Attendu : uniquement
-- « Total France métropolitaine », écartée volontairement
SELECT DISTINCT d.code_region
FROM stg_demandeurs d
LEFT JOIN dim_region r
       ON r.code_region = CASE WHEN d.code_region = 'Total France' THEN 'FR' ELSE d.code_region END
WHERE r.id_region IS NULL;


-- =====================================================================
-- 5. COHÉRENCE DES DONNÉES D'EMPLOI
-- =====================================================================
-- 5a) La somme des 17 secteurs doit être égale au total « TOUS »
--     (attendu : 630 comparaisons et 0 écart)
WITH s AS (
    SELECT f.id_region, f.id_temps, SUM(f.effectif_salarie) AS somme_secteurs
    FROM fact_emploi f JOIN dim_secteur d ON d.id_secteur = f.id_secteur
    WHERE d.code_secteur <> 'TOUS' AND f.effectif_salarie IS NOT NULL
    GROUP BY f.id_region, f.id_temps
), t AS (
    SELECT f.id_region, f.id_temps, f.effectif_salarie AS total
    FROM fact_emploi f JOIN dim_secteur d ON d.id_secteur = f.id_secteur
    WHERE d.code_secteur = 'TOUS' AND f.effectif_salarie IS NOT NULL
)
SELECT COUNT(*) AS comparaisons,
       COUNT(*) FILTER (WHERE s.somme_secteurs <> t.total) AS ecarts
FROM s JOIN t ON t.id_region = s.id_region AND t.id_temps = s.id_temps;

-- 5b) La ligne « France » doit correspondre à la somme des 17 régions
--     (identique en 2021, 2022 et 2023). Les années 2024 et 2025 sont
--     vides : l'emploi INSEE s'arrête en 2023.
SELECT tp.annee,
       SUM(CASE WHEN r.code_region = 'FR'  THEN f.effectif_salarie END) AS france,
       SUM(CASE WHEN r.code_region <> 'FR' THEN f.effectif_salarie END) AS somme_regions
FROM fact_emploi f
JOIN dim_region  r  ON r.id_region  = f.id_region
JOIN dim_secteur s  ON s.id_secteur = f.id_secteur
JOIN dim_temps   tp ON tp.id_temps  = f.id_temps
WHERE s.code_secteur = 'TOUS' AND tp.trimestre = 4
GROUP BY tp.annee
ORDER BY tp.annee DESC
LIMIT 5;


-- =====================================================================
-- 6. VALEURS DE RÉFÉRENCE ET VALEURS ABERRANTES
-- =====================================================================
-- 6a) Salaire France, tous secteurs, ensemble, 1996 : 18 461 euros
--     (identique à la première ligne de EQTP04.csv et EQTP07.csv)
SELECT t.annee, r.nom_region, f.sexe, f.salaire_moyen
FROM fact_salaire f
JOIN dim_region  r ON r.id_region  = f.id_region
JOIN dim_secteur s ON s.id_secteur = f.id_secteur
JOIN dim_temps   t ON t.id_temps   = f.id_temps
WHERE r.code_region = 'FR' AND s.code_secteur = 'TOUS'
  AND t.annee = 1996 AND t.trimestre = 0 AND f.sexe = 'Ensemble';

-- 6b) Salaires annuels hors d'une plage plausible (attendu : aucune ligne).
--     Il s'agit de salaires NETS ANNUELS : de l'ordre de 18 000 à 40 000
--     euros. Le seuil 5 000 - 100 000 est volontairement large.
SELECT *
FROM fact_salaire
WHERE salaire_moyen IS NOT NULL
  AND (salaire_moyen < 5000 OR salaire_moyen > 100000);

-- 6c) Comparer une valeur de demandeurs d'emploi avec le csv : Corse
--     (code 94), 1996-T1, catégorie ABC, tous sexes
SELECT t.annee, t.trimestre, r.nom_region, f.nb_demandeurs_emploi
FROM fact_emploi f
JOIN dim_region r ON r.id_region = f.id_region
JOIN dim_temps  t ON t.id_temps  = f.id_temps
WHERE r.code_region = '94' AND t.annee = 1996 AND t.trimestre = 1;
