# Entrepôt de données SQL : emploi et salaires en France

Conception d'une base de données décisionnelle **PostgreSQL** (schéma en étoile) à partir de données publiques de l'INSEE et de France Travail, pour analyser l'emploi, les salaires et les demandeurs d'emploi par région.

**Technologies** : PostgreSQL, SQL (jointures, CTE, fonctions de fenêtre, vues, index), pgAdmin, Git/GitHub.

## 1. Objectif et questions d'analyse

La base permet de répondre à ces questions :

- Comment évolue l'emploi salarié par région ?
- Quels sont les salaires moyens par région et par grand secteur d'activité ?
- Quel écart de rémunération observe-t-on entre les femmes et les hommes ?
- Quelles disparités existe-t-il entre les territoires ?

## 2. Sources de données

| Source | Jeu de données | Période | Alimente |
|---|---|---|---|
| INSEE | L'emploi localisé (tableau T204A) | 1989 à 2023 | Effectif salarié par région et secteur |
| INSEE | Séries longues sur les salaires (EQTP07, EQTP04) | 1996 à 2022 | Salaire net annuel moyen par région, sexe et secteur |
| DARES / France Travail | Stock d'inscrits, France et régions, trimestriel (CVS-CJO) | 1996-T1 à 2026-T3 | Demandeurs d'emploi par région |

Le détail (liens, éditions, traitements, limites) est dans [`data/raw/SOURCES.md`](data/raw/SOURCES.md). Les fichiers bruts ne sont jamais modifiés.

**Licences** : les données de l'INSEE sont diffusées sous Licence Ouverte 2.0 (Etalab), sauf mention contraire, et le jeu de données de la Dares sous Licence Ouverte 2.0 (data.gouv.fr). Sources : Insee (emploi localisé, édition du 28/05/2025 ; séries longues sur les salaires, édition du 12/12/2024) et Dares (jeu mis à jour le 28/10/2026). Les calculs et résultats de ce projet n'engagent ni l'Insee ni la Dares.

## 3. Modèle de données

![Schéma relationnel](docs/schema_relationnel.png)

Le même modèle en diagramme texte (affiché directement par GitHub) :

```mermaid
erDiagram
    dim_region ||--o{ dim_departement : "contient"
    dim_region ||--o{ fact_emploi : "localise"
    dim_region ||--o{ fact_salaire : "localise"
    dim_secteur ||--o{ fact_emploi : "classe"
    dim_secteur ||--o{ fact_salaire : "classe"
    dim_temps ||--o{ fact_emploi : "date"
    dim_temps ||--o{ fact_salaire : "date"

    dim_region {
        int id_region PK
        varchar code_region UK
        varchar nom_region
        varchar chef_lieu
    }
    dim_departement {
        int id_departement PK
        varchar code_departement UK
        varchar nom_departement
        int id_region FK
    }
    dim_secteur {
        int id_secteur PK
        varchar code_secteur UK
        varchar libelle_secteur
    }
    dim_temps {
        int id_temps PK
        int annee
        int trimestre
    }
    fact_emploi {
        int id_emploi PK
        int id_region FK
        int id_secteur FK
        int id_temps FK
        int effectif_salarie
        int nb_demandeurs_emploi
    }
    fact_salaire {
        int id_salaire PK
        int id_region FK
        int id_secteur FK
        int id_temps FK
        varchar sexe
        numeric salaire_moyen
    }
```

Schéma en étoile : 4 tables de dimensions et 2 tables de faits.

| Table | Contenu | Grain (une ligne = ...) |
|---|---|---|
| `dim_region` | Régions et ligne `FR` (France entière) | une région |
| `dim_departement` | Départements rattachés à leur région | un département |
| `dim_secteur` | Secteurs d'activité (17 postes A17, 4 postes `S1` à `S4`, et `TOUS`) | un secteur |
| `dim_temps` | Années et trimestres | une période |
| `fact_emploi` | Effectif salarié et nombre de demandeurs d'emploi | région × secteur × période |
| `fact_salaire` | Salaire net annuel moyen en équivalent temps plein | région × secteur × période × sexe |

