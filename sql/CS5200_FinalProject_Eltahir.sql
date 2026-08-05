-- CS 5200: Database Management Systems - FINAL PROJECT
-- Name: May Eltahir
-- Date: August 3, 2026

-- Domain: A precision oncology genomics database tracking how a tumor
-- sample moves from collection, through sequencing, to a matched
-- targeted drug or clinical trial.

-- AI Use Disclosure: I used Gemini to help me understand parts of the
-- genomic testing process I was not familiar with (how a sample moves
-- through a sequencing pipeline, how a mutation gets matched to a
-- targeted drug, how tumor type determines trial eligibility), and I
-- used it to help explain schema changes since freeze: 
-- one new table, mutation_detection_log,
-- added specifically to support the new AFTER trigger required by this
-- assignment (Part 3). No other tables were changed from the frozen
-- HW9 version.


-- =====================================================================
-- SECTION 2: DROP TABLE

-- Drop in reverse dependency order so the script reruns clean every time. 
-- The view and function are dropped first since they depend on
-- tables below them - won't drop a table a view still needs.

DROP VIEW IF EXISTS vw_gene_mutation_summary;
DROP FUNCTION IF EXISTS get_actionable_drugs(INT);

DROP TABLE IF EXISTS mutation_detection_log;
DROP TABLE IF EXISTS trial_enrollment;
DROP TABLE IF EXISTS drug_mutation_target;
DROP TABLE IF EXISTS sample_mutation;
DROP TABLE IF EXISTS clinical_trial;
DROP TABLE IF EXISTS drug;
DROP TABLE IF EXISTS mutation;
DROP TABLE IF EXISTS gene;
DROP TABLE IF EXISTS sequencing_test;
DROP TABLE IF EXISTS tumor_sample;
DROP TABLE IF EXISTS patient;
DROP TABLE IF EXISTS oncologist;
DROP TABLE IF EXISTS tumor_stage;
DROP TABLE IF EXISTS pipeline_status;
DROP TABLE IF EXISTS tumor_type;


-- =====================================================================
-- SECTION 3: SCHEMA

-- lookup tables 

CREATE TABLE tumor_type (
    tumor_type_id   INT GENERATED ALWAYS AS IDENTITY,
    tumor_type_name VARCHAR(50) NOT NULL,
    CONSTRAINT pk_tumor_type PRIMARY KEY (tumor_type_id),
    CONSTRAINT uq_tumor_type_name UNIQUE (tumor_type_name)
);

CREATE TABLE pipeline_status (
    status_id   INT GENERATED ALWAYS AS IDENTITY,
    status_name VARCHAR(20) NOT NULL,
    CONSTRAINT pk_pipeline_status PRIMARY KEY (status_id),
    CONSTRAINT uq_pipeline_status_name UNIQUE (status_name),
    CONSTRAINT ck_pipeline_status_name CHECK (status_name IN ('queued', 'running', 'completed', 'failed'))
);

CREATE TABLE tumor_stage (
    stage_id   INT GENERATED ALWAYS AS IDENTITY,
    stage_name VARCHAR(5) NOT NULL,
    CONSTRAINT pk_tumor_stage PRIMARY KEY (stage_id),
    CONSTRAINT uq_tumor_stage_name UNIQUE (stage_name),
    CONSTRAINT ck_tumor_stage_name CHECK (stage_name IN ('I', 'II', 'III', 'IV'))
);

--  core entity tables 

CREATE TABLE oncologist (
    oncologist_id INT GENERATED ALWAYS AS IDENTITY,
    name          VARCHAR(100) NOT NULL,
    specialty     VARCHAR(100),
    CONSTRAINT pk_oncologist PRIMARY KEY (oncologist_id)
);

CREATE TABLE patient (
    patient_id    INT GENERATED ALWAYS AS IDENTITY,
    name          VARCHAR(100) NOT NULL,
    dob           DATE NOT NULL,
    oncologist_id INT NOT NULL,
    tumor_type_id INT NOT NULL,
    CONSTRAINT pk_patient PRIMARY KEY (patient_id),
    CONSTRAINT uq_patient_name_dob UNIQUE (name, dob),
    CONSTRAINT fk_patient_oncologist FOREIGN KEY (oncologist_id)
        REFERENCES oncologist (oncologist_id) ON DELETE RESTRICT,
    CONSTRAINT fk_patient_tumor_type FOREIGN KEY (tumor_type_id)
        REFERENCES tumor_type (tumor_type_id) ON DELETE RESTRICT
);

