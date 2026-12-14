# Sources de données

Ce fichier décrit l'origine de chaque jeu de données du dossier `data/raw/` : où il a été téléchargé, ce qu'il contient, comment il est utilisé dans la base et ses limites. Les fichiers bruts n'ont pas été modifiés.

## 1. Vue d'ensemble

| Fichier | Producteur | Contenu | Période | Utilisé pour |
|---|---|---|---|---|
| `T204a.csv` | INSEE | Emploi salarié en fin d'année par région et département, secteur d'activité (17 postes) et sexe | 1989 à 2023 | `fact_emploi.effectif_salarie` |
| `EQTP07.csv` | INSEE | Salaire net annuel moyen en équivalent temps plein, par sexe et région | 1996 à 2022 | `fact_salaire` (secteur « tous ») |
| `EQTP04.csv` | INSEE | Salaire net annuel moyen en équivalent temps plein, par sexe et secteur d'activité (4 postes) | 1996 à 2022 | `fact_salaire` (France entière) |
| `dares_defm_stock_region_cvs_trim.csv` | DARES / France Travail | Stock d'inscrits à France Travail par région, trimestriel, corrigé des variations saisonnières | 1996-T1 à 2026-T3 | `fact_emploi.nb_demandeurs_emploi` |

## 2. Détail par source

### 2.1 INSEE — Emploi localisé (`T204a.csv`)

- **Publication** : « L'emploi localisé en 2023 », Insee Résultats, paru le 28/05/2025.
- **Page** : https://www.insee.fr/fr/statistiques/8570381
- **Fichier** : https://www.insee.fr/fr/statistiques/fichier/8570381/T204a.csv
- **Tableau** : T204A, emploi salarié en fin d'année par département et région de France (hors Mayotte), selon le secteur d'activité (A17) et le sexe.
- **Colonnes** : `ANNEE4` (année), `NA17` (secteur), `SEXE`, `EFFSAL` (effectif salarié), `GEO` (zone géographique).
- **Date de téléchargement** : 11/12/2026.
- **Licence** : Licence Ouverte / Open Licence version 2.0 (Etalab), sauf mention contraire, d'après les mentions légales du site de l'INSEE (voir la section 5).

Traitement dans la base :

- Seul le sexe « Ensemble » (`T`) est chargé : `fact_emploi` n'a pas de colonne de sexe.
- Les zones retenues sont les 13 régions métropolitaines (`F11`, `F24`...), les 4 régions d'outre-mer (`D971` à `D974`) et la France hors Mayotte (`FE`, rattachée à la ligne `FR`). Les départements, `DO` et `FM` ne sont pas chargés dans les faits.
- Les 17 secteurs détaillés A17 sont conservés, et le code `T` devient le secteur `TOUS`. Les regroupements `TBE` (industrie) et `TGU` (tertiaire marchand) sont écartés pour ne pas compter deux fois les mêmes salariés.
- L'emploi de fin d'année est rattaché au trimestre 4 de `dim_temps`.
- Libellés des secteurs : variable `NA17` du dictionnaire de la publication.
- Contrôle effectué : la somme des 17 secteurs est égale au total `TOUS` dans les 630 combinaisons région × année, et la ligne France est égale à la somme des 17 régions.

### 2.2 INSEE — Séries longues sur les salaires (`EQTP07.csv`, `EQTP04.csv`)

- **Publication** : « Séries longues sur les salaires dans le secteur privé », Base Tous salariés, Insee Résultats, paru le 12/12/2024.
- **Page** : https://www.insee.fr/fr/statistiques/8668519
- **Fichiers** : https://www.insee.fr/fr/statistiques/fichier/8668519/EQTP07.csv et https://www.insee.fr/fr/statistiques/fichier/8668519/EQTP04.csv
- **Colonnes** : `EQTP07` : `ANNEE1`, `SEXE`, `REGION`, `SALAIRE`. `EQTP04` : `ANNEE1`, `SEXE`, `SECTEUR1`, `SALAIRE`.
- **Date de téléchargement** : 11/12/2026.
- **Licence** : Licence Ouverte / Open Licence version 2.0 (Etalab), sauf mention contraire, d'après les mentions légales du site de l'INSEE (voir la section 5).

Nature de la donnée :

