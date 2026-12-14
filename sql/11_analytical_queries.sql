-- ==============================================================================================================
-- PROJET 01 : ENTREPOT DE DONNEES EMPLOI ET SALAIRES EN FRANCE
-- Fichier : sql/11_analytical_queries.sql
-- Contenu : 12 requetes analytiques commentees
-- Base    : PostgreSQL (tables dim_region, dim_departement, dim_secteur, dim_temps, fact_emploi, fact_salaire)
-- ==============================================================================================================

-- CONVENTIONS DU PROJET (à connaitre pour lire les requetes)
--   * Alias des tables : f = fact, r = region, s = secteur, t = temps.
--   * dim_temps.trimestre : 0 = annee complete (salaires, annuels),
--                           4 = emploi de fin d'annee (INSEE),
--                           1 a 4 = trimestres (demandeurs d'emploi).
--   * dim_secteur.code_secteur = 'TOUS' : total tous secteurs confondus.
--   * dim_region.code_region = 'FR' : France entiere (hors Mayotte). on l'EXCLUT des classements entre regions (ce n'est pas une region)
--     et on l'UTILISE pour les analyses au niveau national.
--   * fact_salaire.sexe : 'Ensemble', 'Femmes' ou 'Hommes'.
--   * Salaires : net annuel moyen en equivalent temps plein, en euros courants (non corriges de l'inflation), secteur prive, hors Mayotte.
--   * Valeurs manquantes : les « nd » de la source sont des NULL. On les filtre avec IS NOT NULL quand on classe ou on calcule.
--   * Annees couvertes : salaires 1996 a 2022, emploi 1989 a 2023.
--
-- NOTIONS SQL COUVERTES
--   Jointures (INNER JOIN, LEFT JOIN, CROSS JOIN), GROUP BY / HAVING,
--   CTE (WITH), fonctions de fenetre (LAG, RANK, ROW_NUMBER, AVG OVER,
--   cadre de fenetre ROWS BETWEEN), agregation conditionnelle (FILTER),
--   sous-requete, NULLIF.
-- =====================================================================


-- =====================================================================
-- Q1 - Emploi salarie par region (fin d'annee)
-- Question : combien de salaries compte chaque region, annee par annee ?
-- Notions  : jointures sur les 3 dimensions, filtre, tri.
-- Lecture  : une ligne par region et par annee, classee de la plus
--            grande a la plus petite region pour chaque annee.
-- Precaution : on lit directement le total du secteur 'TOUS' au lieu de
--            sommer les 17 secteurs. Un controle a montre que les deux
--            donnent le meme resultat (0 ecart sur 630 comparaisons).
-- =====================================================================
SELECT r.nom_region,
       t.annee,
       f.effectif_salarie
FROM fact_emploi f
JOIN dim_region  r ON r.id_region  = f.id_region
JOIN dim_secteur s ON s.id_secteur = f.id_secteur
JOIN dim_temps   t ON t.id_temps   = f.id_temps
WHERE s.code_secteur = 'TOUS'          -- total tous secteurs
  AND t.trimestre = 4                  -- emploi de fin d'annee
  AND r.code_region <> 'FR'            -- on exclut la ligne « France »
  AND f.effectif_salarie IS NOT NULL
ORDER BY t.annee DESC, f.effectif_salarie DESC;


-- =====================================================================
-- Q2 - Evolution annuelle de l'emploi (en %)
-- Question : l'emploi de chaque region progresse-t-il d'une annee sur
--            l'autre, et de combien ?
-- Notions  : fonction de fenetre LAG, PARTITION BY, clause WINDOW, NULLIF.
-- Lecture  : evolution_pct = variation en % par rapport a l'annee
--            precedente. Elle est NULL pour la premiere annee de chaque
--            region (aucune annee precedente a comparer).
-- Explication de LAG : LAG(colonne) OVER (...) va chercher la valeur de
--            la ligne precedente DANS LE MEME GROUPE. Ici, le groupe est
--            la region (PARTITION BY) et l'ordre est l'annee (ORDER BY).
-- NULLIF(x, 0) : renvoie NULL si x vaut 0, ce qui evite une division par
--            zero.
-- =====================================================================
SELECT r.nom_region,
       t.annee,
       f.effectif_salarie,
       ROUND(100.0 * (f.effectif_salarie - LAG(f.effectif_salarie) OVER w)
             / NULLIF(LAG(f.effectif_salarie) OVER w, 0), 2) AS evolution_pct
FROM fact_emploi f
JOIN dim_region  r ON r.id_region  = f.id_region
JOIN dim_secteur s ON s.id_secteur = f.id_secteur
JOIN dim_temps   t ON t.id_temps   = f.id_temps
WHERE s.code_secteur = 'TOUS'
  AND t.trimestre = 4
  AND r.code_region <> 'FR'
  AND f.effectif_salarie IS NOT NULL
WINDOW w AS (PARTITION BY r.id_region ORDER BY t.annee)   -- fenetre reutilisee
ORDER BY r.nom_region, t.annee;


-- =====================================================================
-- Q3 - Classement des regions par salaire moyen en 2022
-- Question : quelles regions paient le mieux ?
-- Notions  : fonction de fenetre RANK.
-- Lecture  : rang 1 = salaire le plus eleve. RANK donne le meme rang aux
--            ex aequo et saute le rang suivant (1, 2, 2, 4). DENSE_RANK
--            ne saute pas (1, 2, 2, 3). ROW_NUMBER donne des numeros
--            uniques (1, 2, 3, 4) meme en cas d'egalite.
-- Precaution : salaires regionaux = region de RESIDENCE du salarie (et non
--            region du lieu de travail). Les regions d'outre-mer peuvent
--            etre absentes si le salaire est « nd ».
-- =====================================================================
SELECT r.nom_region,
       f.salaire_moyen,
       RANK() OVER (ORDER BY f.salaire_moyen DESC) AS rang
FROM fact_salaire f
JOIN dim_region  r ON r.id_region  = f.id_region
JOIN dim_secteur s ON s.id_secteur = f.id_secteur
JOIN dim_temps   t ON t.id_temps   = f.id_temps
WHERE s.code_secteur = 'TOUS'
  AND f.sexe = 'Ensemble'
  AND t.trimestre = 0                  -- salaires annuels
  AND t.annee = 2022
  AND r.code_region <> 'FR'
  AND f.salaire_moyen IS NOT NULL
ORDER BY rang;


-- =====================================================================
-- Q4 - Ecart de salaire femmes / hommes par region en 2022
-- Question : dans quelles regions l'ecart de remuneration est-il le plus
--            marque ?
-- Notions  : CTE (WITH), agregation conditionnelle FILTER.
-- Explication de FILTER : AVG(x) FILTER (WHERE condition) calcule la
--            moyenne seulement sur les lignes qui respectent la
--            condition. C'est un moyen de « tourner » les lignes Femmes
--            et Hommes en deux colonnes cote a cote.
-- Explication de la CTE : le bloc WITH ... AS (...) cree une table
--            temporaire nommee par_sexe, utilisee juste apres.
-- Lecture  : ecart_pct = (salaire hommes - salaire femmes) / salaire hommes.
--            Plus il est eleve, plus les hommes sont avantages.
-- Precaution : salaires en moyenne, sans tenir compte du temps de travail
--            ni du poste : l'ecart observe n'est pas un ecart « toutes
--            choses egales par ailleurs ».
-- =====================================================================
WITH par_sexe AS (
    SELECT f.id_region,
           AVG(f.salaire_moyen) FILTER (WHERE f.sexe = 'Femmes') AS salaire_femmes,
           AVG(f.salaire_moyen) FILTER (WHERE f.sexe = 'Hommes') AS salaire_hommes
    FROM fact_salaire f
    JOIN dim_secteur s ON s.id_secteur = f.id_secteur
    JOIN dim_temps   t ON t.id_temps   = f.id_temps
    WHERE s.code_secteur = 'TOUS'
      AND t.trimestre = 0
      AND t.annee = 2022
    GROUP BY f.id_region
)
SELECT r.nom_region,
       ROUND(p.salaire_femmes, 0) AS salaire_femmes,
       ROUND(p.salaire_hommes, 0) AS salaire_hommes,
       ROUND(100.0 * (p.salaire_hommes - p.salaire_femmes) / p.salaire_hommes, 1) AS ecart_pct
FROM par_sexe p
JOIN dim_region r ON r.id_region = p.id_region
WHERE r.code_region <> 'FR'
  AND p.salaire_hommes IS NOT NULL
ORDER BY ecart_pct DESC;


-- =====================================================================
-- Q5 - Secteurs payes au-dessus de la moyenne « tous secteurs »
-- Question : quels grands secteurs (Industrie, Construction, Commerce,
--            Services) ont un salaire moyen superieur a l'ensemble ?
-- Notions  : GROUP BY, HAVING, sous-requete.
-- Difference WHERE / HAVING : WHERE filtre les lignes AVANT le
--            regroupement ; HAVING filtre les groupes APRES le calcul
--            des agregats (ici, la moyenne de chaque secteur).
-- Lecture  : moyenne sur les annees 1996 a 2022 pour la France entiere.
-- Precaution : la moyenne porte sur des euros courants de 27 annees :
--            la comparaison ENTRE secteurs est valable, mais le niveau
--            moyen n'a pas de sens economique precis. Les secteurs S1 a
--            S4 (4 postes) forment une nomenclature distincte de celle
--            de l'emploi (17 postes) : on ne les croise pas.
-- =====================================================================
SELECT s.libelle_secteur,
       ROUND(AVG(f.salaire_moyen), 0) AS salaire_moyen_1996_2022
FROM fact_salaire f
JOIN dim_region  r ON r.id_region  = f.id_region
JOIN dim_secteur s ON s.id_secteur = f.id_secteur
WHERE r.code_region = 'FR'
  AND f.sexe = 'Ensemble'
  AND s.code_secteur IN ('S1', 'S2', 'S3', 'S4')
GROUP BY s.libelle_secteur
HAVING AVG(f.salaire_moyen) > (
        -- sous-requete : salaire moyen « tous secteurs », meme perimetre
        SELECT AVG(f2.salaire_moyen)
        FROM fact_salaire f2
        JOIN dim_region  r2 ON r2.id_region  = f2.id_region
        JOIN dim_secteur s2 ON s2.id_secteur = f2.id_secteur
        WHERE r2.code_region = 'FR'
          AND f2.sexe = 'Ensemble'
          AND s2.code_secteur = 'TOUS')
ORDER BY salaire_moyen_1996_2022 DESC;


-- =====================================================================
-- Q6 - Ecart de chaque region au salaire moyen national (2022)
-- Question : de combien le salaire de chaque region s'eloigne-t-il de
--            celui de la France entiere ?
-- Notions  : CTE enchainees, CROSS JOIN.
-- Explication de CROSS JOIN : associe chaque ligne d'une table a TOUTES
--            les lignes de l'autre. Ici la CTE « france » n'a qu'une
--            ligne : on la colle donc a chaque region pour pouvoir
--            comparer.
-- Lecture  : ecart_france_pct positif = region mieux payee que la France.
-- =====================================================================
WITH base AS (
    SELECT r.code_region, r.nom_region, f.salaire_moyen
    FROM fact_salaire f
    JOIN dim_region  r ON r.id_region  = f.id_region
    JOIN dim_secteur s ON s.id_secteur = f.id_secteur
    JOIN dim_temps   t ON t.id_temps   = f.id_temps
    WHERE s.code_secteur = 'TOUS'
      AND f.sexe = 'Ensemble'
      AND t.trimestre = 0
      AND t.annee = 2022
      AND f.salaire_moyen IS NOT NULL
),
france AS (
    SELECT salaire_moyen AS salaire_france
    FROM base
    WHERE code_region = 'FR'
)
SELECT b.nom_region,
       b.salaire_moyen,
       fr.salaire_france,
       ROUND(100.0 * (b.salaire_moyen / fr.salaire_france - 1), 1) AS ecart_france_pct
FROM base b
CROSS JOIN france fr
WHERE b.code_region <> 'FR'
ORDER BY ecart_france_pct DESC;


-- =====================================================================
-- Q7 - Demandeurs d'emploi pour 100 salaries (2023)
-- Question : quelle est la pression sur le marche du travail par region ?
-- Notions  : jointures, calcul d'un ratio, NULLIF.
-- Particularite : pour (region, secteur 'TOUS', trimestre 4), la MEME
--            ligne de fact_emploi contient l'effectif salarie (INSEE) et
--            le nombre de demandeurs d'emploi (France Travail). Les deux
--            mesures sont donc cote a cote, sans second calcul.
-- Precaution : ce n'est PAS un taux de chomage. Les demandeurs inscrits
--            (France Travail) et les salaries (INSEE, lieu de travail)
--            n'ont pas le meme perimetre. Utiliser ce ratio pour comparer
--            les regions entre elles, pas comme un taux officiel.
--            Les donnees France Travail ont aussi une rupture de serie en
--            2025 (hors de cette annee d'analyse).
-- =====================================================================
SELECT r.nom_region,
       f.nb_demandeurs_emploi,
       f.effectif_salarie,
       ROUND(100.0 * f.nb_demandeurs_emploi / NULLIF(f.effectif_salarie, 0), 1)
           AS demandeurs_pour_100_salaries
FROM fact_emploi f
JOIN dim_region  r ON r.id_region  = f.id_region
JOIN dim_secteur s ON s.id_secteur = f.id_secteur
JOIN dim_temps   t ON t.id_temps   = f.id_temps
WHERE s.code_secteur = 'TOUS'
  AND t.trimestre = 4
  AND t.annee = 2023
  AND r.code_region <> 'FR'
  AND f.nb_demandeurs_emploi IS NOT NULL
  AND f.effectif_salarie IS NOT NULL
ORDER BY demandeurs_pour_100_salaries DESC;


-- =====================================================================
-- Q8 - Nombre de departements par region
-- Question : combien de departements compte chaque region ?
-- Notions  : LEFT JOIN, COUNT, GROUP BY.
-- Explication de LEFT JOIN : garde TOUTES les lignes de la table de
--            gauche (dim_region), meme si aucune ligne de droite ne
--            correspond. Une region sans departement apparait avec 0
--            (c'est le cas de la ligne « France entiere » ou de Mayotte).
--            Un INNER JOIN, lui, les ferait disparaitre.
-- COUNT(d.id_departement) compte les departements trouves ; COUNT(*)
--            compterait aussi la ligne vide : d'ou le choix de la colonne.
-- =====================================================================
SELECT r.nom_region,
       COUNT(d.id_departement) AS nb_departements
FROM dim_region r
LEFT JOIN dim_departement d ON d.id_region = r.id_region
GROUP BY r.nom_region
ORDER BY nb_departements DESC, r.nom_region;


-- =====================================================================
-- Q9 - Premier secteur employeur de chaque region (2023)
-- Question : quel secteur emploie le plus de salaries dans chaque region ?
-- Notions  : ROW_NUMBER avec PARTITION BY, CTE, filtre sur le rang.
-- Explication : on numerote les secteurs dans chaque region, du plus
--            gros effectif au plus petit (ROW_NUMBER ... PARTITION BY).
--            On ne garde ensuite que le numero 1. On ne peut pas filtrer
--            directement sur une fonction de fenetre dans le WHERE :
--            c'est pourquoi on passe par une CTE.
-- Precaution : on ne retient que les 17 secteurs detailles de l'emploi
--            (codes commencant par T, sauf 'TOUS'). Les regroupements
--            TBE et TGU n'ont pas ete charges dans la base.
-- =====================================================================
WITH classement AS (
    SELECT r.nom_region,
           s.libelle_secteur,
           f.effectif_salarie,
           ROW_NUMBER() OVER (PARTITION BY r.id_region
                              ORDER BY f.effectif_salarie DESC) AS rang
    FROM fact_emploi f
    JOIN dim_region  r ON r.id_region  = f.id_region
    JOIN dim_secteur s ON s.id_secteur = f.id_secteur
    JOIN dim_temps   t ON t.id_temps   = f.id_temps
    WHERE s.code_secteur LIKE 'T%'
      AND s.code_secteur <> 'TOUS'
      AND t.trimestre = 4
      AND t.annee = 2023
      AND r.code_region <> 'FR'
      AND f.effectif_salarie IS NOT NULL
)
SELECT nom_region, libelle_secteur, effectif_salarie
FROM classement
WHERE rang = 1
ORDER BY nom_region;


-- =====================================================================
-- Q10 - Regions dont l'emploi recule deux annees de suite
-- Question : quelles regions ont connu deux baisses consecutives de
--            l'emploi salarie ?
-- Notions  : CTE enchainees, deux niveaux de LAG.
-- Explication : 1) emploi : effectif par region et annee ;
--               2) variations : difference avec l'annee precedente ;
--               3) deux_ans : on recupere aussi la variation de l'annee
--                  precedente, pour tester « deux baisses de suite ».
--            Chaque etape de LAG doit etre dans une CTE distincte, car
--            une fonction de fenetre ne peut pas etre utilisee dans un
--            WHERE ni imbriquee directement dans une autre.
-- Lecture  : chaque ligne = une annee ou la region a baisse, apres avoir
--            deja baisse l'annee precedente.
-- =====================================================================
WITH emploi AS (
    SELECT r.id_region, r.nom_region, t.annee, f.effectif_salarie
    FROM fact_emploi f
    JOIN dim_region  r ON r.id_region  = f.id_region
    JOIN dim_secteur s ON s.id_secteur = f.id_secteur
    JOIN dim_temps   t ON t.id_temps   = f.id_temps
    WHERE s.code_secteur = 'TOUS'
      AND t.trimestre = 4
      AND r.code_region <> 'FR'
      AND f.effectif_salarie IS NOT NULL
),
variations AS (
    SELECT id_region, nom_region, annee,
           effectif_salarie - LAG(effectif_salarie)
               OVER (PARTITION BY id_region ORDER BY annee) AS variation
    FROM emploi
),
deux_ans AS (
    SELECT nom_region, annee, variation,
           LAG(variation) OVER (PARTITION BY id_region ORDER BY annee)
               AS variation_precedente
    FROM variations
)
SELECT nom_region, annee, variation_precedente, variation
FROM deux_ans
WHERE variation < 0
  AND variation_precedente < 0
ORDER BY annee, nom_region;


-- =====================================================================
-- Q11 - Evolution de l'ecart de salaire femmes / hommes en France
-- Question : l'ecart de remuneration se reduit-il avec le temps ?
-- Notions  : agregation conditionnelle FILTER (sans CTE), GROUP BY annee.
-- Explication : on a une seule valeur par annee et par sexe pour la
--            France ; MAX(...) FILTER (...) sert simplement a la placer
--            dans sa colonne.
-- Lecture  : ecart_pct en baisse au fil des annees = ecart qui se reduit.
-- Precaution : euros courants ; l'ecart en % est neanmoins comparable
--            d'une annee a l'autre (le pourcentage neutralise l'inflation).
-- =====================================================================
SELECT t.annee,
       MAX(f.salaire_moyen) FILTER (WHERE f.sexe = 'Femmes') AS salaire_femmes,
       MAX(f.salaire_moyen) FILTER (WHERE f.sexe = 'Hommes') AS salaire_hommes,
       ROUND(100.0 *
             (MAX(f.salaire_moyen) FILTER (WHERE f.sexe = 'Hommes')
            - MAX(f.salaire_moyen) FILTER (WHERE f.sexe = 'Femmes'))
             / MAX(f.salaire_moyen) FILTER (WHERE f.sexe = 'Hommes'), 1) AS ecart_pct
FROM fact_salaire f
JOIN dim_region  r ON r.id_region  = f.id_region
JOIN dim_secteur s ON s.id_secteur = f.id_secteur
JOIN dim_temps   t ON t.id_temps   = f.id_temps
WHERE r.code_region = 'FR'
  AND s.code_secteur = 'TOUS'
  AND t.trimestre = 0
GROUP BY t.annee
ORDER BY t.annee;


-- =====================================================================
-- Q12 - Salaire moyen national et moyenne mobile sur 3 ans
-- Question : quelle est la tendance du salaire, une fois les variations
--            d'une annee a l'autre lissees ?
-- Notions  : cadre de fenetre (ROWS BETWEEN ... AND ...).
-- Explication : AVG(...) OVER (ORDER BY annee ROWS BETWEEN 2 PRECEDING
--            AND CURRENT ROW) calcule la moyenne de la ligne courante et
--            des deux lignes precedentes : une « fenetre glissante » de
--            3 annees.
-- Precaution : pour les deux premieres annees, la fenetre est incomplete
--            (1 puis 2 valeurs) : la moyenne mobile y est moins fiable.
--            Euros courants.
-- =====================================================================
SELECT t.annee,
       f.salaire_moyen,
       ROUND(AVG(f.salaire_moyen) OVER (ORDER BY t.annee
                                        ROWS BETWEEN 2 PRECEDING AND CURRENT ROW), 0)
           AS moyenne_mobile_3_ans
FROM fact_salaire f
JOIN dim_region  r ON r.id_region  = f.id_region
JOIN dim_secteur s ON s.id_secteur = f.id_secteur
JOIN dim_temps   t ON t.id_temps   = f.id_temps
WHERE r.code_region = 'FR'
  AND s.code_secteur = 'TOUS'
  AND f.sexe = 'Ensemble'
  AND t.trimestre = 0
ORDER BY t.annee;