### Choix de modélisation

- **Identifiants techniques** (`GENERATED ALWAYS AS IDENTITY`) pour les clés primaires, et codes officiels protégés par une contrainte `UNIQUE`.
- **Contraintes nommées** (`pk_`, `fk_`, `uq_`, `ck_`) pour obtenir des messages d'erreur lisibles et garantir l'intégrité référentielle.
- **Conventions dans `dim_temps`** : le trimestre `0` désigne l'année complète (salaires annuels), le trimestre `4` rattache l'emploi de fin d'année.
- **Secteur `TOUS`** pour les données sans détail sectoriel, et région `FR` pour les séries nationales.
- **Un seul jeu de faits par thème** : les demandeurs d'emploi (trimestriels) et l'effectif salarié (annuel) partagent la table `fact_emploi`, sur la même clé région × secteur × période.
- Noms de tables avec préfixes `dim_` et `fact_`, noms de colonnes en français sans accents.

## 4. Structure du dépôt

```
sql-data-warehouse-emploi-salaires/
├── data/
│   └── raw/                 fichiers téléchargés (non modifiés) et SOURCES.md
├── sql/                     scripts à exécuter dans l'ordre de leur numéro
├── docs/
│   └── schema_relationnel.png
├── README.md
└── .gitignore
```

Scripts du dossier `sql/`, à exécuter dans l'ordre de leur numéro :

| Fichier | Contenu |
|---|---|
| `01_creation_dim_region.sql` | Création de `dim_region` |
| `02_creation_dim_departement.sql` | Création de `dim_departement` |
| `03_creation_dim_secteur.sql` | Création de `dim_secteur` |
| `04_creation_dim_temps.sql` | Création de `dim_temps` |
| `05_creation_fact_emploi.sql` | Création de `fact_emploi` et de ses index |
| `06_creation_fact_salaire.sql` | Création de `fact_salaire` et de ses index |
| `07_insert_referentiels.sql` | Insertion des régions (avec chefs-lieux), de la ligne `FR` et du secteur `TOUS` |
| `08_tables_de_passage.sql` | Création des tables de passage (`stg_...`) avant l'import des csv |
| `09_chargement_donnees.sql` | Chargement des dimensions et des tables de faits |
| `10_controle_qualite_donnees.sql` | Contrôles de structure, de volumes et de cohérence |
| `11_analytical_queries.sql` | 12 requêtes analytiques commentées |
| `12_views.sql` | Trois vues d'analyse |
| `13_index_optimisation.sql` | Index composites et analyse des plans d'exécution |

## 5. Mode d'emploi

1. Créer une base PostgreSQL vide, par exemple `entrepot_emploi_salaires`.
2. Exécuter les scripts de création des tables, puis l'insertion des régions.
3. Télécharger les fichiers listés dans `data/raw/SOURCES.md` et les placer dans `data/raw/`.
4. Créer les tables de passage et importer chaque csv (dans pgAdmin : clic droit sur la table, puis *Import/Export Data*, format csv, encodage UTF8, en-tête, séparateur `;`).
5. Exécuter le script de chargement, bloc par bloc, puis les contrôles qualité.

Les chargements sont **idempotents** : ils utilisent `ON CONFLICT ... DO UPDATE`, donc les relancer ne crée pas de doublons.

## 6. Méthode de chargement

Les csv sont d'abord importés tels quels dans des tables de passage (toutes les colonnes en texte), puis transformés par `INSERT ... SELECT` :

