-- CS 5200: Database Management Systems
-- Homework 9: Schema (DDL) and ER Diagram
-- Name: May Eltahir
-- Date: July 13, 2026
-- AI Use Disclosure: I used Gemini to help me understand parts of the genomic
-- testing process I was not familiar with, for example, how a tumor sample
-- moves through a sequencing pipeline (stages like queued, running and
-- completed), how a mutation such as an EGFR mutation gets matched to a
-- targeted drug and how a patient's tumor type determines which clinical
-- trials they are eligible for. I also checked other websites to research
-- which approach and domain would be most useful for this project. 

-- ==========================================================
-- drop in reverse dependency order
-- we delete tables in the reverse order we create them. 
-- this way we never try to delete a table that something else still points to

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

-- ==========================================================
-- lookup tables

CREATE TABLE tumor_type (
    tumor_type_id   INT GENERATED ALWAYS AS IDENTITY,
    tumor_type_name VARCHAR(50) NOT NULL,
    CONSTRAINT pk_tumor_type PRIMARY KEY (tumor_type_id),
    
    -- this list should not have the same tumor type twice.
    -- the unique rule stops duplicate names from being added.
    
    CONSTRAINT uq_tumor_type_name UNIQUE (tumor_type_name)
);

CREATE TABLE pipeline_status (
    status_id   INT GENERATED ALWAYS AS IDENTITY,
    status_name VARCHAR(20) NOT NULL,
    CONSTRAINT pk_pipeline_status PRIMARY KEY (status_id),
    
    -- this list should not have the same status name twice.
    -- the unique rule stops duplicate names from being added.
    
    CONSTRAINT uq_pipeline_status_name UNIQUE (status_name),
    
    -- this check limits it to queued, running, completed or failed.
    CONSTRAINT ck_pipeline_status_name CHECK (status_name IN ('queued', 'running', 'completed', 'failed'))
);

CREATE TABLE tumor_stage (
    stage_id   INT GENERATED ALWAYS AS IDENTITY,
    stage_name VARCHAR(5) NOT NULL,
    CONSTRAINT pk_tumor_stage PRIMARY KEY (stage_id),
    
    -- this list should not have the same stage name twice.
    -- the unique rule stops duplicate names from being added.
    
    CONSTRAINT uq_tumor_stage_name UNIQUE (stage_name),
    -- a sample's stage must be a real value.
    
    -- this check limits it to I, II, III, or IV.
    CONSTRAINT ck_tumor_stage_name CHECK (stage_name IN ('I', 'II', 'III', 'IV'))
);

-- ==========================================================
-- core entity tables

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
    -- this stops the same person from being entered twice.
    -- we check the name and the birth date together as a pair.
    
    CONSTRAINT uq_patient_name_dob UNIQUE (name, dob),
    -- a doctor cannot be deleted while they still have patients.
    -- this keeps every patient linked to a real, existing doctor.
    
    CONSTRAINT fk_patient_oncologist FOREIGN KEY (oncologist_id)
        REFERENCES oncologist (oncologist_id) ON DELETE RESTRICT,    
    -- a tumor type cannot be deleted while patients still use it.
    -- this keeps every patient linked to a real, existing tumor type.
        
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
   
    -- a sample cannot exist without the patient it came from.
    -- if the patient is deleted, their samples are deleted too.
    
    CONSTRAINT fk_tumor_sample_patient FOREIGN KEY (patient_id)
        REFERENCES patient (patient_id) ON DELETE CASCADE,
        
    -- a stage cannot be deleted while samples still use it.
    -- this keeps every sample linked to a real, existing stage.
        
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
    -- a test cannot exist without the sample it belongs to.
    -- if the sample is deleted, its tests are deleted too.
    
    CONSTRAINT fk_sequencing_test_sample FOREIGN KEY (sample_id)
        REFERENCES tumor_sample (sample_id) ON DELETE CASCADE,
    -- a status cannot be deleted while tests still use it.
    -- this keeps every test linked to a real, existing status.
        
    CONSTRAINT fk_sequencing_test_status FOREIGN KEY (status_id)
        REFERENCES pipeline_status (status_id) ON DELETE RESTRICT
);

CREATE TABLE gene (
    gene_id     INT GENERATED ALWAYS AS IDENTITY,
    gene_symbol VARCHAR(20) NOT NULL,
    chromosome  VARCHAR(5) NOT NULL,
    CONSTRAINT pk_gene PRIMARY KEY (gene_id),
    -- this list should not have the same gene symbol twice.
    -- the unique rule stops duplicate symbols from being added.
    
    CONSTRAINT uq_gene_symbol UNIQUE (gene_symbol)
);

