# ADA Final Project: Household Food Insecurity and Glycemic Status

## Project Description

This project examines whether household food insecurity is associated with glycemic status among non-pregnant U.S. adults aged 20 to 64,
using NHANES August 2021 to August 2023. Glycemic status has four levels: normoglycemia, prediabetes, undiagnosed diabetes and diagnosed diabetes. 
The analysis also tests whether the association differs by sex and by SNAP participation.

The analysis has four objectives:

1. Estimate the association between food insecurity (food secure vs. food insecure) and glycemic status.
2. Test for a graded association across the four USDA food security levels (full, marginal, low, very low).
3. Assess whether sex modifies the association.
4. Assess whether SNAP participation modifies the association among adults with an income-to-poverty ratio below 1.30.

All estimates account for the NHANES complex survey design (strata, PSUs and phlebotomy weights) using complete case analysis.

## Files Included

| File | Description |
|---|---|
| `code/01_data_import_merge.R` | Downloads and merges the NHANES files, builds the analysis variables and saves the merged dataset |
| `code/02_analysis.Rmd` | Full analysis: exclusions, Table 1, ordinal and multinomial models, assumption checks and effect modification |
| `code/02_analysis.html` | Knitted report of the analysis, with code and output |
| `data/nhanes_merged.csv` | Merged analytic dataset created by the merge script |
| `output/` | Tables, figures and test results from the most recent knit of `02_analysis.Rmd` |
| `ada_final_project.Rproj` | RStudio project file |
| `README.md` | This file |

Raw `.xpt` files (`data/raw/`) and the `.rds` copy of the merged data are not tracked in the repository. The merge script recreates them.

## Data Source

National Health and Nutrition Examination Survey (NHANES), August 2021 to August 2023, from the CDC National Center for Health Statistics:
https://wwwn.cdc.gov/nchs/nhanes/continuousnhanes/default.aspx?Cycle=2021-2023

Eight public-use files, merged on the participant ID (`SEQN`):

| File | Content |
|---|---|
| `DEMO_L` | Demographics, survey design variables, weights, pregnancy status |
| `GHB_L` | Glycohemoglobin (HbA1c) |
| `DIQ_L` | Self-reported diabetes diagnosis |
| `FSQ_L` | Food security (adult scale) and SNAP participation |
| `INQ_L` | Income |
| `BMX_L` | Body measures (BMI) |
| `HIQ_L` | Health insurance |
| `SMQ_L` | Smoking (downloaded and merged but not used in the final models) |

## What the Code Does

### 1. `01_data_import_merge.R`

- Sets file paths with `here()` relative to the project folder.
- Downloads the eight `.xpt` files from the CDC site into `data/raw/` if they are not already there.
- Merges the files on `SEQN` and creates the analysis variables:
  - glycemic status (4 levels), from self-reported diagnosis and HbA1c (5.7 to 6.4% prediabetes, 6.5% or higher undiagnosed diabetes)
  - food security (4 USDA levels), a binary food insecurity indicator and SNAP in the past 12 months
  - age groups, sex, race and ethnicity, education, income-to-poverty ratio, health insurance and BMI category
  - pregnancy status and an `in_sample` flag for the inclusion criteria
- Prints the sample flow and saves:
  - `data/nhanes_merged.rds` and `data/nhanes_merged.csv`
  - `output/sample_flow.csv`

### 2. `02_analysis.Rmd`

Sections run in this order:

1. **Load packages** with `pacman`: MASS, nnet, readr, dplyr, tidyr, ggplot2, survey, car, knitr, flextable, officer, brant, DiagrammeR, DiagrammeRsvg and rsvg.
2. **Import data** and re-apply factor levels and reference groups.
3. **Exclusions and Figure 1.** Inclusion: age 20 to 64, not pregnant, valid phlebotomy weight, non-missing glycemic status and food security. Covariate-missing records are then dropped for the regression sample (complete case). Figure 1 is a flowchart of the sample.
4. **Outcome definition** for the 4-level glycemic status.
5. **Table 1.** Survey-weighted characteristics by food security status, with Figure 2 showing glycemic status by food security level. The survey design is set on the full file and then subset (domain analysis).
6. **Ordinal logistic regression and the Brant test.** The proportional odds assumption was violated (omnibus p = 0.008), so the analysis switches to multinomial regression.
7. **Multinomial logistic regression (primary analysis)**, with normoglycemia as the reference:
   - Objective (a): food insecure vs. food secure, as Model 1 (unadjusted), Model 2 (adjusted for age, sex, race and ethnicity, education, income-to-poverty ratio and insurance, from the DAG) and Model 3 (Model 2 plus BMI).
   - Objective (b): the four food security levels, a linear trend test and a forest plot (Figure 3).
   - Survey-weighted multinomial models are fit with `nnet::multinom` and jackknife replicate weights (`withReplicates`).
8. **Testing assumptions:** Box-Tidwell for age and BMI, variance inflation factors and the Hausman-McFadden test of independence of irrelevant alternatives for the food insecurity coefficients.
9. **Effect modification** by sex and by SNAP, using product terms in the model with design-based Wald tests and stratum-specific odds ratios. Glycemic status is collapsed to 3 levels here because of sparse cells.
10. **Session information.**

When knitted, the Rmd writes its outputs to an `output/` folder inside `data_dir`. The `output/` folder in this repository holds the results from the most recent knit:

| Output | Content |
|---|---|
| `sample_flow.csv`, `figure1_flowchart.pdf` | Sample flow and Figure 1 |
| `table1.csv`, `table1.docx` | Weighted Table 1 |
| `figure2_glycemic_by_food_security.png` | Figure 2 |
| `ordinal_models.csv`, `brant_test.csv` | Ordinal model and Brant test |
| `table2_food_insecurity.csv` | Objective (a) multinomial results |
| `table3_food_security_levels.csv`, `figure3_forest_food_security.png` | Objective (b) results and forest plot |
| `box_tidwell.csv`, `vif.csv`, `iia_hausman_mcfadden.csv` | Assumption checks |
| `table4_em_sex.csv`, `table5_em_snap.csv`, `table4_5_effect_modification.csv`, `em_wald_tests.csv` | Effect modification |

## How to Run

1. Clone or download this repository and open `ada_final_project.Rproj` in RStudio.
2. Install `pacman` if needed: `install.packages("pacman")`. The Rmd installs and loads the other packages.
3. Run `code/01_data_import_merge.R` to download the NHANES files and build `data/nhanes_merged.csv`. Skip this step if you use the CSV already in `data/`.
4. Open `code/02_analysis.Rmd` and edit the YAML parameters:
   - `data_dir`: the folder that contains `nhanes_merged.csv` on your computer
   - `data_file`: `"nhanes_merged.csv"`
5. Click **Knit** to produce the HTML report. Run the chunks in order if working interactively, since later chunks depend on objects created earlier (for example, the survey design object).

Built and tested in R 4.5.2. 

## Author

Ingeborg Adomako, MBChB, MPH candidate
Epidemiology and Biostatistics, Washington University in St. Louis
Advanced Data Analysis (ADA) final project, Fall 2026