CREATE TABLE tumor_sample (
    sample_id       INT GENERATED ALWAYS AS IDENTITY,
    patient_id      INT NOT NULL,
    collection_date DATE NOT NULL,
    tumor_site      VARCHAR(100) NOT NULL,
    stage_id        INT NOT NULL,
    CONSTRAINT pk_tumor_sample PRIMARY KEY (sample_id),
    CONSTRAINT fk_tumor_sample_patient FOREIGN KEY (patient_id)
        REFERENCES patient (patient_id) ON DELETE CASCADE,
    CONSTRAINT fk_tumor_sample_stage FOREIGN KEY (stage_id)
        REFERENCES tumor_stage (stage_id) ON DELETE RESTRICT
);

CREATE TABLE sequencing_test (
    test_id          INT GENERATED ALWAYS AS IDENTITY,
    sample_id        INT NOT NULL,
    pipeline_version VARCHAR(20) NOT NULL,
    status_id        INT NOT NULL,
    completion_date  DATE,
    CONSTRAINT pk_sequencing_test PRIMARY KEY (test_id),
    CONSTRAINT fk_sequencing_test_sample FOREIGN KEY (sample_id)
        REFERENCES tumor_sample (sample_id) ON DELETE CASCADE,
    CONSTRAINT fk_sequencing_test_status FOREIGN KEY (status_id)
        REFERENCES pipeline_status (status_id) ON DELETE RESTRICT
);

CREATE TABLE gene (
    gene_id     INT GENERATED ALWAYS AS IDENTITY,
    gene_symbol VARCHAR(20) NOT NULL,
    chromosome  VARCHAR(5) NOT NULL,
    CONSTRAINT pk_gene PRIMARY KEY (gene_id),
    CONSTRAINT uq_gene_symbol UNIQUE (gene_symbol)
);

CREATE TABLE mutation (
    mutation_id    INT GENERATED ALWAYS AS IDENTITY,
    gene_id        INT NOT NULL,
    mutation_name  VARCHAR(100) NOT NULL,
    classification VARCHAR(50),
    CONSTRAINT pk_mutation PRIMARY KEY (mutation_id),
    CONSTRAINT fk_mutation_gene FOREIGN KEY (gene_id)
        REFERENCES gene (gene_id) ON DELETE RESTRICT
);

CREATE TABLE drug (
    drug_id         INT GENERATED ALWAYS AS IDENTITY,
    drug_name       VARCHAR(150) NOT NULL,
    approval_status VARCHAR(30),
    CONSTRAINT pk_drug PRIMARY KEY (drug_id),
    CONSTRAINT uq_drug_name UNIQUE (drug_name)
);

CREATE TABLE clinical_trial (
    trial_id      INT GENERATED ALWAYS AS IDENTITY,
    trial_name    VARCHAR(150) NOT NULL,
    tumor_type_id INT NOT NULL,
    status        VARCHAR(30),
    CONSTRAINT pk_clinical_trial PRIMARY KEY (trial_id),
    CONSTRAINT fk_clinical_trial_tumor_type FOREIGN KEY (tumor_type_id)
        REFERENCES tumor_type (tumor_type_id) ON DELETE RESTRICT
);

-- junction tables (many <-> many) 

CREATE TABLE sample_mutation (
    sample_id       INT NOT NULL,
    mutation_id     INT NOT NULL,
    signal_strength DOUBLE PRECISION,
    CONSTRAINT pk_sample_mutation PRIMARY KEY (sample_id, mutation_id),
    CONSTRAINT fk_sample_mutation_sample FOREIGN KEY (sample_id)
        REFERENCES tumor_sample (sample_id) ON DELETE CASCADE,
    CONSTRAINT fk_sample_mutation_mutation FOREIGN KEY (mutation_id)
        REFERENCES mutation (mutation_id) ON DELETE CASCADE
);

CREATE TABLE drug_mutation_target (
    drug_id     INT NOT NULL,
    mutation_id INT NOT NULL,
    CONSTRAINT pk_drug_mutation_target PRIMARY KEY (drug_id, mutation_id),
    CONSTRAINT fk_drug_mutation_target_drug FOREIGN KEY (drug_id)
        REFERENCES drug (drug_id) ON DELETE CASCADE,
    CONSTRAINT fk_drug_mutation_target_mutation FOREIGN KEY (mutation_id)
        REFERENCES mutation (mutation_id) ON DELETE CASCADE
);

CREATE TABLE trial_enrollment (
    patient_id        INT NOT NULL,
    trial_id          INT NOT NULL,
    enrollment_date   DATE NOT NULL,
    enrollment_status VARCHAR(30),
    CONSTRAINT pk_trial_enrollment PRIMARY KEY (patient_id, trial_id),
    CONSTRAINT fk_trial_enrollment_patient FOREIGN KEY (patient_id)
        REFERENCES patient (patient_id) ON DELETE CASCADE,
    CONSTRAINT fk_trial_enrollment_trial FOREIGN KEY (trial_id)
        REFERENCES clinical_trial (trial_id) ON DELETE CASCADE
);

