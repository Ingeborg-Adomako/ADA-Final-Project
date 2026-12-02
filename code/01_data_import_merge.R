# =============================================================================
# Project : Household food insecurity and glycemic status
# Script  : 01_data_import_merge.R
# Data    : NHANES August 2021 - August 2023 (CDC/NCHS), public-use files
# Purpose : Optional Download and import 8 XPT files, merge on SEQN, build
#           analysis variables, produce final the analytic sample, save outputs
# Outcome : Glycemic status from HbA1c + self-reported diagnosis (ADA criteria)
# Sample  : Non-pregnant adults aged 20-64 with an HbA1c result
# Run     : Open ada_final_project.Rproj, then source this file. All paths are
#           relative to the project folder (via the here package).
# Output  : data/nhanes_merged.rds, data/nhanes_merged.csv,
#           output/sample_flow.csv
# =============================================================================

# Packages 
# install.packages(c("haven", "dplyr", "here"))
library(haven)   # reads SAS transport (.xpt) files
library(dplyr)   # data wrangling and joins
library(here)    # project-relative file paths

raw_dir <- here("data", "raw")
dir.create(raw_dir, recursive = TRUE, showWarnings = FALSE)
dir.create(here("output"), showWarnings = FALSE)

# Download the XPT files from CDC 
nhanes_files <- c("DEMO_L", "GHB_L", "DIQ_L", "FSQ_L", "INQ_L",
                  "BMX_L", "HIQ_L", "SMQ_L")
base_url <- "https://wwwn.cdc.gov/Nchs/Data/Nhanes/Public/2021/DataFiles/"

for (f in nhanes_files) {
  dest <- file.path(raw_dir, paste0(f, ".xpt"))
  if (!file.exists(dest)) {
    message("Downloading ", f)
    download.file(paste0(base_url, f, ".xpt"), dest, mode = "wb")
  }
}

# Import each file 
read_nh <- function(f) read_xpt(file.path(raw_dir, paste0(f, ".xpt")))
demo <- read_nh("DEMO_L")  # demographics, education, PIR, design variables
ghb  <- read_nh("GHB_L")   # HbA1c (LBXGH) + phlebotomy weight (WTPH2YR)
diq  <- read_nh("DIQ_L")   # diabetes questionnaire: DIQ010
fsq  <- read_nh("FSQ_L")   # food security (FSDAD) + SNAP (FSQ165, FSQ012)
inq  <- read_nh("INQ_L")   # income (monthly poverty index)
bmx  <- read_nh("BMX_L")   # body measures: BMXBMI
hiq  <- read_nh("HIQ_L")   # health insurance: HIQ011
smq  <- read_nh("SMQ_L")   # smoking: SMQ020, SMQ040

files <- list(demo = demo, ghb = ghb, diq = diq, fsq = fsq,
              inq = inq, bmx = bmx, hiq = hiq, smq = smq)
sapply(files, dim)                                     # rows x columns
stopifnot(!any(sapply(files, function(d) any(duplicated(d$SEQN)))))

# Merge on SEQN (DEMO as the base; left joins to keep everyone) 
# GLU_L (fasting glucose) is not used: the outcome uses HbA1c only, and fasting
# glucose would need the fasting subsample and its own weight (WTSAF2YR).
nh <- demo %>%
  left_join(ghb, by = "SEQN") %>%
  left_join(diq, by = "SEQN") %>%
  left_join(fsq, by = "SEQN") %>%
  left_join(inq, by = "SEQN") %>%
  left_join(bmx, by = "SEQN") %>%
  left_join(hiq, by = "SEQN") %>%
  left_join(smq, by = "SEQN")

stopifnot(nrow(nh) == nrow(demo))                        # same rows as DEMO
stopifnot(!any(duplicated(nh$SEQN)))                     # one row per person
stopifnot(length(grep("\\.x$|\\.y$", names(nh))) == 0)   # no name clashes

