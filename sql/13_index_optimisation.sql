-- =====================================================================
-- PROJET 01 : ENTREPOT DE DONNEES EMPLOI ET SALAIRES EN FRANCE
-- Fichier : sql/13_index_optimisation.sql
-- Contenu : index, statistiques et analyse des plans d'execution
-- =====================================================================
--
-- IDEES CLES
--   * Un index est une structure qui permet a PostgreSQL de retrouver des
--     lignes sans lire toute la table (comme l'index d'un livre).
--   * EXPLAIN montre le plan que PostgreSQL CHOISIT ; EXPLAIN ANALYZE
--     EXECUTE la requete et ajoute les temps reels.
--   * Seq Scan   = lecture complete de la table.
--     Index Scan = lecture via un index.
--     Bitmap Heap Scan = variante qui lit plusieurs lignes via un index.
--   * Sur une petite table (ici quelques milliers de lignes), PostgreSQL
--     prefere souvent le Seq Scan : lire toute la table est plus rapide
--     qu'ouvrir un index. Ce n'est pas un defaut. Les index prennent leur
--     interet quand le volume augmente.
-- =====================================================================


-- =====================================================================
-- 1 - INVENTAIRE DES INDEX EXISTANTS
-- La base contient déjà les cles primaires et les contraintes 
-- UNIQUE creent automatiquement un index.
-- =====================================================================
SELECT tablename, indexname, indexdef
FROM pg_indexes
WHERE schemaname = 'public'
ORDER BY tablename, indexname;


-- =====================================================================
-- 2 - MISE A JOUR DES STATISTIQUES
-- Apres un chargement massif, il faut demander a PostgreSQL de recalculer
-- ses statistiques (nombre de lignes, repartition des valeurs). Sans elles,
-- le planificateur peut choisir un mauvais plan.
-- =====================================================================
ANALYZE;


-- =====================================================================
-- 3 - PLAN D'EXECUTION D'UNE REQUETE SIMPLE
-- Lignes d'emploi d'une seule region (Ile-de-France, code 11).
-- A regarder dans le resultat : le type de lecture (Seq Scan ou Index
-- Scan), le nombre de lignes estime (rows=) et le temps d'execution
-- (« Execution Time »).
-- =====================================================================
EXPLAIN ANALYZE
SELECT f.*
FROM fact_emploi f
WHERE f.id_region = (SELECT id_region FROM dim_region WHERE code_region = '11');


-- =====================================================================
-- 4 - PLAN D'EXECUTION D'UNE REQUETE ANALYTIQUE (jointures)
-- Il s'agit de la requete Q1 : emploi par region et par annee.
-- BUFFERS ajoute le nombre de pages lues en memoire ou sur disque.
-- =====================================================================
EXPLAIN (ANALYZE, BUFFERS)
SELECT r.nom_region, t.annee, f.effectif_salarie
FROM fact_emploi f
JOIN dim_region  r ON r.id_region  = f.id_region
JOIN dim_secteur s ON s.id_secteur = f.id_secteur
JOIN dim_temps   t ON t.id_temps   = f.id_temps
WHERE s.code_secteur = 'TOUS'
  AND t.trimestre = 4
  AND r.code_region <> 'FR'
  AND f.effectif_salarie IS NOT NULL
ORDER BY t.annee DESC, f.effectif_salarie DESC;


-- =====================================================================
-- 5 - UN INDEX SUR LES FILTRES FREQUENTS
-- Presque toutes les requetes du projet filtrent sur le secteur
-- (code 'TOUS') et sur la periode (trimestre). L'index unique existant
-- commence par id_region : il ne sert pas bien a ces filtres. On ajoute
-- donc un index qui commence par id_secteur, puis id_temps.
-- =====================================================================
CREATE INDEX IF NOT EXISTS idx_emploi_secteur_temps
    ON fact_emploi (id_secteur, id_temps);

CREATE INDEX IF NOT EXISTS idx_salaire_secteur_temps
    ON fact_salaire (id_secteur, id_temps, sexe);

ANALYZE fact_emploi;
ANALYZE fact_salaire;

-- =====================================================================
-- 6 - DEMONSTRATION : FORCER L'USAGE D'UN INDEX (a des fins de test)
-- On interdit temporairement la lecture complete pour verifier que
-- l'index est bien utilisable. Ce reglage ne vaut que pour la session
-- courante, et on le retire juste apres. NE PAS le laisser en production.
-- =====================================================================
SET enable_seqscan = off;

EXPLAIN ANALYZE
SELECT f.*
FROM fact_emploi f
WHERE f.id_region = (SELECT id_region FROM dim_region WHERE code_region = '11');

RESET enable_seqscan;

-- Si le plan affiche « Index Scan » ou « Bitmap Heap Scan » avec un nom d'index, l'index est utilisable. 
-- Le planificateur choisira de lui-meme cette voie quand les tables seront plus grandes.

-- =====================================================================
-- 7 - TAILLE DES TABLES ET DES INDEX
-- Montre le volume reel : utile pour justifier l'interpretation des plans.
-- =====================================================================
SELECT c.relname AS objet,
       CASE c.relkind WHEN 'r' THEN 'table' WHEN 'i' THEN 'index' END AS type,
       pg_size_pretty(pg_relation_size(c.oid)) AS taille,
       c.reltuples::bigint AS lignes_estimees
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname = 'public'
  AND c.relkind IN ('r', 'i')
  AND (c.relname LIKE 'fact_%' OR c.relname LIKE 'dim_%' OR c.relname LIKE 'idx_%')
ORDER BY c.relkind, pg_relation_size(c.oid) DESC;