-- mutation_detection_log: a permanent audit record of every mutation
-- detection event, added specifically to support the new AFTER trigger
-- in Section 6. Has no foreign keys back on purpose to sample_mutation
-- or mutation - an audit log should survive even if the row it describes is later changed or deleted.

CREATE TABLE mutation_detection_log (
    log_id          INT GENERATED ALWAYS AS IDENTITY,
    sample_id       INT NOT NULL,
    mutation_id     INT NOT NULL,
    signal_strength DOUBLE PRECISION,
    detected_at     TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT pk_mutation_detection_log PRIMARY KEY (log_id)
);

-- existing frozen schema triggers (BEFORE)

-- A test cannot finish before its sample was collected. 
-- This compares two different tables, so it needs a trigger, not a CHECK constraint.

CREATE OR REPLACE FUNCTION check_completion_after_collection()
RETURNS TRIGGER AS $$
DECLARE
    v_collection_date DATE;
BEGIN
    IF NEW.completion_date IS NOT NULL THEN
        SELECT collection_date INTO v_collection_date
        FROM tumor_sample
        WHERE sample_id = NEW.sample_id;

        IF NEW.completion_date < v_collection_date THEN
            RAISE EXCEPTION
                'completion_date (%) cannot be before the sample collection_date (%) for sample_id %',
                NEW.completion_date, v_collection_date, NEW.sample_id;
        END IF;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_check_completion_date
    BEFORE INSERT OR UPDATE ON sequencing_test
    FOR EACH ROW
    EXECUTE FUNCTION check_completion_after_collection();

-- A patient can only join a trial that matches their tumor type. 
-- This compares two different tables, so it needs a trigger, not a CHECK.

CREATE OR REPLACE FUNCTION check_trial_eligibility()
RETURNS TRIGGER AS $$
DECLARE
    v_patient_tumor_type INT;
    v_trial_tumor_type   INT;
BEGIN
    SELECT tumor_type_id INTO v_patient_tumor_type
    FROM patient
    WHERE patient_id = NEW.patient_id;

    SELECT tumor_type_id INTO v_trial_tumor_type
    FROM clinical_trial
    WHERE trial_id = NEW.trial_id;

    IF v_patient_tumor_type IS DISTINCT FROM v_trial_tumor_type THEN
        RAISE EXCEPTION
            'patient_id % (tumor_type_id %) is not eligible for trial_id % (requires tumor_type_id %)',
            NEW.patient_id, v_patient_tumor_type, NEW.trial_id, v_trial_tumor_type;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_check_trial_eligibility
    BEFORE INSERT OR UPDATE ON trial_enrollment
    FOR EACH ROW
    EXECUTE FUNCTION check_trial_eligibility();


-- =====================================================================
-- SECTION 4: VIEW & FUNCTION

-- One reporting view, aggregating across gene, mutation, and
-- sample_mutation: for each gene, how many distinct mutations have been
-- catalogued, how many samples actually showed one of those mutations,
-- and the average detected signal strength across those samples.

CREATE OR REPLACE VIEW vw_gene_mutation_summary AS
SELECT
    g.gene_id,
    g.gene_symbol,
    COUNT(DISTINCT m.mutation_id)      AS mutation_count,
    COUNT(sm.sample_id)                AS samples_affected,
    ROUND(AVG(sm.signal_strength)::numeric, 3) AS avg_signal_strength
FROM gene g
JOIN mutation m       ON m.gene_id = g.gene_id
LEFT JOIN sample_mutation sm ON sm.mutation_id = m.mutation_id
GROUP BY g.gene_id, g.gene_symbol;

-- Given a patient_id, returns every drug that targets a mutation
-- actually detected in one of that patient's samples.

CREATE OR REPLACE FUNCTION get_actionable_drugs(p_patient_id INT)
RETURNS TABLE (
    drug_name       VARCHAR,
    approval_status VARCHAR,
    gene_symbol     VARCHAR,
    mutation_name   VARCHAR
) AS $$
BEGIN
    RETURN QUERY
    SELECT DISTINCT
        d.drug_name,
        d.approval_status,
        g.gene_symbol,
        m.mutation_name
    FROM tumor_sample ts
    JOIN sample_mutation sm      ON sm.sample_id = ts.sample_id
    JOIN mutation m               ON m.mutation_id = sm.mutation_id
    JOIN gene g                   ON g.gene_id = m.gene_id
    JOIN drug_mutation_target dmt ON dmt.mutation_id = m.mutation_id
    JOIN drug d                   ON d.drug_id = dmt.drug_id
    WHERE ts.patient_id = p_patient_id;
END;
$$ LANGUAGE plpgsql;