CREATE TABLE mutation (
    mutation_id    INT GENERATED ALWAYS AS IDENTITY,
    gene_id        INT NOT NULL,
    mutation_name  VARCHAR(100) NOT NULL,
    classification VARCHAR(50),
    CONSTRAINT pk_mutation PRIMARY KEY (mutation_id),
    -- every mutation must belong to one gene.
    -- a gene cannot be deleted while it still has mutations recorded.
    
    CONSTRAINT fk_mutation_gene FOREIGN KEY (gene_id)
        REFERENCES gene (gene_id) ON DELETE RESTRICT
);

CREATE TABLE drug (
    drug_id         INT GENERATED ALWAYS AS IDENTITY,
    drug_name       VARCHAR(150) NOT NULL,
    approval_status VARCHAR(30),
    CONSTRAINT pk_drug PRIMARY KEY (drug_id),
    -- this list should not have the same drug name twice.
    -- the unique rule stops duplicate names from being added.
    CONSTRAINT uq_drug_name UNIQUE (drug_name)
);

CREATE TABLE clinical_trial (
    trial_id      INT GENERATED ALWAYS AS IDENTITY,
    trial_name    VARCHAR(150) NOT NULL,
    tumor_type_id INT NOT NULL,
    status        VARCHAR(30),
    CONSTRAINT pk_clinical_trial PRIMARY KEY (trial_id),
    -- a tumor type cannot be deleted while a trial still needs it.
    -- this keeps every trial linked to a real, existing tumor type.
    
    CONSTRAINT fk_clinical_trial_tumor_type FOREIGN KEY (tumor_type_id)
        REFERENCES tumor_type (tumor_type_id) ON DELETE RESTRICT
);

-- ==========================================================
-- junction tables (many to many)

CREATE TABLE sample_mutation (
    sample_id       INT NOT NULL,
    mutation_id     INT NOT NULL,
    signal_strength DOUBLE PRECISION,
    CONSTRAINT pk_sample_mutation PRIMARY KEY (sample_id, mutation_id),
    -- this link only makes sense if the sample still exists.
    -- if the sample is deleted, this link is deleted too.
    
    CONSTRAINT fk_sample_mutation_sample FOREIGN KEY (sample_id)
        REFERENCES tumor_sample (sample_id) ON DELETE CASCADE,
    -- this link only makes sense if the mutation still exists.
    -- if the mutation is deleted, this link is deleted too.
        
    CONSTRAINT fk_sample_mutation_mutation FOREIGN KEY (mutation_id)
        REFERENCES mutation (mutation_id) ON DELETE CASCADE
);

CREATE TABLE drug_mutation_target (
    drug_id     INT NOT NULL,
    mutation_id INT NOT NULL,
    CONSTRAINT pk_drug_mutation_target PRIMARY KEY (drug_id, mutation_id),
    -- this link only makes sense if the drug still exists.
    -- if the drug is deleted, this link is deleted too.
    
    CONSTRAINT fk_drug_mutation_target_drug FOREIGN KEY (drug_id)
        REFERENCES drug (drug_id) ON DELETE CASCADE,
    -- this link only makes sense if the mutation still exists.
    -- if the mutation is deleted, this link is deleted too.
        
    CONSTRAINT fk_drug_mutation_target_mutation FOREIGN KEY (mutation_id)
        REFERENCES mutation (mutation_id) ON DELETE CASCADE
);

CREATE TABLE trial_enrollment (
    patient_id        INT NOT NULL,
    trial_id          INT NOT NULL,
    enrollment_date   DATE NOT NULL,
    enrollment_status VARCHAR(30),
    CONSTRAINT pk_trial_enrollment PRIMARY KEY (patient_id, trial_id),
    -- this link only makes sense if the patient still exists.
    -- if the patient is deleted, this link is deleted too.
    
    CONSTRAINT fk_trial_enrollment_patient FOREIGN KEY (patient_id)
        REFERENCES patient (patient_id) ON DELETE CASCADE,
    -- this link only makes sense if the trial still exists.
    -- if the trial is deleted, this link is deleted too.
        
    CONSTRAINT fk_trial_enrollment_trial FOREIGN KEY (trial_id)
        REFERENCES clinical_trial (trial_id) ON DELETE CASCADE
);

-- ==========================================================
-- a test cannot finish before its sample was collected. this rule compares two different tables, 
-- so a trigger checks it instead of a check constraint.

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

-- ==========================================================
-- a patient can only join a trial that matches their tumor type. this rule compares two different tables, 
-- so a trigger checks it instead of a check constraint.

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

-- NOTE: every piece of data here lives in one place, with no repeats and no calculated columns. 
-- for example, signal_strength belongs to one sample and one mutation together,
-- not to either one alone, and no list in a column shortcuts are used anywhere in this schema.
