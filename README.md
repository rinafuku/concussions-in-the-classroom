# Concussions in the Classroom

Stata code for a study of how concussions affect the academic and behavioral outcomes of Hawai'i high school student-athletes.

The study links concussion-testing records from the Hawai'i Concussion Awareness Management Program (HCAMP) to Hawai'i Department of Education administrative records from the Hawai'i Data eXchange Partnership (P-20). The records cover demographics, course grades, attendance and disciplinary offenses for school years 2010–11 through 2023–24.

## Data

The data are confidential student records. They are governed by data-sharing agreements with Hawai'i P-20 Partnerships for Education and HCAMP and are **not** included in this repository. Researchers can request access from those data custodians.

The code expects the raw files in `Data/raw_data/`:

- `DXP1027_HCAMP_Table0-Matched Participant Data_2010-2024.csv` (HCAMP tests)
- `DXP1027_HCAMP_Table1-Demographics.xlsx`
- `DXP1027_HCAMP_Table2-Academics.xlsx`
- `DXP1027_HCAMP_Table2a-Academics (English Courses).xlsx`
- `DXP1027_HCAMP_Table2b-Academics (Math Courses).xlsx`
- `DXP1027_HCAMP_Table2c-Academics (Science Courses).xlsx`
- `DXP1027_HCAMP_Table3-Behavioral.xlsx`

## How to run

1. Install Stata 16 or later (results were produced with Stata 17 MP) and these packages:
   ```
   ssc install reghdfe
   ssc install ftools
   ssc install csdid
   ssc install drdid
   ssc install estout
   ```
2. Open `code/00_master.do` and set `global root` to the project folder (the folder that contains `code/` and `Data/`).
3. Run `code/00_master.do`. The scripts write to `Data/Processed Data/`, `tables/` and `figures/`.

To run one script on its own, first set the root in Stata (`global root "/path/to/project"`). Scripts 03–06 and 08–09 need only 01. Scripts 07 and 11 plot estimates saved by 02. Script 10 combines the outputs of 08 and 09.

## Scripts

| Script | What it does | Paper item |
|---|---|---|
| `00_master.do` | Sets the project root and runs everything in order | — |
| `01_data_cleaning.do` | Cleans HCAMP and P-20 records, aligns school years, builds the student × school-year panel (`regdata.dta`) and treatment variables | — |
| `02_data_analysis.do` | Summary statistics, descriptive figures, individual fixed-effects models, Callaway–Sant'Anna event studies, heterogeneity | Tables 1–5, A1; Figures 1–3 |
| `03_fig4_treatment_timing.do` | Diagram of which grade-years identify each estimate | Figure 4 |
| `04_robustness_semester.do` | Event studies split by semester of injury (fall vs. spring) | Supplementary |
| `05_attrition.do` | Panel attrition of concussed vs. never-concussed students | Supplementary |
| `06_robustness_csdid.do` | Robustness of the core GPA estimates; students per treatment cohort | Tables 6, A2, A3 |
| `07_eventstudy_annual_gpa.do` | Core GPA event study, first vs. second concussion | Supplementary |
| `08_course_counts.do` | Number of math and science courses taken | Input to Table 7 |
| `09_course_difficulty.do` | Course-difficulty index and event studies on it | Input to Table 7 |
| `10_course_taking_table.do` | Combines 08 and 09 into one table | Table 7 |
| `11_eventstudy_all_outcomes.do` | Event-study plots for all six outcomes | Figures 5–6 |

## Key definitions

- **School year (`sy`)**: the spring year of the school year (2011 = 2010–11). The raw HCAMP year is the calendar year of the test, so `01_data_cleaning.do` recodes July–December tests to the following school year.
- **Concussion**: each HCAMP Post-Injury 1 test counts as one concussion. `g` and `g2` are the school years of a student's first and second concussion (0 = never).
- **Core GPA (`annual_gpa`)**: credit-weighted average over all letter-graded English, math and science courses in the year. It is defined only when the student has a letter grade in all three subjects. Subject GPAs (`math_gpa`, `eng_gpa`, `sci_gpa`) weight by credits attempted, so F grades count.
- **Offenses**: number of Class A and Class B disciplinary offenses in the school year.

## Main specification

The event studies (Tables 4–5) use `csdid` with the doubly robust estimator (`method(dripw)`). Comparison students are those not yet treated. The base period is universal (`long2`, so t−1 = 0), and standard errors are clustered by student. The baseline controls are male, race/ethnicity, English-learner and special-education status in the student's first observed year, economic disadvantage, and 10th/11th-grade indicators. `csdid` measures the controls in the base year t−1, before treatment.