#Building analysis variables 
nh <- nh %>%
  mutate(
    # Outcome: 4-level glycemic status (ADA HbA1c cut-points)
    # DIQ010: 1 yes, 2 no, 3 borderline (classified by HbA1c), 7/9 missing
    glycemic = case_when(
      is.na(LBXGH)                         ~ NA_character_,
      DIQ010 == 1                          ~ "Diagnosed diabetes",
      DIQ010 %in% c(2, 3) & LBXGH >= 6.5   ~ "Undiagnosed diabetes",
      DIQ010 %in% c(2, 3) & LBXGH >= 5.7   ~ "Prediabetes",
      DIQ010 %in% c(2, 3) & LBXGH <  5.7   ~ "Normoglycemia",
      TRUE                                 ~ NA_character_
    ),
    glycemic = factor(glycemic, levels = c("Normoglycemia", "Prediabetes",
                                           "Undiagnosed diabetes",
                                           "Diagnosed diabetes")),

    # Exposure: adult food security category (FSDAD, 10-item USDA adult scale)
    # 1 full, 2 marginal, 3 low, 4 very low
    food_sec4 = factor(FSDAD, levels = 1:4,
                       labels = c("Full", "Marginal", "Low", "Very low")),
    food_insecure = case_when(FSDAD %in% c(1, 2) ~ 0,
                              FSDAD %in% c(3, 4) ~ 1,
                              TRUE ~ NA_real_),
    food_sec_score = FSDAD - 1,                          # 0-3, trend test

    # Effect modifier: household SNAP receipt in the last 12 months
    # FSQ012 is asked only if FSQ165 (ever received) == 1, so "never" = No
    snap_12m = case_when(FSQ012 == 1                ~ 1,
                         FSQ012 == 2 | FSQ165 == 2  ~ 0,
                         TRUE                       ~ NA_real_),

    age     = RIDAGEYR,
    age_cat = cut(RIDAGEYR, breaks = c(19, 29, 39, 49, 59, 64),
                  labels = c("20-29", "30-39", "40-49", "50-59", "60-64")),
    sex     = factor(RIAGENDR, levels = 1:2, labels = c("Male", "Female")),

    
    
    # RIDRETH3: 1 Mexican American, 2 Other Hispanic, 3 NH White,
    # 4 NH Black, 6 NH Asian, 7 Other race incl. multiracial
    race = factor(case_when(RIDRETH3 == 3         ~ "Non-Hispanic White",
                            RIDRETH3 == 4         ~ "Non-Hispanic Black",
                            RIDRETH3 %in% c(1, 2) ~ "Hispanic",
                            RIDRETH3 == 6         ~ "Non-Hispanic Asian",
                            RIDRETH3 == 7         ~ "Other/multiracial"),
                  levels = c("Non-Hispanic White", "Non-Hispanic Black",
                             "Hispanic", "Non-Hispanic Asian",
                             "Other/multiracial")),

    # DMDEDUC2 (ages 20+): 1 <9th grade, 2 9-11th grade, 3 HS/GED,
    # 4 some college/AA, 5 college graduate+, 7/9 missing
    educ = factor(case_when(DMDEDUC2 %in% c(1, 2) ~ "Less than high school",
                            DMDEDUC2 == 3         ~ "High school/GED",
                            DMDEDUC2 == 4         ~ "Some college/AA",
                            DMDEDUC2 == 5         ~ "College graduate+"),
                  levels = c("Less than high school", "High school/GED",
                             "Some college/AA", "College graduate+")),

    # Family income-to-poverty ratio (INDFMPIR, 0-5; 5 = 5 or more)
    pir     = INDFMPIR,
    pir_cat = cut(INDFMPIR, breaks = c(-Inf, 1.30, 3.50, Inf), right = FALSE,
                  labels = c("<1.30", "1.30-3.49", ">=3.50")),

    # HIQ011: 1 yes, 2 no, 7/9 missing
    insured = factor(case_when(HIQ011 == 1 ~ "Insured",
                               HIQ011 == 2 ~ "Uninsured"),
                     levels = c("Insured", "Uninsured")),

    # SMQ020 smoked 100+ cigarettes; SMQ040 1 every day, 2 some days, 3 not at all
    smoke = factor(case_when(SMQ020 == 2                       ~ "Never",
                             SMQ020 == 1 & SMQ040 == 3         ~ "Former",
                             SMQ020 == 1 & SMQ040 %in% c(1, 2) ~ "Current"),
                   levels = c("Never", "Former", "Current")),

    # BMI (possible mediator)
    bmi     = BMXBMI,
    bmi_cat = cut(BMXBMI, breaks = c(-Inf, 25, 30, Inf), right = FALSE,
                  labels = c("<25", "25-29.9", ">=30")),

    # RIDEXPRG (women 20-44 only): 1 pregnant, 2 not pregnant,
    # 3 cannot ascertain (kept in the sample)
    pregnant = ifelse(!is.na(RIDEXPRG) & RIDEXPRG == 1, 1, 0)
  )

# Inclusion 
age_min <- 20
age_max <- 64
nh <- nh %>%
  mutate(in_sample = !is.na(age) & age >= age_min & age <= age_max &
                     pregnant == 0 & !is.na(LBXGH) & !is.na(glycemic) &
                     !is.na(food_insecure))

#  Sample flow 
step1 <- with(nh, !is.na(age) & age >= age_min & age <= age_max)
step2 <- step1 & nh$pregnant == 0
step3 <- step2 & !is.na(nh$LBXGH)
step4 <- step3 & !is.na(nh$glycemic)
step5 <- step4 & !is.na(nh$food_insecure)
flow <- data.frame(
  step = c("All NHANES 2021-2023 participants", "Aged 20-64", "Not pregnant",
           "Has HbA1c result", "Valid diabetes answer", "Valid food security"),
  n = c(nrow(nh), sum(step1), sum(step2), sum(step3), sum(step4), sum(step5)))
flow$excluded <- c(NA, -diff(flow$n))
print(flow)
stopifnot(sum(nh$in_sample) == sum(step5))

# Save
saveRDS(nh, here("data", "nhanes_merged.rds"))      # keeps factor levels
write.csv(nh, here("data", "nhanes_merged.csv"), row.names = FALSE, na = "")
write.csv(flow, here("output", "sample_flow.csv"), row.names = FALSE)