-- =====================================================================
-- SECTION 5: SAMPLE DATA

INSERT INTO pipeline_status (status_name) VALUES
('queued'), ('running'), ('completed'), ('failed');

INSERT INTO tumor_stage (stage_name) VALUES
('I'), ('II'), ('III'), ('IV');

INSERT INTO tumor_type (tumor_type_name) VALUES
('Non-Small Cell Lung Cancer'),
('Breast Carcinoma'),
('Colorectal Carcinoma'),
('Melanoma'),
('Pancreatic Adenocarcinoma');

-- Row 8 (Patel) has NULL specialty on purpose - real NULL #1.
INSERT INTO oncologist (name, specialty) VALUES
('Dr. Elena Reyes', 'Thoracic Oncology'),
('Dr. Marcus Webb', 'Breast Oncology'),
('Dr. Priya Nair', 'GI Oncology'),
('Dr. Samuel Osei', 'Melanoma / Skin Cancer'),
('Dr. Lindsey Cho', 'Pancreatic Oncology'),
('Dr. Aaron Kessler', 'Thoracic Oncology'),
('Dr. Fatima Haidari', 'GI Oncology'),
('Dr. Raj Patel', NULL);

-- gene_id: 1=EGFR, 2=BRAF, 3=KRAS, 4=TP53, 5=ALK, 6=ROS1, 7=ERBB2, 8=MET
INSERT INTO gene (gene_symbol, chromosome) VALUES
('EGFR', '7'), ('BRAF', '7'), ('KRAS', '12'), ('TP53', '17'),
('ALK', '2'), ('ROS1', '6'), ('ERBB2', '17'), ('MET', '7');

-- drug_id: 1=Osimertinib ... 8=Zenavolib. Zenavolib's NULL approval_status
-- is real NULL #2 - still investigational.
INSERT INTO drug (drug_name, approval_status) VALUES
('Osimertinib', 'approved'), ('Dabrafenib', 'approved'),
('Trametinib', 'approved'), ('Sotorasib', 'approved'),
('Crizotinib', 'approved'), ('Trastuzumab', 'approved'),
('Capmatinib', 'approved'), ('Zenavolib', NULL);

-- trial_id: 1,2=NSCLC; 3,4=Breast; 5=Colorectal; 6,7=Melanoma; 8=Pancreatic
INSERT INTO clinical_trial (trial_name, tumor_type_id, status) VALUES
('EGFR-Resist-2 Extension Study', 1, 'active'),
('NSCLC MET-Exon14 Basket Trial', 1, 'recruiting'),
('HER2-Low Breast Combination Study', 2, 'active'),
('Triple Negative Breast Immuno Trial', 2, 'completed'),
('KRAS G12C Colorectal Cohort', 3, 'active'),
('BRAF-Mutant Melanoma Long-Term F/U', 4, 'active'),
('Melanoma Adjuvant Immunotherapy Trial', 4, 'recruiting'),
('Pancreatic Targeted Therapy Pilot', 5, 'active');

-- patient_id 10 (Grace) intentionally has zero tumor_sample rows later -
-- the LEFT JOIN row Q1 needs.
INSERT INTO patient (name, dob, oncologist_id, tumor_type_id) VALUES
('Maren Ortiz',       DATE '1968-03-11', 1, 1),
('Desmond Chu',       DATE '1975-06-02', 2, 2),
('Helena Voss',       DATE '1959-11-23', 3, 3),
('Tobias Lund',       DATE '1982-02-27', 4, 4),
('Amara Odhiambo',    DATE '1971-09-14', 5, 5),
('Julian Castellano', DATE '1963-07-30', 1, 1),
('Nadia Farouk',      DATE '1990-01-05', 6, 1),
('Owen Bramwell',     DATE '1977-12-19', 2, 2),
('Priyanka Deshmukh', DATE '1985-04-08', 7, 3),
('Grace Lindqvist',   DATE '1993-10-02', 8, 4);

-- Transactional table. sample_id 1-32 in this exact order. 
-- Lopsided: Maren has 7, Helena has 1, Grace has 0. Dates span Jan 2024 - June 2025.

