# Replicating OECD's PISA 2022 Results for the United States in SAS

**Result:** My estimates match all 18 headline figures that the OECD published for US 15-year-olds in PISA 2022. These cover mean scores, proficiency levels, gender gaps and socio-economic gaps. An independent Python implementation gives the same numbers.

| Statistic | My estimate | SE | OECD published |
|---|---|---|---|
| Mean mathematics | 464.89 | 4.01 | 465 |
| Mean reading | 503.94 | 4.33 | 504 |
| Mean science | 499.41 | 4.32 | 499 |
| % at Level 2 or above, math | 66.07 | 1.70 | 66 |
| % at Level 5 or above, math | 7.34 | 0.89 | 7 |
| % at Level 2 or above, reading | 79.87 | 1.25 | 80 |
| % at Level 5 or above, reading | 14.24 | 1.13 | 14 |
| % at Level 2 or above, science | 78.09 | 1.33 | 78 |
| % at Level 5 or above, science | 11.00 | 1.00 | 11 |
| Gender gap, math (boys minus girls) | 13.27 | 3.19 | 13 |
| Gender gap, reading (boys minus girls) | -21.61 | 3.67 | -22 |
| % below Level 2 in math, boys | 32.60 | 1.98 | 33 |
| % at Level 5 or above in math, boys | 9.84 | 1.06 | 10 |
| % below Level 2 in math, girls | 35.33 | 1.77 | 35 |
| % at Level 5 or above in math, girls | 4.79 | 0.86 | 5 |
| Math gap, top vs. bottom ESCS quarter | 101.90 | 6.28 | 102 |
| % of math variance explained by ESCS | 14.91 | 1.39 | 15 |
| % of disadvantaged students who are academically resilient | 10.59 | 1.30 | 11 |

The table shows the Python reference values. The SAS program produces the same table in `output/US_replication_results.xlsx`.

## Why this project

Analyzing PISA correctly means getting two things right, and both are easy to get wrong.

1. **Plausible values.** PISA does not give each student a single score. It gives 10 plausible values per subject. Using only the first one understates uncertainty. Averaging the 10 into one score biases results. The correct approach is to estimate the statistic once per plausible value and combine the 10 with Rubin's rules.
2. **Replicate weights.** PISA samples schools first and then students within them. Ordinary standard errors treat students as independent and come out too small. The OECD method uses Fay's Balanced Repeated Replication with 80 replicate weights and a Fay factor of 0.5.

Matching the OECD's published numbers is the test that the whole method was implemented correctly.

## Method

- **Data:** PISA 2022 student questionnaire file, United States (4,552 students in 154 schools).
- **Estimation:** `PROC SURVEYMEANS` for means and percentages, and `PROC SURVEYREG` for group differences and R-square, both with `VARMETHOD=BRR(FAY=0.5)` and `REPWEIGHTS W_FSTURWT1-W_FSTURWT80`.
- **Combining plausible values:** a macro runs each estimate 10 times. Total variance is the mean sampling variance plus 1.1 times the between-plausible-value variance.
- **Proficiency cut scores:** OECD PISA 2022 values. Math Level 2 is 420.07 and Level 5 is 606.99. Reading is 407.47 and 625.61. Science is 409.54 and 633.33.
- **ESCS quarters:** weighted quartiles of the PISA index of economic, social and cultural status among US students.
- **Academic resilience:** disadvantaged students (bottom ESCS quarter) who score in the top quarter of math among all US students.
- **Subgroups:** estimated on a subset of the data. With replicate weights this gives correct standard errors, because every replicate is computed on the same subset.

## Repository structure

```
pisa-us-replication-sas/
├── pisa_us_replication.sas          # the full program: import, macros, estimates, comparison, Excel output
├── validation/
│   ├── python_reference.py          # independent implementation of the same method
│   └── expected_results_python.xlsx # numbers the SAS program should reproduce
├── output/                          # created when the program runs (not committed)
└── README.md
```

## How to run

1. Download the PISA 2022 student data from the [OECD PISA database](https://www.oecd.org/en/data/datasets/pisa-2022-database.html) and export the US records to `PISA2022_USA_ALL_VARIABLES.xlsx`. The raw data is not included in this repository.
2. Upload the file and `pisa_us_replication.sas` to SAS OnDemand for Academics (free) or open them in desktop SAS.
3. Edit the `%let path =` line at the top to point at your folder.
4. Run the whole program. The comparison table appears in the Results window and in `output/US_replication_results.xlsx`.

To run the Python check: `python validation/python_reference.py PISA2022_USA_ALL_VARIABLES.xlsx`

## Notes and limitations

- OECD publishes whole numbers, so "match" means the estimate rounds to the published figure.
- `PROC SURVEYREG` reports no standard error for R-square. The SAS table leaves it blank, and the Python check computes one by replication.
- ESCS quartile cut-points are fixed from the full-sample weight and not re-estimated in each replicate. This affects standard errors only slightly.

## Source

OECD (2023). *PISA 2022 Results (Volume I): The State of Learning and Equity in Education*, and *PISA 2022 Results Country Note: United States*. OECD Publishing, Paris.

## Author

Ojo Adefisayo Simon · Doctoral candidate, Research and Evaluation in Education, University of Massachusetts Lowell · ORCID [0009-0008-9892-3095](https://orcid.org/0009-0008-9892-3095)
