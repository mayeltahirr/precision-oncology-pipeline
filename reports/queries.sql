-- reports/queries.sql
--
-- The five questions from the original assignment writeup, still runnable
-- as-is against whatever schema.sql produces. Didn't need to change
-- anything in the schema to answer any of these, which I took as a decent
-- sign the design held up.

-- 1. Patients whose mutation matches an approved drug.
SELECT DISTINCT p.patient_id, p.name, d.drug_name
FROM patient p
JOIN tumor_sample ts ON ts.patient_id = p.patient_id
JOIN sample_mutation sm ON sm.sample_id = ts.sample_id
JOIN mutation m ON m.mutation_id = sm.mutation_id
JOIN drug_mutation_target dmt ON dmt.mutation_id = m.mutation_id
JOIN drug d ON d.drug_id = dmt.drug_id
WHERE d.approval_status = 'approved'
ORDER BY p.name;

-- 2. Mutation count per gene.
SELECT g.gene_symbol, COUNT(m.mutation_id) AS mutation_count
FROM gene g
JOIN mutation m ON m.gene_id = g.gene_id
GROUP BY g.gene_symbol
ORDER BY mutation_count DESC;

-- 3. Oncologists with the most patients in an active trial.
SELECT o.name, COUNT(DISTINCT p.patient_id) AS active_trial_patients
FROM oncologist o
JOIN patient p ON p.oncologist_id = o.oncologist_id
JOIN trial_enrollment te ON te.patient_id = p.patient_id
JOIN clinical_trial ct ON ct.trial_id = te.trial_id
WHERE ct.status = 'active'
GROUP BY o.name
ORDER BY active_trial_patients DESC;

-- 4. Average days between sample collection and test completion, by tumor type.
SELECT tt.tumor_type_name,
       AVG(st.completion_date - ts.collection_date) AS avg_turnaround_days
FROM tumor_sample ts
JOIN sequencing_test st ON st.sample_id = ts.sample_id
JOIN patient p ON p.patient_id = ts.patient_id
JOIN tumor_type tt ON tt.tumor_type_id = p.tumor_type_id
WHERE st.completion_date IS NOT NULL
GROUP BY tt.tumor_type_name
ORDER BY avg_turnaround_days DESC;

-- 5. Genes whose mutations show up across more than one tumor type.
SELECT g.gene_symbol, COUNT(DISTINCT p.tumor_type_id) AS tumor_type_count
FROM gene g
JOIN mutation m ON m.gene_id = g.gene_id
JOIN sample_mutation sm ON sm.mutation_id = m.mutation_id
JOIN tumor_sample ts ON ts.sample_id = sm.sample_id
JOIN patient p ON p.patient_id = ts.patient_id
GROUP BY g.gene_symbol
HAVING COUNT(DISTINCT p.tumor_type_id) > 1
ORDER BY tumor_type_count DESC;