INSERT INTO tumor_sample (patient_id, collection_date, tumor_site, stage_id) VALUES
(1, DATE '2024-01-15', 'Right upper lobe',            1),
(1, DATE '2024-04-02', 'Right upper lobe',            1),
(1, DATE '2024-07-19', 'Right upper lobe',            2),
(1, DATE '2024-10-11', 'Mediastinal lymph node',      2),
(1, DATE '2025-01-08', 'Right upper lobe',            3),
(1, DATE '2025-03-22', 'Liver (metastatic)',          3),
(1, DATE '2025-05-30', 'Liver (metastatic)',          4),
(2, DATE '2024-02-20', 'Left breast',                 2),
(2, DATE '2024-09-14', 'Left axillary lymph node',    2),
(3, DATE '2024-05-05', 'Sigmoid colon',                3),
(4, DATE '2024-03-08', 'Right forearm skin',          1),
(4, DATE '2024-08-25', 'Right forearm skin',          2),
(4, DATE '2025-02-14', 'Right axillary lymph node',   2),
(5, DATE '2024-06-11', 'Pancreatic head',             3),
(5, DATE '2025-01-29', 'Liver (metastatic)',          4),
(6, DATE '2024-01-30', 'Left lower lobe',             2),
(6, DATE '2024-04-18', 'Left lower lobe',             2),
(6, DATE '2024-07-02', 'Left lower lobe',             3),
(6, DATE '2024-11-20', 'Mediastinal lymph node',      3),
(6, DATE '2025-02-25', 'Liver (metastatic)',          4),
(6, DATE '2025-05-15', 'Adrenal gland',               4),
(7, DATE '2024-03-29', 'Right lower lobe',            1),
(7, DATE '2024-08-07', 'Right lower lobe',            1),
(7, DATE '2024-12-16', 'Right lower lobe',            2),
(7, DATE '2025-04-04', 'Right hilar lymph node',      2),
(8, DATE '2024-02-09', 'Right breast',                1),
(8, DATE '2024-10-03', 'Right breast',                2),
(8, DATE '2025-03-11', 'Right axillary lymph node',   2),
(9, DATE '2024-04-26', 'Ascending colon',             2),
(9, DATE '2024-09-30', 'Ascending colon',             3),
(9, DATE '2025-01-18', 'Liver (metastatic)',          3),
(9, DATE '2025-06-10', 'Liver (metastatic)',          4);

-- Grace (patient 10): no tumor_sample rows - not yet biopsied.

-- Inner stacking table, no minimum. Samples 6 and 19 failed once and got
-- rerun. Several recent samples still 'running'/'queued' (expected NULL).
-- Sample 32 has no row - not yet sequenced.

INSERT INTO sequencing_test (sample_id, pipeline_version, status_id, completion_date) VALUES
(1,  'v2.1', 3, DATE '2024-01-29'), (2,  'v2.1', 3, DATE '2024-04-16'),
(3,  'v2.2', 3, DATE '2024-08-02'), (4,  'v2.2', 3, DATE '2024-10-25'),
(5,  'v2.3', 3, DATE '2025-01-22'), (6,  'v2.3', 4, NULL),
(6,  'v2.4', 3, DATE '2025-04-10'), (7,  'v2.4', 2, NULL),
(8,  'v2.1', 3, DATE '2024-03-05'), (9,  'v2.2', 3, DATE '2024-09-29'),
(10, 'v2.2', 3, DATE '2024-05-20'), (11, 'v2.1', 3, DATE '2024-03-22'),
(12, 'v2.2', 3, DATE '2024-09-09'), (13, 'v2.4', 3, DATE '2025-03-01'),
(14, 'v2.2', 3, DATE '2024-06-27'), (15, 'v2.4', 2, NULL),
(16, 'v2.1', 3, DATE '2024-02-14'), (17, 'v2.2', 3, DATE '2024-05-03'),
(18, 'v2.2', 3, DATE '2024-07-20'), (19, 'v2.3', 4, NULL),
(19, 'v2.3', 3, DATE '2024-12-18'), (20, 'v2.4', 3, DATE '2025-03-12'),
(21, 'v2.4', 1, NULL),              (22, 'v2.1', 3, DATE '2024-04-13'),
(23, 'v2.1', 3, DATE '2024-08-21'), (24, 'v2.2', 3, DATE '2024-12-30'),
(25, 'v2.4', 2, NULL),              (26, 'v2.1', 3, DATE '2024-02-24'),
(27, 'v2.2', 3, DATE '2024-10-19'), (28, 'v2.4', 1, NULL),
(29, 'v2.2', 3, DATE '2024-05-11'), (30, 'v2.3', 3, DATE '2024-10-14'),
(31, 'v2.3', 3, DATE '2025-02-02');
-- sample 32 has no row - not yet sequenced.


