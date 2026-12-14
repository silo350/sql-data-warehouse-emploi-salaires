-- =====================================================================
-- PROJET 01 : ENTREPOT DE DONNEES EMPLOI ET SALAIRES EN FRANCE
-- Fichier : sql/12_views.sql  
-- Contenu : 3 vues SQL
-- =====================================================================
--
-- CONVENTIONS RAPPELEES
--   * trimestre 4 = emploi de fin d'annee ; trimestre 0 = salaires annuels.
--   * code_secteur 'TOUS' = total tous secteurs.
--   * Salaires : net annuel moyen en equivalent temps plein, euros courants.
--   * Les vues contiennent la ligne 'FR' (France entiere) : filtrez
--     code_region <> 'FR' pour comparer uniquement des regions.
-- =====================================================================


-- =====================================================================
-- VUE 1 - v_emploi_region_annee
-- Role : emploi salarie et demandeurs d'emploi par region, a chaque
--        fin d'annee.
-- Colonnes : code_region, nom_region, annee, effectif_salarie,
--            nb_demandeurs_emploi.
-- =====================================================================
CREATE OR REPLACE VIEW v_emploi_region_annee AS
SELECT r.code_region,
       r.nom_region,
       t.annee,
       f.effectif_salarie,
       f.nb_demandeurs_emploi
FROM fact_emploi f
JOIN dim_region  r ON r.id_region  = f.id_region
JOIN dim_secteur s ON s.id_secteur = f.id_secteur
JOIN dim_temps   t ON t.id_temps   = f.id_temps
WHERE s.code_secteur = 'TOUS'   -- total tous secteurs
  AND t.trimestre = 4;          -- fin d'annee

-- Test : les 10 premieres lignes
-- SELECT * FROM v_emploi_region_annee ORDER BY annee DESC, effectif_salarie DESC LIMIT 10;


-- =====================================================================
-- VUE 2 - v_ecart_salarial_region
-- Role : salaires des femmes et des hommes par region et par annee, avec
--        l'ecart en pourcentage.
-- Colonnes : code_region, nom_region, annee, salaire_femmes,
--            salaire_hommes, ecart_pct.
-- Explication : la sous-requete « x » met les salaires Femmes et Hommes
--            dans deux colonnes (agregation conditionnelle FILTER) ; la
--            requete exterieure calcule ensuite l'ecart. On passe par une
--            sous-requete car un alias (salaire_femmes) ne peut pas etre
--            reutilise dans le meme SELECT.
-- Lecture : ecart_pct = (hommes - femmes) / hommes, en %.
-- =====================================================================
CREATE OR REPLACE VIEW v_ecart_salarial_region AS
SELECT x.code_region,
       x.nom_region,
       x.annee,
       x.salaire_femmes,
       x.salaire_hommes,
       ROUND(100.0 * (x.salaire_hommes - x.salaire_femmes)
             / NULLIF(x.salaire_hommes, 0), 1) AS ecart_pct
FROM (
    SELECT r.code_region,
           r.nom_region,
           t.annee,
           AVG(f.salaire_moyen) FILTER (WHERE f.sexe = 'Femmes') AS salaire_femmes,
           AVG(f.salaire_moyen) FILTER (WHERE f.sexe = 'Hommes') AS salaire_hommes
    FROM fact_salaire f
    JOIN dim_region  r ON r.id_region  = f.id_region
    JOIN dim_secteur s ON s.id_secteur = f.id_secteur
    JOIN dim_temps   t ON t.id_temps   = f.id_temps
    WHERE s.code_secteur = 'TOUS'
      AND t.trimestre = 0
    GROUP BY r.code_region, r.nom_region, t.annee
) x;

-- Test : l'ecart par region pour 2022, du plus marque au moins marque
-- SELECT * FROM v_ecart_salarial_region
-- WHERE annee = 2022 AND code_region <> 'FR' AND ecart_pct IS NOT NULL
-- ORDER BY ecart_pct DESC;


-- =====================================================================
-- VUE 3 - v_indicateurs_region
-- Role : tableau d'indicateurs par region et par annee (emploi,
--        demandeurs d'emploi, pression sur le marche du travail, salaire
--        moyen). 
-- Colonnes : code_region, nom_region, annee, effectif_salarie, nb_demandeurs_emploi, demandeurs_pour_100_salaries,
--            salaire_moyen.
-- Explication : deux CTE preparent les donnees d'emploi et de salaires
--            (leur granularite est differente : trimestre 4 et trimestre
--            0). On les rapproche par region et par annee avec un
--            FULL OUTER JOIN, qui garde les annees presentes dans l'une
--            OU l'autre source (l'emploi va de 1989 a 2023, les salaires
--            de 1996 a 2022).
-- Precaution : demandeurs_pour_100_salaries n'est pas un taux de chomage.
--            Le salaire est celui de la region de RESIDENCE, l'emploi est
--            localise au lieu de TRAVAIL.
-- =====================================================================
CREATE OR REPLACE VIEW v_indicateurs_region AS
WITH emploi AS (
    SELECT f.id_region, t.annee, f.effectif_salarie, f.nb_demandeurs_emploi
    FROM fact_emploi f
    JOIN dim_secteur s ON s.id_secteur = f.id_secteur
    JOIN dim_temps   t ON t.id_temps   = f.id_temps
    WHERE s.code_secteur = 'TOUS'
      AND t.trimestre = 4
),
salaire AS (
    SELECT f.id_region, t.annee, f.salaire_moyen
    FROM fact_salaire f
    JOIN dim_secteur s ON s.id_secteur = f.id_secteur
    JOIN dim_temps   t ON t.id_temps   = f.id_temps
    WHERE s.code_secteur = 'TOUS'
      AND f.sexe = 'Ensemble'
      AND t.trimestre = 0
)
SELECT r.code_region,
       r.nom_region,
       COALESCE(e.annee, sa.annee)  AS annee,
       e.effectif_salarie,
       e.nb_demandeurs_emploi,
       ROUND(100.0 * e.nb_demandeurs_emploi / NULLIF(e.effectif_salarie, 0), 1)
           AS demandeurs_pour_100_salaries,
       sa.salaire_moyen
FROM emploi e
FULL OUTER JOIN salaire sa
       ON sa.id_region = e.id_region AND sa.annee = e.annee
JOIN dim_region r
       ON r.id_region = COALESCE(e.id_region, sa.id_region);

-- Test : les indicateurs les plus recents par region
-- SELECT * FROM v_indicateurs_region
-- WHERE annee = 2022 AND code_region <> 'FR'
-- ORDER BY salaire_moyen DESC NULLS LAST;


-- =====================================================================
-- VERIFICATION : lister les vues creees (a lancer apres le script)
-- =====================================================================
-- SELECT table_name FROM information_schema.views
-- WHERE table_schema = 'public' ORDER BY table_name;