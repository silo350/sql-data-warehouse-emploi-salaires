-- =====================================================================
-- PROJET 01 : ENTREPÔT DE DONNÉES EMPLOI ET SALAIRES EN FRANCE
-- Fichier : sql/08_tables_de_passage.sql
-- Rôle    : créer les tables de passage (« staging ») qui reçoivent les
--           csv tels quels, avant leur transformation par 09_chargement_donnees.sql.
-- Ordre   : à exécuter APRÈS 07 et AVANT 09.
-- Principe : toutes les colonnes sont en TEXT. L'import d'un csv ne peut
--           donc pas échouer à cause d'un format de nombre ou d'une valeur
--           « nd » ; la conversion en nombre se fait au chargement (09).
--           Les colonnes doivent être dans le MÊME ORDRE que l'en-tête du csv : seul cet ordre compte pour l'import, pas les noms.

-- Pour importer les CSV dans pgAdmin:
--   Clic droit sur la table, puis Import/Export Data, mode Import.
--   Filename : le fichier de data/raw/, avec son extension .csv.
--   Format : csv   Encoding : UTF8   Header : activé   Delimiter : ;
--   Avant de réimporter un fichier : TRUNCATE nom_de_la_table;
--   (sinon les lignes seraient comptées deux fois).
--
-- CORRESPONDANCE TABLE / FICHIER
--   stg_demandeurs       dares_defm_stock_region_cvs_trim.csv  (France Travail)
--   stg_emploi           T204a.csv                             (INSEE)
--   stg_salaire_region   EQTP07.csv                            (INSEE)
--   stg_salaire_secteur  EQTP04.csv                            (INSEE)
-- Le fichier dares_defm_flux_france_region_brut_trim.csv (entrées et
-- sorties des listes) n'est pas chargé dans la base.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1) Demandeurs d'emploi : stock d'inscrits à France Travail (11 colonnes)
--    En-tête du csv : Date;Code région;Région;Code département;Département;
--    Type de données;Catégorie;Sexe;Tranche d'âge;Ancienneté;
--    Nombre de demandeurs d'emploi
--    Nombre de lignes attendu après import : 281 225
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS stg_demandeurs (
    date_periode      TEXT,    -- ex. '1996-T1'
    code_region       TEXT,
    region            TEXT,
    code_departement  TEXT,
    departement       TEXT,
    type_donnees      TEXT,
    categorie         TEXT,
    sexe              TEXT,
    tranche_age       TEXT,
    anciennete        TEXT,
    nb_demandeurs     TEXT
);


-- ---------------------------------------------------------------------
-- 2) Emploi salarié en fin d'année : tableau T204a de l'INSEE (5 colonnes)
--    En-tête du csv : ANNEE4;NA17;SEXE;EFFSAL;GEO
--    Nombre de lignes attendu après import : 243 600
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS stg_emploi (
    annee4  TEXT,    -- année
    na17    TEXT,    -- secteur d'activité (17 postes)
    sexe    TEXT,    -- T = ensemble, H = hommes, F = femmes
    effsal  TEXT,    -- effectif salarié ('nd' = non disponible)
    geo     TEXT     -- zone géographique (région, département, France)
);


-- ---------------------------------------------------------------------
-- 3) Salaires par région : EQTP07 de l'INSEE (4 colonnes)
--    En-tête du csv : ANNEE1;SEXE;REGION;SALAIRE
--    Nombre de lignes attendu après import : 1 458
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS stg_salaire_region (
    annee1   TEXT,
    sexe     TEXT,    -- E = ensemble, F = femmes, H = hommes
    region   TEXT,    -- E = France entière, R1, R11... = régions
    salaire  TEXT     -- salaire net annuel moyen ('nd' = non disponible)
);


-- ---------------------------------------------------------------------
-- 4) Salaires par secteur : EQTP04 de l'INSEE (4 colonnes)
--    En-tête du csv : ANNEE1;SEXE;SECTEUR1;SALAIRE
--    Nombre de lignes attendu après import : 405
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS stg_salaire_secteur (
    annee1    TEXT,
    sexe      TEXT,   -- E = ensemble, F = femmes, H = hommes
    secteur1  TEXT,   -- E = ensemble, S1 à S4 = grands secteurs
    salaire   TEXT
);


-- ---------------------------------------------------------------------
-- VÉRIFICATION après import : nombre de lignes de chaque table
-- ---------------------------------------------------------------------
-- SELECT 'stg_demandeurs'      AS table_nom, COUNT(*) FROM stg_demandeurs      -- attendu 281225
-- UNION ALL SELECT 'stg_emploi',            COUNT(*) FROM stg_emploi            -- attendu 243600
-- UNION ALL SELECT 'stg_salaire_region',    COUNT(*) FROM stg_salaire_region    -- attendu 1458
-- UNION ALL SELECT 'stg_salaire_secteur',   COUNT(*) FROM stg_salaire_secteur;  -- attendu 405


-- ---------------------------------------------------------------------
-- NETTOYAGE (facultatif) : une fois le chargement et les contrôles
-- terminés, les tables de passage ne servent plus. Elles se recréent avec
-- ce script et se réimportent depuis data/raw/.
-- ---------------------------------------------------------------------
-- DROP TABLE IF EXISTS stg_demandeurs, stg_emploi, stg_salaire_region, stg_salaire_secteur;