-- mutation_id 1-12 in this order. Last row (EGFR C797S) has NULL
-- classification - real NULL #3, a variant not yet formally classified.
INSERT INTO mutation (gene_id, mutation_name, classification) VALUES
(1, 'p.Leu858Arg (L858R)',        'oncogenic driver'),
(1, 'Exon 19 deletion',           'oncogenic driver'),
(1, 'p.Thr790Met (T790M)',        'resistance mutation'),
(2, 'p.Val600Glu (V600E)',        'oncogenic driver'),
(3, 'p.Gly12Cys (G12C)',          'oncogenic driver'),
(3, 'p.Gly12Asp (G12D)',          'oncogenic driver'),
(4, 'p.Arg175His (R175H)',        'oncogenic driver'),
(5, 'EML4-ALK fusion',            'oncogenic driver'),
(6, 'ROS1 fusion',                'oncogenic driver'),
(7, 'Exon 20 insertion',          'oncogenic driver'),
(8, 'Exon 14 skipping mutation',  'oncogenic driver'),
(1, 'p.Cys797Ser (C797S)',        NULL);

-- Maren's samples show her driver mutation (L858R) persisting, then a
-- resistance mutation (T790M) emerging. Sample 9's NULL signal_strength
-- is real NULL #4 (detected, VAF not yet quantified). 
-- Sample 31 gets no row - sequenced, no actionable mutation found.
INSERT INTO sample_mutation (sample_id, mutation_id, signal_strength) VALUES
(1,  1, 0.42), (6,  1, 0.51), (6,  3, 0.18), (7,  1, 0.10), (7,  3, 0.70),
(8,  10, 0.55), (9,  10, NULL), (10, 5, 0.60), (10, 7, 0.35),
(11, 4, 0.48), (12, 4, 0.52), (13, 4, 0.71), (14, 7, 0.40), (15, 6, 0.58),
(16, 8, 0.44), (18, 8, 0.50), (20, 8, 0.55), (20, 7, 0.33),
(22, 2, 0.58), (25, 2, 0.40), (25, 3, 0.22), (26, 10, 0.49), (28, 10, 0.60),
(29, 5, 0.53), (30, 7, 0.31);

-- Zenavolib (drug 8, NULL approval_status) is deliberately broad
-- targets 5 mutations already, which T2 in Section 8 will push past.
INSERT INTO drug_mutation_target (drug_id, mutation_id) VALUES
(1, 1), (1, 2), (1, 3), (2, 4), (3, 4), (4, 5), (3, 5),
(5, 8), (5, 9), (6, 10), (7, 11), (8, 12), (8, 3), (8, 10), (8, 5), (8, 7);

-- Must respect trg_check_trial_eligibility - every row's patient tumor
-- type matches the trial's. Row (10, 6): Grace, zero samples, 
-- still referred. One NULL enrollment_status - real NULL #5.
INSERT INTO trial_enrollment (patient_id, trial_id, enrollment_date, enrollment_status) VALUES
(1,  1, DATE '2024-02-05', 'enrolled'),  (1,  2, DATE '2025-01-15', 'enrolled'),
(6,  1, DATE '2024-02-20', 'enrolled'),  (6,  2, DATE '2025-03-01', 'withdrawn'),
(7,  1, DATE '2024-09-10', 'enrolled'),  (7,  2, DATE '2025-04-20', NULL),
(2,  3, DATE '2024-03-15', 'enrolled'),  (2,  4, DATE '2024-10-05', 'completed'),
(8,  3, DATE '2024-11-01', 'enrolled'),  (8,  4, DATE '2024-03-01', 'completed'),
(3,  5, DATE '2024-06-01', 'enrolled'),  (9,  5, DATE '2024-10-20', 'enrolled'),
(4,  6, DATE '2024-04-01', 'enrolled'),  (4,  7, DATE '2025-03-05', 'enrolled'),
(10, 6, DATE '2025-06-15', 'enrolled'),  (5,  8, DATE '2024-07-01', 'enrolled');


-- =====================================================================
-- SECTION 6: TRIGGER


-- This is a NEW AFTER trigger, distinct from the two BEFORE triggers in
-- Section 3 (validating an incoming row before it saves). 
-- This one writes a permanent audit record once a mutation detection has already
-- been saved - it doesn't check or block anything.

-- Created here, after Section 5's data already loaded, on purpose: 
-- if created earlier, it would have fired on all 25 original inserts,
-- filling the audit log with the initial data load rather than with genuinely new detections going forward.

CREATE OR REPLACE FUNCTION log_mutation_detection()
RETURNS TRIGGER AS $$
BEGIN
    INSERT INTO mutation_detection_log (sample_id, mutation_id, signal_strength)
    VALUES (NEW.sample_id, NEW.mutation_id, NEW.signal_strength);
    RETURN NULL; -- AFTER trigger; Postgres ignores the return value
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_log_mutation_detection
    AFTER INSERT ON sample_mutation
    FOR EACH ROW
    EXECUTE FUNCTION log_mutation_detection();

-- =====================================================================
-- SECTION 7: QUERIES

