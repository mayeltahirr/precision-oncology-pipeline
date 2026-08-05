# Precision Oncology Genomics Pipeline

I built this for CS5200 (Database Management Systems) originally as a schema design assignment -- the task was just "design a normalized database and write some queries against it." But a schema sitting by itself never felt like a finished project to me, so I kept going: wrote a parser for the raw genomic files this data would actually come from, matching logic to tie those files back into the schema, and a loader to get results into the database for real.

The domain is precision oncology. The pipeline a company like Foundation Medicine runs: a tumor sample gets sequenced, the sequencing output (a VCF file) gets scanned for mutations, and those mutations get matched against a panel of known drug targets and open clinical trials.

## What's actually here

- `sql/schema.sql` -- the DDL that powers the live pipeline below. `docker-compose.yml` applies this automatically on startup, so it stays schema-only: patients, tumor samples, sequencing tests, genes, mutations, drugs, clinical trials, all wired together with FKs and two triggers for rules a plain CHECK constraint can't express (a test can't complete before its sample was collected; a patient can only enroll in a trial for their own tumor type).
- `sql/CS5200_FinalProject_Eltahir.sql` -- the completed final project submission, not used by the running pipeline. Same schema plus sample data, a view, a function, a third trigger (an audit log of every mutation detection), the five original analytical queries plus four more, and two transaction demos (one that commits, one that rolls back). Kept separate from `schema.sql` on purpose, since this file's transaction demos and inserts assume specific data already exists and would conflict with a clean `docker compose up`.
- `src/parser.py` -- reads a VCF, pulls out the variant calls plus gene/protein annotation if the file has one (snpEff's ANN field).
- `src/matcher.py` -- the new part. Takes what the parser found and looks it up against gene/mutation, filtering out low-confidence calls and genes that aren't in our panel, registering genuinely new mutations as VUS (variant of uncertain significance) instead of just dropping them.
- `src/loader.py` -- writes matches into `sample_mutation`.
- `src/pipeline.py` -- runs all of the above end to end from the CLI and prints out any approved drugs that now match the sample.
- `reports/queries.sql` -- the five analytical questions from the original assignment writeup.

```
VCF file --> parser.py --> matcher.py --> loader.py --> pipeline.py (report)
```

Each stage takes a plain DB connection rather than importing `psycopg2` directly, mainly so I could unit test the matching logic against a fake connection without needing a live Postgres running every time.

## Running it

```
git clone <this-repo>
cd precision-oncology-pipeline
cp .env.example .env

docker compose up -d       # postgres, schema gets applied automatically
pip install -r requirements.txt
```

The pipeline assumes the sample already exists in `tumor_sample` (and has a `sequencing_test` row) -- it's modeling "results came back from the lab," not "new patient walked in the door." So seed one demo row before running it against the sample VCF:

```
docker compose exec db psql -U postgres -d precision_oncology -c "
INSERT INTO oncologist (name, specialty) VALUES ('Dr. Chen', 'Oncology');
INSERT INTO tumor_type (tumor_type_name) VALUES ('NSCLC');
INSERT INTO tumor_stage (stage_name) VALUES ('III');
INSERT INTO pipeline_status (status_name) VALUES ('queued');
INSERT INTO patient (name, dob, oncologist_id, tumor_type_id) VALUES ('Demo Patient', '1970-01-01', 1, 1);
INSERT INTO tumor_sample (patient_id, collection_date, tumor_site, stage_id) VALUES (1, '2026-06-01', 'lung', 1);
INSERT INTO sequencing_test (sample_id, pipeline_version, status_id) VALUES (1, 'v1.0', 1);
INSERT INTO drug (drug_name, approval_status) VALUES ('Osimertinib', 'approved');
"

python src/pipeline.py data/sample.vcf --sample-id 1 --test-id 1
```

`data/sample.vcf` is a small file I put together by hand -- three real oncology mutations (EGFR L858R, BRAF V600E, KRAS G12S) annotated in snpEff's format, plus one low quality/unannotated record to make sure the pipeline skips things gracefully instead of crashing on them.

## Tests

```
pytest tests/ -v
```

These run against fake DB connections, not a real database -- the goal was to test the matching/filtering logic, not `psycopg2` itself. CI also spins up a throwaway Postgres container just to confirm the schema still applies cleanly (see `.github/workflows/ci.yml`).

## Troubleshooting

Things I actually ran into getting this working — leaving them here since I doubt I'm the only one who'll hit them.

**Pipeline dies with "database ... does not exist" even though `docker compose exec db psql ... \dt` clearly shows the tables are there.** Took me a while to figure this one out. If you already have Postgres installed natively on your Mac, it's probably squatting on port 5432 before Docker's Postgres gets a chance to claim it, so your Python code ends up talking to the wrong server, one that's never heard of your schema. Check for the conflict:

```
lsof -nP -iTCP:5432 -sTCP:LISTEN
```

If more than one process shows up, just move Docker's side off that port. In `docker-compose.yml`:

```
ports:
  - "5433:5432"   # was 5432:5432
```

and match it in `.env` (`DB_PORT=5433`), then:

```
docker compose down
docker compose up -d
```

**"'completed' isn't a valid pipeline status."** Nothing in `pipeline_status` is pre-seeded -- I only inserted `'queued'` while testing and forgot the rest exist. Add what you need:

```
docker compose exec db psql -U postgres -d precision_oncology -c "INSERT INTO pipeline_status (status_name) VALUES ('completed');"
```

**Foreign key errors linking a drug to a mutation, even when you're pretty sure the ID is right.** `mutation_id` and `drug_id` are IDENTITY columns -- they keep counting up even after a failed insert, so a number that looks right from an earlier run might not exist anymore. Don't guess, just check:

```
docker compose exec db psql -U postgres -d precision_oncology -c "SELECT * FROM mutation;"
docker compose exec db psql -U postgres -d precision_oncology -c "SELECT * FROM drug;"
```

## Where I'd take this next

- Right now the pipeline only handles a sample that already exists. A `patient.py` to register new patients/samples would make this feel less like a one-off demo and more like a real intake flow.
- Only tested against single sample VCFs, which matches how a real tumor sequencing report is structured, but multi-sample files exist and I haven't handled them.
- The gene panel lookup is exact-match on symbol right now (EGFR has to be spelled EGFR). Real annotators are pretty consistent about this but it's not bulletproof.

## Background

`docs/` has the full CS5200 assignment history behind this schema:

- `CS5200_HW9_Eltahir_writeup.pdf` / `CS5200_HW9_Eltahir_erd.pdf` -- the original schema-design assignment, frozen and graded before any of the pipeline code above was built.
- `CS5200_FinalProject_Eltahir_Writeup.pdf` / `CS5200_FinalProject_Eltahir_ERD.pdf` -- the final project submission built on that frozen schema: populated data, a view, a function, a third trigger, nine analytical queries, and two transaction demos.
- `sql/CS5200_FinalProject_Eltahir.sql` -- the runnable SQL behind the final writeup above.

Used AI (Gemini) to help fill in gaps in domain knowledge I didn't have going in -- how a sample actually moves through a sequencing pipeline, how mutation to drug matching works clinically -- documented in both writeups for transparency.