- les codes de région des salaires (`R1`, `R11`...) sont convertis en codes à deux chiffres ;
- les codes de sexe (`E`, `F`, `H`) deviennent `Ensemble`, `Femmes`, `Hommes` ;
- les valeurs « non disponible » (`nd`) sont conservées avec un salaire vide (`NULL`) ;
- seules les lignes « total » du fichier France Travail sont retenues (catégorie ABC, tous sexes, tous âges, toute ancienneté, niveau région) ;
- les regroupements de secteurs de l'INSEE (`TBE`, `TGU`) sont écartés pour ne pas compter deux fois les mêmes salariés.

## 7. Contrôles qualité effectués

| Contrôle | Résultat |
|---|---|
| Lignes de `fact_salaire` : 1 458 (région) + 405 (secteur) − 81 lignes communes | **1 782 lignes**, dont 1 734 avec un salaire et 48 `nd` |
| Lignes d'effectif salarié chargées dans `fact_emploi` | **11 340 lignes** (18 zones × 18 secteurs × 35 années) |
| Somme des 17 secteurs comparée au total `TOUS` | **0 écart** sur 630 comparaisons région × année |
| Ligne `FR` comparée à la somme des 17 régions (2021, 2022, 2023) | Valeurs identiques |
| Valeur de référence : salaire France, 1996, ensemble | 18 461 €, identique au fichier source |
| Demandeurs d'emploi renseignés dans `fact_emploi` | **2 214** (18 zones × 123 trimestres) |
| Nombre de départements dans `dim_departement` | **100** (96 métropolitains et 4 d'outre-mer) |

## 8. Résultats

Les résultats ci-dessous viennent des requêtes de `sql/` (euros courants, secteur privé, salaire net annuel moyen en équivalent temps plein, région de **résidence** du salarié).

**Salaires par région en 2022** (Q3)

- L'Île-de-France arrive en tête avec 38 634 €, contre 29 945 € pour Auvergne-Rhône-Alpes, deuxième région.
- La Réunion est dernière avec 25 515 €.
- Les régions d'outre-mer se répartissent sur tout le classement : Guyane 5e, Guadeloupe 13e, Martinique 14e, La Réunion 17e.

**Écart de salaire entre les femmes et les hommes en 2022** (Q4)

- Dans les 17 régions, le salaire moyen des hommes est supérieur à celui des femmes.
- L'écart, calculé comme (salaire des hommes − salaire des femmes) / salaire des hommes, va de **15,6 %** en Auvergne-Rhône-Alpes à **6,2 %** à La Réunion.
- Les quatre régions d'outre-mer ont les écarts les plus faibles (de 6,2 % à 8,7 %).
- L'Île-de-France, région la mieux rémunérée, a un écart de 12,2 %.

**À ne pas conclure de ces chiffres** : il s'agit d'écarts entre moyennes, sans tenir compte du temps de travail, du poste ni du secteur. L'INSEE publie par ailleurs, pour 2022, un écart de l'ordre de 4 % **à temps de travail et poste comparables** (Insee Focus n° 320), ce qui illustre la différence entre ces deux mesures.

Le dossier `sql/` contient 12 requêtes commentées (évolution annuelle avec `LAG`, classements avec `RANK` et `ROW_NUMBER`, CTE, `HAVING`, `FILTER`, moyenne mobile, `LEFT JOIN`...).

## 9. Vues

| Vue | Rôle |
|---|---|
| `v_emploi_region_annee` | Emploi salarié et demandeurs d'emploi par région et par année |
| `v_ecart_salarial_region` | Salaires femmes et hommes par région et par année, avec l'écart en % |
| `v_indicateurs_region` | Indicateurs combinés (emploi, demandeurs, salaire), destinés à un tableau de bord |

## 10. Index et performances

Les clés primaires et les contraintes d'unicité créent des index automatiquement. Deux index composites sur le secteur et la période ont été ajoutés (`idx_emploi_secteur_temps`, `idx_salaire_secteur_temps`) car presque toutes les requêtes filtrent sur ces colonnes.

Volume mesuré après `ANALYZE` : `fact_emploi` compte 13 050 lignes (1 248 kB) et `fact_salaire` 1 782 lignes (112 kB).

Plans d'exécution (`EXPLAIN ANALYZE`, script d'optimisation dans `sql/`) :