-- Q1. LEFT JOIN.
-- Every patient and every sample taken from them
-- Grace Lindqvist (patient_id 10) is the row that appears only because this is a LEFT
-- JOIN - she has zero samples, so an INNER JOIN would drop her entirely.
SELECT
    p.patient_id, p.name AS patient_name,
    ts.sample_id, ts.collection_date, ts.tumor_site
FROM patient p
LEFT JOIN tumor_sample ts ON ts.patient_id = p.patient_id
ORDER BY p.patient_id, ts.collection_date;

-- Q2. Join through a junction table.
-- Connects drug and mutation through drug_mutation_target - neither
-- table alone can answer this. Filters both sides: approved drugs only, oncogenic driver mutations only.
SELECT
    d.drug_name, d.approval_status, m.mutation_name, m.classification
FROM drug d
JOIN drug_mutation_target dmt ON dmt.drug_id = d.drug_id
JOIN mutation m                ON m.mutation_id = dmt.mutation_id
WHERE d.approval_status = 'approved'
  AND m.classification = 'oncogenic driver'
ORDER BY d.drug_name;

-- Q3. Correlated NOT EXISTS subquery.
-- Chose EXISTS over a self join since nothing in this schema references
-- itself. Written first with EXISTS, it returned all 8 oncologists --
-- every doctor has a patient in an active trial. Flipped to NOT EXISTS,
-- it correctly returns zero rows, confirming the same finding.

SELECT o.oncologist_id, o.name, o.specialty
FROM oncologist o
WHERE NOT EXISTS (
    SELECT 1
    FROM patient p
    JOIN trial_enrollment te ON te.patient_id = p.patient_id
    JOIN clinical_trial ct   ON ct.trial_id = te.trial_id
    WHERE p.oncologist_id = o.oncologist_id
      AND ct.status = 'active'
)
ORDER BY o.name;

-- Q4. GROUP BY with HAVING.
-- Before HAVING: 8 groups (every gene with >=1 drug match). HAVING
-- removes 4 (TP53, MET, ROS1, ALK -- exactly 1 drug each), leaving 4:
-- KRAS (3 drugs), BRAF (2), EGFR (2), ERBB2 (2).
SELECT g.gene_symbol, COUNT(DISTINCT dmt.drug_id) AS drug_count
FROM gene g
JOIN mutation m               ON m.gene_id = g.gene_id
JOIN drug_mutation_target dmt ON dmt.mutation_id = m.mutation_id
GROUP BY g.gene_symbol
HAVING COUNT(DISTINCT dmt.drug_id) > 1
ORDER BY drug_count DESC;

-- Q5. Aggregate across a LEFT JOIN, reading from the view.
-- MET and ROS1 show samples_affected = 0 - catalogued but never
-- detected. COUNT(sm.sample_id), not COUNT(*), is what makes that a
-- real 0 instead of a false 1 (a LEFT JOIN row with all-NULL columns
-- still counts as one row under COUNT(*)).
SELECT gene_symbol, mutation_count, samples_affected, avg_signal_strength
FROM vw_gene_mutation_summary
ORDER BY samples_affected DESC;

