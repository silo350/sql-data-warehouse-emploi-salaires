-- ==========================================
-- PROJET : DATA WAREHOUSE EMPLOI ET SALAIRES
-- ETAPE 01 : CREATION DE LA TABLE DES REGIONS
-- ==========================================

CREATE TABLE IF NOT EXISTS dim_region(
id_region INTEGER GENERATED ALWAYS AS IDENTITY,
code_region VARCHAR(3) NOT NULL,
nom_region VARCHAR(100) NOT NULL,
chef_lieu VARCHAR(100),
CONSTRAINT pk_dim_region PRIMARY KEY (id_region),
CONSTRAINT uq_code_region UNIQUE (code_region)

);