- **Lignes d'emploi d'une région** (725 lignes) : `Bitmap Index Scan` sur `idx_emploi_region`, 0,179 ms. Le nombre de lignes estimé par PostgreSQL est égal au nombre réel, signe que les statistiques sont à jour.
- **Requête Q1** (emploi par région et par année) : `idx_emploi_secteur_temps` est utilisé pour retrouver les 2 340 lignes du secteur `TOUS`, dont 630 ont un effectif ; le résultat final compte 595 lignes. Temps d'exécution de **3,7 ms** au premier lancement (23 pages lues sur disque), puis **0,695 ms** au troisième lancement, pages en mémoire (temps de planification : 0,503 ms).

Ce que montrent ces mesures : sur ce volume, les temps sont de l'ordre de la milliseconde. Au premier lancement, le temps de planification (9,3 ms) dépasse celui de l'exécution ; une fois les pages en mémoire, les deux sont du même ordre (0,5 ms et 0,7 ms). L'écart entre le premier et le troisième lancement vient du cache, pas de l'index. Les index prennent leur intérêt quand les tables grossissent. La mesure « sans l'index » n'a pas été réalisée : on peut affirmer que le planificateur utilise l'index créé, pas qu'il accélère la requête.

Observation : l'index `idx_emploi_region` (416 kB, environ un tiers de la taille de la table) est redondant avec l'index de la contrainte `UNIQUE` de `fact_emploi`, qui commence par la même colonne. PostgreSQL l'utilise pourtant, car il est plus compact. Le supprimer économiserait de l'espace et accélérerait les écritures, au prix de lectures un peu plus lourdes.

## 11. Limites

- **Périmètres différents** : l'emploi (lieu de travail, fonction publique comprise) et les salaires (secteur privé, région de résidence) n'ont pas le même champ. Les croisements régionaux sont indicatifs.
- **Nomenclatures de secteurs différentes** : 17 postes pour l'emploi, 4 pour les salaires. Aucun croisement sectoriel entre emploi et salaires n'est possible.
- **Périodes différentes** : emploi de 1989 à 2023, salaires de 1996 à 2022.
- **Euros courants** : les salaires ne sont pas corrigés de l'inflation.
- **Valeurs non disponibles** : 48 salaires manquants dans le fichier par région, tous dans les régions d'outre-mer.
- **Mayotte** est absente des sources INSEE et de France Travail (l'ensemble « France » de la Dares exclut Mayotte).
- **Demandeurs d'emploi** : rupture de série en 2025 (changements de règles d'actualisation, loi pour le plein emploi). Le ratio « demandeurs pour 100 salariés » est un indicateur de pression sur le marché du travail, pas un taux de chômage.
- **Emploi par sexe** : non conservé (la table de faits n'a pas de colonne de sexe pour l'emploi).

## 12. Pistes d'amélioration

- Charger les séries trimestrielles de l'emploi (séries chronologiques INSEE) pour une analyse infra-annuelle.
- Corriger les salaires de l'inflation pour comparer les évolutions en pouvoir d'achat.
- Brancher un tableau de bord (Power BI ou Tableau) sur les vues.
- Automatiser la collecte et le chargement en Python (projet ETL complémentaire).

## 13. Compétences démontrées

Modélisation relationnelle (schéma en étoile, contraintes), SQL avancé (CTE, fonctions de fenêtre, agrégation conditionnelle), intégration de données issues de plusieurs sources, contrôle de la qualité des données, optimisation (index, plans d'exécution), documentation et traçabilité.

## 14. Auteur

**Bissenty Diokou**

- GitHub : [github.com/silo350](https://github.com/silo350)
- LinkedIn : [linkedin.com/in/bissenty-diokou-333318178](https://www.linkedin.com/in/bissenty-diokou-333318178/)