-- Q6. Subquery comparing against an aggregate.
-- Patients with more samples than average (32 samples / 9 patients with
-- >=1 sample = 3.56; Grace excluded, she'd unfairly drag it down).
-- Above average: Maren (7), Julian (6), Nadia (4), Priyanka (4).
SELECT p.patient_id, p.name, COUNT(ts.sample_id) AS sample_count
FROM patient p
JOIN tumor_sample ts ON ts.patient_id = p.patient_id
GROUP BY p.patient_id, p.name
HAVING COUNT(ts.sample_id) > (
    SELECT AVG(sample_counts.cnt)
    FROM (SELECT COUNT(*) AS cnt FROM tumor_sample GROUP BY patient_id) AS sample_counts
)
ORDER BY sample_count DESC;

-- Q7. Two CTEs, chained together.
-- Step 1 computes each gene's average signal strength. 
-- Step 2 compares every individual reading against its own gene's average from step 1.
WITH gene_signal_stats AS (
    SELECT g.gene_id, g.gene_symbol, AVG(sm.signal_strength) AS gene_avg_signal
    FROM sample_mutation sm
    JOIN mutation m ON m.mutation_id = sm.mutation_id
    JOIN gene g     ON g.gene_id = m.gene_id
    WHERE sm.signal_strength IS NOT NULL
    GROUP BY g.gene_id, g.gene_symbol
),
sample_deviations AS (
    SELECT
        p.name AS patient_name, gs.gene_symbol, m.mutation_name,
        sm.signal_strength, gs.gene_avg_signal,
        ROUND((sm.signal_strength - gs.gene_avg_signal)::numeric, 3) AS deviation
    FROM sample_mutation sm
    JOIN mutation m           ON m.mutation_id = sm.mutation_id
    JOIN gene_signal_stats gs ON gs.gene_id = m.gene_id
    JOIN tumor_sample ts      ON ts.sample_id = sm.sample_id
    JOIN patient p            ON p.patient_id = ts.patient_id
    WHERE sm.signal_strength IS NOT NULL
)
SELECT
    patient_name, gene_symbol, mutation_name, signal_strength,
    gene_avg_signal, deviation,
    CASE WHEN deviation > 0 THEN 'above gene average' ELSE 'below gene average' END AS vs_average
FROM sample_deviations
ORDER BY deviation DESC;

-- Q8. Rank within a partition.
-- Ranks each gene's mutations by average signal strength, restarting at
-- 1 for every new gene - "strongest mutation per gene" not overall.
SELECT
    gene_symbol, mutation_name, avg_signal,
    RANK() OVER (PARTITION BY gene_symbol ORDER BY avg_signal DESC) AS rank_within_gene
FROM (
    SELECT g.gene_symbol, m.mutation_name,
           ROUND(AVG(sm.signal_strength)::numeric, 3) AS avg_signal
    FROM sample_mutation sm
    JOIN mutation m ON m.mutation_id = sm.mutation_id
    JOIN gene g     ON g.gene_id = m.gene_id
    WHERE sm.signal_strength IS NOT NULL
    GROUP BY g.gene_symbol, m.mutation_name
) AS mutation_avgs
ORDER BY gene_symbol, rank_within_gene;

-- Q9. Window function over time - running total.
-- Running count of samples collected so far, in date order. Dates span
-- 17 months (Jan 2024-June 2025), so the total climbs steadily rather
-- than jumping straight to 32.
SELECT
    sample_id, collection_date, tumor_site,
    COUNT(*) OVER (ORDER BY collection_date, sample_id) AS running_sample_count
FROM tumor_sample
ORDER BY collection_date, sample_id;


-- =====================================================================
-- SECTION 8: DEMOS & TRANSACTIONS

--  Trigger demo 
-- Two brand new mutation detections. trg_log_mutation_detection should
-- fire automatically on each insert and write a matching row into
-- mutation_detection_log - no extra code needed here.

INSERT INTO sample_mutation (sample_id, mutation_id, signal_strength) VALUES
(32, 5, 0.63),
(21, 3, 0.29);

-- Expected: exactly 2 rows, each with its own detected_at timestamp
-- showing when this script ran (not backdated to collection_date).

SELECT * FROM mutation_detection_log;


-- T1: the one that commits
-- Julian's newest sample (adrenal gland, sample_id 21) has been sitting
-- as "queued". The lab has now finished sequencing it and found his ALK
-- fusion persisting. Both facts need to land together.
--
-- If the server lost power between these two statements, the database
-- would claim that Julian's sequencing test finished successfully with
-- a confirmed mutation, while the test record itself still showed
-- 'queued' with no completion date at all - both cannot be true.

SELECT status_id, completion_date FROM sequencing_test WHERE sample_id = 21;
-- before: status_id 1 (queued), completion_date NULL

BEGIN;

UPDATE sequencing_test
SET status_id      = (SELECT status_id FROM pipeline_status WHERE status_name = 'completed'),
    completion_date = DATE '2025-05-29'
WHERE sample_id = 21;

INSERT INTO sample_mutation (sample_id, mutation_id, signal_strength)
VALUES (21, 8, 0.62);

COMMIT;

SELECT status_id, completion_date FROM sequencing_test WHERE sample_id = 21;
-- after: status_id 3 (completed), completion_date 2025 - 05 - 29

-- T2: the one that rolls back 
-- Zenavolib (drug_id 8) is capped by its investigational protocol at 5
-- mutation targets. It already has exactly 5. No CHECK or UNIQUE
-- constraint could catch this - neither can count how many rows already
-- exist for drug_id = 8, only a query across the whole table can.

-- If the server lost power between these two statements, the database
-- would claim Zenavolib is being tested against 6 mutation targets,
-- while its approval_status still read as if its scope hadn't changed --
-- an inconsistent, half-updated record of the drug's actual reach.

BEGIN;

INSERT INTO drug_mutation_target (drug_id, mutation_id) VALUES (8, 8);

UPDATE drug SET approval_status = 'investigational (expanded)' WHERE drug_id = 8;

-- Reading our own uncommitted work
-- nobody outside this transaction can see this 6th row yet.

SELECT COUNT(*) FROM drug_mutation_target WHERE drug_id = 8;
-- 6 over the cap of 5, so this move is not allowed

ROLLBACK;
-- Both statements undone, not just one.
SELECT COUNT(*) FROM drug_mutation_target WHERE drug_id = 8;
-- back to 5
SELECT approval_status FROM drug WHERE drug_id = 8;
-- back to NULL