- Salaire net annuel moyen en équivalent temps plein (EQTP), en **euros courants** (non corrigés de l'inflation).
- Net de cotisations sociales, de CSG et de CRDS, mais pas du prélèvement à la source de l'impôt sur le revenu.
- Champ : secteur privé (entreprises publiques comprises), hors salariés agricoles et particuliers-employeurs, France hors Mayotte.
- La variable `REGION` est la **région de résidence** du salarié, alors que l'emploi de `T204a` est localisé au lieu de travail.

Traitement dans la base :

- Les codes de région `R1` à `R4`, `R11`... sont convertis en codes à deux chiffres (`01`, `11`...). Le code `E` (ensemble) devient la région `FR`.
- Pour `EQTP07`, le secteur est `TOUS`. Pour `EQTP04`, la région est `FR` et le secteur `E` devient `TOUS`.
- Les codes de sexe `E`, `F`, `H` deviennent `Ensemble`, `Femmes`, `Hommes`.
- Les valeurs `nd` (non disponible) sont conservées avec un salaire vide (`NULL`) : 48 valeurs dans `EQTP07`, toutes dans les quatre régions d'outre-mer.
- Les périodes annuelles sont rattachées au trimestre 0 de `dim_temps`.
- Les 81 lignes « France, tous secteurs » présentes dans les deux fichiers fusionnent à l'insertion : 1 458 + 405 − 81 = 1 782 lignes dans `fact_salaire`.
- Libellés des secteurs : variable `SECTEUR1` du dictionnaire (`S1` Industrie, `S2` Construction, `S3` Commerce, `S4` Services).

### 2.3 DARES / France Travail — Stock d'inscrits (`dares_defm_stock_region_cvs_trim.csv`)

- **Jeu de données** : « Inscrits à France Travail - Stock - France et régions (trimestrielles, CVS-CJO) », sur data.gouv.fr.
- **Page** : https://www.data.gouv.fr/datasets/66df098c24d76afbdd709395
- **Colonnes** : `Date`, `Code région`, `Région`, `Code département`, `Département`, `Type de données`, `Catégorie`, `Sexe`, `Tranche d'âge`, `Ancienneté`, `Nombre de demandeurs d'emploi`.
- **Période couverte** : de 1996-T1 à 2026-T3 (vérifiée après chargement, voir la section 4).
- **Producteur** : Dares, service statistique du ministère en charge du Travail (données issues de la statistique mensuelle du marché du travail, Dares et France Travail).
- **Dernière mise à jour du jeu de données** : 28/10/2026, indiquée sur data.gouv.fr.
- **Date de téléchargement** : 11/12/2026.
- **Licence** : Licence Ouverte / Open Licence version 2.0 (indiquée sur la page du jeu de données).

Traitement dans la base :

- Une seule ligne par région et par trimestre est retenue : catégorie `ABC`, sexe, tranche d'âge et ancienneté `Total`, niveau région (département = `Total`).
- La ligne « Total France » est rattachée à la région `FR`. La ligne « Total France métropolitaine » est ignorée.
- Les données sont corrigées des variations saisonnières et des jours ouvrables (CVS-CJO).
- Les demandeurs d'emploi sont rattachés au secteur `TOUS`.
- La table `dim_departement` est alimentée à partir des codes et des noms de départements de ce fichier.

Limites à connaître :

- Les données sont arrondies, et les séries des catégories A, B et C sont perturbées par des changements de règles d'actualisation et par la loi pour le plein emploi au printemps 2025 : une **rupture de série en 2025** est à prendre en compte.
- Mayotte est exclue : d'après la description du jeu de données, l'ensemble « France » comprend la métropole et les départements et régions d'outre-mer, à l'exception de Mayotte.
- La description précise que le jeu présente des demandeurs d'emploi inscrits en fin de mois : vérifiez dans la documentation méthodologique de la Dares comment la valeur trimestrielle est calculée avant de la décrire comme un stock de fin de trimestre.
- Les données n'ont pas fait l'objet d'une demande de labellisation auprès de l'Autorité de la statistique publique.


## 3. Limites générales

- **Périmètres différents** : l'emploi (INSEE, lieu de travail, fonction publique comprise) et les salaires (INSEE, secteur privé, région de résidence) n'ont pas le même champ. Les croisements régionaux sont indicatifs.
- **Nomenclatures de secteurs différentes** : 17 postes pour l'emploi, 4 postes pour les salaires. Aucun croisement sectoriel entre emploi et salaires n'est possible.
- **Périodes différentes** : emploi de 1989 à 2023, salaires de 1996 à 2022, demandeurs d'emploi de 1996 à aujourd'hui.
- **Mayotte** est absente des sources INSEE.
- **Euros courants** : les salaires ne sont pas corrigés de l'inflation.
- **Demandeurs d'emploi pour 100 salariés** : indicateur de pression sur le marché du travail, et non taux de chômage.

## 4. Requête de vérification de la période France Travail

Résultat obtenu après le chargement : `1996-T1` et `2026-T3`.

```sql
SELECT MIN(date_periode) AS premier_trimestre, MAX(date_periode) AS dernier_trimestre
FROM stg_demandeurs;
```

## 5. Licences et mentions de réutilisation

| Source | Licence | Mention demandée |
|---|---|---|
| INSEE (`T204a.csv`, `EQTP07.csv`, `EQTP04.csv`) | Licence Ouverte / Open Licence version 2.0 (Etalab), sauf mention contraire sur le site | « Source : Insee », avec la date de dernière mise à jour des données |
| Dares / France Travail (`dares_defm_stock_region_cvs_trim.csv`) | Licence Ouverte / Open Licence version 2.0 (indiquée sur data.gouv.fr) | Citer le producteur : Dares |

Ce que la licence autorise : la réutilisation libre, y compris à des fins commerciales, à condition de citer la source, d'indiquer la date de dernière mise à jour des données quand elle est connue, et de ne pas altérer le sens de l'information ni induire en erreur sur son interprétation.

Mentions pour ce projet :

- Sources : Insee (emploi localisé, édition du 28/05/2025 ; séries longues sur les salaires, édition du 12/12/2024) ; Dares (jeu de données mis à jour le 28/10/2026).
- Les données ont été transformées (conversion de codes, regroupement dans un modèle relationnel) sans modifier leur sens. Les résultats et calculs du projet (écarts, ratios) sont des travaux de l'auteur et n'engagent ni l'Insee ni la Dares.
- Les licences ont été lues sur les mentions légales de l'Insee et sur la page data.gouv.fr du jeu de données de la Dares. Relisez sur la page de chaque fichier qu'aucune mention contraire n'apparaît.
