* ==============================================================================
* Concussions in the Classroom
* 01_data_cleaning.do — Build the student x school-year analysis panel
* ------------------------------------------------------------------------------
* Purpose : Cleans the HCAMP concussion-test records and the Hawai'i DOE P-20
*           administrative records (demographics, courses and grades,
*           attendance, discipline), merges them, and builds the treatment
*           variables used in every later script. Run this first.
* Requires: nothing (first script)
* Input   : Data/raw_data/
*             DXP1027_HCAMP_Table0-Matched Participant Data_2010-2024.csv  (HCAMP tests)
*             DXP1027_HCAMP_Table1-Demographics.xlsx                       (P-20)
*             DXP1027_HCAMP_Table2-Academics.xlsx                          (P-20)
*             DXP1027_HCAMP_Table2a/2b/2c-Academics (English/Math/Science Courses).xlsx
*             DXP1027_HCAMP_Table3-Behavioral.xlsx                         (P-20)
* Output  : Data/Processed Data/hcamp_cleaned.dta  (Part A; one row per student
*             x school year of HCAMP data: concussion count, sport indicators)
*           Data/Processed Data/regdata.dta        (Part F; analysis panel)
*
* School-year alignment:
*   The raw HCAMP "sy" field is the CALENDAR year of the test date, while
*   P-20 "sy" is the SPRING year of the school year (2011 = 2010-11). This
*   script recodes the HCAMP year from the test date so the two match:
*     Jul-Dec test -> sy = calendar year + 1
*     Jan-Jun test -> sy = calendar year
*
* The HCAMP self-reported ADHD, autism and dyslexia items are not used: the
* ADHD question was dropped from later versions of the test, and answers to
* all three are often skipped or inconsistent across a student's tests.
* ==============================================================================

* Project root: set in 00_master.do (see README). To run this script on its
* own, first run:  global root "/path/to/project"
if `"$root"' == "" {
    display as error "Set the project root first:  global root " `"""' "/path/to/project" `"""'
    exit 198
}
cd "$root"


* ============================================================
* PART A: HCAMP DATA CLEANING  -> saves Data/Processed Data/hcamp_cleaned.dta
* ============================================================

import delimited "Data/raw_data/DXP1027_HCAMP_Table0-Matched Participant Data_2010-2024.csv", clear

destring sy research_id usereducationlevel useryearsplaying ///
    usernumberofconcussions userconcussiontype1 userconcussiontype2 ///
    userconcussiontype3 userconcussiontype4 usertotalgamesmissed ///
    userhoursofsleeplastnight, replace ignore("Skipped") force

drop if research_id == . | sy == .
format research_id %15.0f
sort research_id sy

* --- Sport dummies ---
gen Wrestling    = (usercurrentsport == "Wrestling")
gen Volleyball   = (usercurrentsport == "Volleyball")
gen track_field  = (usercurrentsport == "Track & Field")
gen Tennis       = (usercurrentsport == "Tennis")
gen Swimming     = (usercurrentsport == "Swimming")
gen Softball     = (usercurrentsport == "Softball")
gen Soccer       = (usercurrentsport == "Soccer")
gen martial_arts = (usercurrentsport == "Martial Arts")
gen Paddling     = (usercurrentsport == "Paddling")
gen Football     = inlist(usercurrentsport, "Football Varsity", "Football Middle School", ///
                    "Football Junior Varsity", "Football Freshman", "Football")
gen Cheerleading = (usercurrentsport == "Cheerleading")
gen Basketball   = (usercurrentsport == "Basketball")
gen Baseball     = (usercurrentsport == "Baseball")

label variable track_field  "Track and Field"
label variable martial_arts "Martial Arts"


* --- Parse test date ---
gen strL td_clean = strtrim(testdate)
gen byte mm = .
gen byte dd = .
gen int  yy = .
quietly replace mm = real(ustrregexs(1)) if ustrregexm(td_clean, "^([0-9]{1,2})/([0-9]{1,2})/([0-9]{2,4})$")
quietly replace dd = real(ustrregexs(2)) if ustrregexm(td_clean, "^([0-9]{1,2})/([0-9]{1,2})/([0-9]{2,4})$")
quietly replace yy = real(ustrregexs(3)) if ustrregexm(td_clean, "^([0-9]{1,2})/([0-9]{1,2})/([0-9]{2,4})$")
replace yy = yy + 2000 if yy < 60
replace yy = yy + 1900 if inrange(yy, 60, 99)
gen int    test_date  = mdy(mm, dd, yy)
gen double testdate_d = date(testdate, "MDY")
format %td test_date testdate_d

* --- Re-align HCAMP year to the P-20 school year (spring year); see header ---
gen int sy_hcamp_raw = sy
replace sy = yy + 1 if inrange(mm, 7, 12) & !missing(yy)
replace sy = yy     if inrange(mm, 1, 6)  & !missing(yy)
gen int sy_shift = sy - sy_hcamp_raw
di _n "=== Change in HCAMP year after re-alignment (all tests) ==="
tab sy_shift, missing
tab mm sy_shift, missing
drop sy_shift

* One test per student per day
bysort research_id test_date: keep if _n == 1

* Annual concussion count: each Post-Injury 1 test = one new concussion
gen post_injury_1 = (testtype == "Post-Injury 1")

preserve
    collapse (sum) sy_concussions = post_injury_1, by(research_id sy)
    tempfile sy_totals
    save `sy_totals'
restore
merge m:1 research_id sy using `sy_totals', nogen

* Keep earliest test per student-year
bysort research_id sy (testdate_d): keep if _n == 1

* Self-reported concussions from earliest test in year
rename usernumberofconcussions total_concussions

* Keep only analysis-relevant variables
keep research_id sy sy_concussions total_concussions ///
     Wrestling Volleyball track_field martial_arts Tennis Swimming ///
     Softball Soccer Paddling Football Cheerleading Basketball Baseball

sort research_id sy
save "Data/Processed Data/hcamp_cleaned.dta", replace


* ============================================================
* PART B: P-20 DATA CLEANING  (subject GPAs, AP flags, demographics, behavior)
* ============================================================

* --- Demographics ---
import excel "Data/raw_data/DXP1027_HCAMP_Table1-Demographics.xlsx", ///
    sheet("Table1_Demographics") firstrow clear
rename (RESEARCH_ID SY GradeLevel) (research_id sy GradeLevel_demo)
format research_id %15.0f
tempfile temp_Demographics
save `temp_Demographics'

* --- Academic data ---
import excel "Data/raw_data/DXP1027_HCAMP_Table2-Academics.xlsx", ///
    sheet("Table2_Academics") firstrow clear
rename (RESEARCH_ID SY) (research_id sy)
format research_id %15.0f
sort research_id sy
merge 1:1 research_id sy using `temp_Demographics'
keep if _merge == 3
drop _merge
tempfile temp_Academics
save `temp_Academics'

* --- Behavioral data ---
import excel "Data/raw_data/DXP1027_HCAMP_Table3-Behavioral.xlsx", ///
    sheet("Table3-Behavioral") firstrow clear
rename (RESEARCH_ID SY) (research_id sy)
format research_id %15.0f
sort research_id sy
merge 1:1 research_id sy using `temp_Academics'
keep if _merge == 3
drop _merge
sort research_id sy
tempfile temp_Behavioral
save `temp_Behavioral'

* --- Science GPA ---
import excel "Data/raw_data/DXP1027_HCAMP_Table2c-Academics (Science Courses).xlsx", ///
    sheet("Table2c_Science_Courses") firstrow clear
format RESEARCH_ID %15.0f
gen byte number_sci = .
replace number_sci = 4 if Grade == "A"
replace number_sci = 3 if Grade == "B"
replace number_sci = 2 if Grade == "C"
replace number_sci = 1 if Grade == "D"
replace number_sci = 0 if Grade == "F"
replace number_sci = . if inlist(upper(trim(Grade)), "I", "S", "U")
destring CreditsEarned, replace force
bysort RESEARCH_ID SY: gen gradepoint_sci = number_sci * CreditsEarned
format RESEARCH_ID %15.0f
* Subject GPA: weighted by credits ATTEMPTED so F grades count as 0.0, over
* letter-graded courses (A-F) only, so S/U/I courses add neither points nor
* credits. A student who failed every course in the subject gets 0.0.
destring CreditsAttempted, replace force
gen double cr_sci  = CreditsAttempted if !missing(number_sci)
gen double gpfix_sci = number_sci * cr_sci
bysort RESEARCH_ID SY: egen double total_gradepts_sci  = total(gpfix_sci)
bysort RESEARCH_ID SY: egen double total_creditpts_sci = total(cr_sci)
gen double sci_gpa = total_gradepts_sci / total_creditpts_sci if total_creditpts_sci > 0
* Inputs to core GPA (Part C): all letter-graded courses in the subject,
* weighted by credits earned. S/U/I grades and missing credits are excluded.
gen double agp_sci = number_sci * CreditsEarned
gen double ace_sci = CreditsEarned if !missing(agp_sci)
bysort RESEARCH_ID SY: egen double ann_gp_sci = total(agp_sci)
bysort RESEARCH_ID SY: egen double ann_ce_sci = total(ace_sci)
bysort RESEARCH_ID SY: egen int    ann_n_sci  = count(agp_sci)
rename (RESEARCH_ID SY CreditsEarned) (research_id sy CreditsEarned_sci)
* AP indicator — flag any AP course, then collapse to student-year max
gen strL title_u = upper(TitleStnd)
gen byte AP_sci = 0
replace AP_sci = 1 if strpos(title_u, "ADVANCED PLACEMENT")
replace AP_sci = 1 if substr(title_u,1,3) == "AP "  | substr(title_u,1,3) == "AP-"  ///
                    | strpos(title_u, " AP ")         | strpos(title_u, " AP-")       ///
                    | strpos(title_u, "(AP)")         | strpos(title_u, " AP)")
replace AP_sci = 1 if strpos(title_u, "PRE-AP") | strpos(title_u, "PRE AP")
bysort research_id sy: egen AP_sci_any = max(AP_sci)
keep research_id sy sci_gpa gradepoint_sci CreditsEarned_sci AP_sci_any ann_gp_sci ann_ce_sci ann_n_sci
format research_id %15.0f
bysort research_id sy: keep if _n == 1
sort research_id sy
merge 1:1 research_id sy using `temp_Behavioral'
drop _merge
sort research_id sy
tempfile temp_Science
save `temp_Science'

* --- Math GPA ---
import excel "Data/raw_data/DXP1027_HCAMP_Table2b-Academics (Math Courses).xlsx", ///
    sheet("Table2b_Math_Courses") firstrow clear
gen byte number_math = .
replace number_math = 4 if Grade == "A"
replace number_math = 3 if Grade == "B"
replace number_math = 2 if Grade == "C"
replace number_math = 1 if Grade == "D"
replace number_math = 0 if Grade == "F"
replace number_math = . if inlist(upper(trim(Grade)), "I", "S", "U")
destring CreditsEarned, replace force
bysort RESEARCH_ID SY: gen gradepoint_math = number_math * CreditsEarned
format RESEARCH_ID %15.0f
* Subject GPA: weighted by credits ATTEMPTED so F grades count as 0.0, over
* letter-graded courses (A-F) only, so S/U/I courses add neither points nor
* credits. A student who failed every course in the subject gets 0.0.
destring CreditsAttempted, replace force
gen double cr_math  = CreditsAttempted if !missing(number_math)
gen double gpfix_math = number_math * cr_math
bysort RESEARCH_ID SY: egen double total_gradepts_math  = total(gpfix_math)
bysort RESEARCH_ID SY: egen double total_creditpts_math = total(cr_math)
gen double math_gpa = total_gradepts_math / total_creditpts_math if total_creditpts_math > 0
* Inputs to core GPA (Part C): all letter-graded courses in the subject,
* weighted by credits earned. S/U/I grades and missing credits are excluded.
gen double agp_math = number_math * CreditsEarned
gen double ace_math = CreditsEarned if !missing(agp_math)
bysort RESEARCH_ID SY: egen double ann_gp_math = total(agp_math)
bysort RESEARCH_ID SY: egen double ann_ce_math = total(ace_math)
bysort RESEARCH_ID SY: egen int    ann_n_math  = count(agp_math)
rename (RESEARCH_ID SY CreditsEarned) (research_id sy CreditsEarned_math)
* AP indicator — flag any AP course, then collapse to student-year max
gen strL title_u = upper(TitleStnd)
gen byte AP_math = 0
replace AP_math = 1 if strpos(title_u, "ADVANCED PLACEMENT")
replace AP_math = 1 if substr(title_u,1,3) == "AP "  | substr(title_u,1,3) == "AP-"  ///
                     | strpos(title_u, " AP ")         | strpos(title_u, " AP-")       ///
                     | strpos(title_u, "(AP)")         | strpos(title_u, " AP)")
replace AP_math = 1 if strpos(title_u, "PRE-AP") | strpos(title_u, "PRE AP")
bysort research_id sy: egen AP_math_any = max(AP_math)
keep research_id sy math_gpa gradepoint_math CreditsEarned_math AP_math_any ann_gp_math ann_ce_math ann_n_math
format research_id %15.0f
bysort research_id sy: keep if _n == 1
sort research_id sy
merge 1:1 research_id sy using `temp_Science'
drop _merge
sort research_id sy
tempfile temp_Maths
save `temp_Maths'

* --- English GPA ---
import excel "Data/raw_data/DXP1027_HCAMP_Table2a-Academics (English Courses).xlsx", ///
    sheet("Table2a_English_Courses") firstrow clear
format RESEARCH_ID %15.0f
gen byte number_eng = .
replace number_eng = 4 if Grade == "A"
replace number_eng = 3 if Grade == "B"
replace number_eng = 2 if Grade == "C"
replace number_eng = 1 if Grade == "D"
replace number_eng = 0 if Grade == "F"
replace number_eng = . if inlist(upper(trim(Grade)), "I", "S", "U")
destring CreditsEarned, replace force
bysort RESEARCH_ID SY: gen gradepoint_eng = number_eng * CreditsEarned
format RESEARCH_ID %15.0f
* Subject GPA: weighted by credits ATTEMPTED so F grades count as 0.0, over
* letter-graded courses (A-F) only, so S/U/I courses add neither points nor
* credits. A student who failed every course in the subject gets 0.0.
destring CreditsAttempted, replace force
gen double cr_eng  = CreditsAttempted if !missing(number_eng)
gen double gpfix_eng = number_eng * cr_eng
bysort RESEARCH_ID SY: egen double total_gradepts_eng  = total(gpfix_eng)
bysort RESEARCH_ID SY: egen double total_creditpts_eng = total(cr_eng)
gen double eng_gpa = total_gradepts_eng / total_creditpts_eng if total_creditpts_eng > 0
* Inputs to core GPA (Part C): all letter-graded courses in the subject,
* weighted by credits earned. S/U/I grades and missing credits are excluded.
gen double agp_eng = number_eng * CreditsEarned
gen double ace_eng = CreditsEarned if !missing(agp_eng)
bysort RESEARCH_ID SY: egen double ann_gp_eng = total(agp_eng)
bysort RESEARCH_ID SY: egen double ann_ce_eng = total(ace_eng)
bysort RESEARCH_ID SY: egen int    ann_n_eng  = count(agp_eng)
rename (RESEARCH_ID SY CreditsEarned) (research_id sy CreditsEarned_eng)
* AP indicator — flag any AP course, then collapse to student-year max
gen strL title_u = upper(TitleStnd)
gen byte AP_eng = 0
replace AP_eng = 1 if strpos(title_u, "ADVANCED PLACEMENT")
replace AP_eng = 1 if substr(title_u,1,3) == "AP "  | substr(title_u,1,3) == "AP-"  ///
                    | strpos(title_u, " AP ")         | strpos(title_u, " AP-")       ///
                    | strpos(title_u, "(AP)")         | strpos(title_u, " AP)")
replace AP_eng = 1 if strpos(title_u, "PRE-AP") | strpos(title_u, "PRE AP")
bysort research_id sy: egen AP_eng_any = max(AP_eng)
keep research_id sy eng_gpa gradepoint_eng CreditsEarned_eng AP_eng_any ann_gp_eng ann_ce_eng ann_n_eng
format research_id %15.0f
bysort research_id sy: keep if _n == 1
sort research_id sy
merge 1:1 research_id sy using `temp_Maths'
keep if _merge == 3
drop _merge
tempfile temp_English
save `temp_English'


* ============================================================
* PART C: COMBINE SUBJECT FILES AND CLEAN DEMOGRAPHICS
* ============================================================

* --- Core GPA (variable annual_gpa) ---
* Average over all letter-graded science, math and English courses in the
* school year, weighted by credits earned. Defined only when the student has
* at least one letter-graded course in each of the three subjects that year.
gen byte core3 = ann_n_sci > 0 & ann_n_math > 0 & ann_n_eng > 0 ///
    & !missing(ann_n_sci, ann_n_math, ann_n_eng)
gen double total_gradepts  = cond(core3, ann_gp_sci + ann_gp_math + ann_gp_eng, 0)
gen double total_creditpts = cond(core3, ann_ce_sci + ann_ce_math + ann_ce_eng, 0)
gen double annual_gpa = total_gradepts / total_creditpts if total_creditpts > 0
drop core3 ann_gp_* ann_ce_* ann_n_*

* --- AP: 1 if student took any AP course in any subject that year ---
gen byte AP = max(AP_sci_any, AP_math_any, AP_eng_any)
replace AP = 0 if missing(AP)

* --- Collapse to one row per student-year ---
bysort research_id sy: gen byte tag = (_n == 1)
keep if tag
drop tag

sort research_id sy

* --- Cumulative GPA (running across school years) ---
bysort research_id: gen double cum_gradepts  = sum(total_gradepts)
bysort research_id: gen double cum_creditpts = sum(total_creditpts)
gen double cumulative_gpa = cum_gradepts / cum_creditpts
replace cumulative_gpa = . if cum_creditpts == 0

* --- Demographics ---
tab Ethnicity, gen(eth_)
rename eth_1 asian
rename eth_2 filipino
rename eth_3 nativehawaiian
rename eth_4 other
rename eth_5 pacificislander
rename eth_6 white

tab Gender, gen(gender_)
rename gender_1 female
rename gender_2 male

gen age = sy - BirthYear

gen Repeated = 0
replace Repeated = 1 if RepeatedaGradeLevel == "Y"

destring GradeLevel, replace force
destring SCHOOL_CODE DOE_MATH_PL DOE_MATH_SS DOE_READING_PL DOE_READING_SS ///
    DOE_ACT_COMPOSITE DOE_ACT_ENGLISH DOE_ACT_MATH DOE_ACT_SCIENCE, replace force

tab GraduationStatus, gen(status_)
rename status_1 cert_of_compl
rename status_2 Continuing
rename status_3 Dropout
rename status_4 Graduated
rename status_5 Transfer

* --- Behavioral variables ---
rename (DOE_DAYS_ABSENT DOE_INSTRUCTIONAL_SCHOOL_DAYS ///
        DOE_CLASSA_OFFENSE_CNT DOE_CLASSB_OFFENSE_CNT) ///
       (days_absent school_days classA_offense classB_offense)
replace classA_offense = 0 if classA_offense == .
replace classB_offense = 0 if classB_offense == .

sort research_id sy


* ============================================================
* PART D: MERGE IN HCAMP DATA  (P-20 rows kept; HCAMP-only rows dropped)
* ============================================================

merge 1:1 research_id sy using "Data/Processed Data/hcamp_cleaned.dta"
di _n "=== Diagnostic: P-20 x HCAMP merge (2 = HCAMP-only, dropped) ==="
tab _merge
drop if _merge == 2   // drop HCAMP-only rows (pre-HS years with no P-20 record)
drop _merge

rename (EconomicallyDisadvantagedStatu DOE_MATH_SS DOE_READING_SS) ///
       (econ_disadvantaged math_score_ss reading_score_ss)

encode Ethnicity, gen(ethnicity)

* Zero out missing HCAMP variables for students with no HCAMP record
replace sy_concussions = 0 if missing(sy_concussions)

foreach v in Wrestling Volleyball Tennis Swimming Softball Soccer Paddling ///
             Football Cheerleading Basketball Baseball martial_arts track_field ///
             ELLStatus SPEDStatus econ_disadvantaged {
    replace `v' = 0 if missing(`v')
}

sort research_id sy


* ============================================================
* PART E: SAMPLE RESTRICTIONS AND DERIVED OUTCOMES
* ============================================================

* Drop students observed for more than 6 school years
bysort research_id: gen years_in_data = _N
keep if years_in_data <= 6
drop years_in_data

* Cumulative concussions: running sum of HS concussions only
bysort research_id (sy): gen cum_concussions = sum(sy_concussions)

* Behavioral offense: count of Class A + Class B offenses
gen offense = classA_offense + classB_offense

* Drop intermediate computation variables
drop gradepoint_sci gradepoint_math gradepoint_eng          ///
     CreditsEarned_sci CreditsEarned_math CreditsEarned_eng  ///
     total_gradepts total_creditpts cum_gradepts cum_creditpts ///
     AP_sci_any AP_math_any AP_eng_any


* ============================================================
* VARIABLE LABELS
* ============================================================

label var sy               "School year (spring year; 2011 = 2010-11)"
label var annual_gpa       "Annual GPA"
label var math_gpa         "Math GPA"
label var eng_gpa          "English GPA"
label var sci_gpa          "Science GPA"
label var cumulative_gpa   "Cumulative GPA (running)"
label var AP               "Any AP course (any subject)"
label var days_absent      "Days absent"
label var offense          "Total behavioral offenses (Class A + B)"
label var classA_offense   "Class A offenses (count)"
label var classB_offense   "Class B offenses (count)"
label var sy_concussions   "Concussions in school year"
label var cum_concussions  "Cumulative concussions to date"
label var total_concussions "Self-reported total concussions (HCAMP assessment)"
label var male             "Male"
label var econ_disadvantaged "Economically disadvantaged"
label var ELLStatus        "English Language Learner"
label var SPEDStatus       "Special Education"
label var age              "Age (school year - birth year)"
label var SCHOOL_CODE      "School code"
label var track_field      "Track and Field"
label var martial_arts     "Martial Arts"

sort research_id sy


* ============================================================
* PART F: TREATMENT VARIABLES  -> saves Data/Processed Data/regdata.dta
*   g, g2            first / second concussion school year (0 = never)
*   ever_treated(2)  analysis samples for the CS DiD (1+ / 2+ concussions)
*   sy_conc_lag      concussions in the previous school year (IDFE models)
*   ELLStatus_bl / SPEDStatus_bl  ELL / SPED in first observed year (CS DiD)
*   gr10 / gr11      grade-level indicators (9th omitted; CS DiD controls)
* ============================================================

* ---- 1+ Concussions ----

* Set panel structure
xtset research_id sy

* Indicator: student has any cumulative concussion
gen treated = cum_concussions > 0

* Group variable: first school year student was treated (0 = never treated)
bysort research_id (sy): egen g = min(cond(treated == 1, sy, .))

* Never-treated units get 0
replace g = 0 if missing(g)

label var g "First concussion school year (0 = never treated)"
tab g

* Ever-treated indicator: 1 if student had 1–10 cumulative concussions at any point
bysort research_id: egen ever_treated = max(cum_concussions > 0 & cum_concussions <= 10)


* ---- 2+ Concussions ----

* Indicator: student has 2+ cumulative concussions
gen treated2 = cum_concussions > 1 & cum_concussions != .

* Group variable: first school year student reached 2+ concussions (0 = never treated)
bysort research_id (sy): egen g2 = min(cond(treated2 == 1, sy, .))

* Never-treated units get 0
replace g2 = 0 if missing(g2)

label var g2 "Second concussion school year (0 = never treated)"
tab g2

* Ever-treated indicator: 1 if student had 2–10 cumulative concussions at any point
bysort research_id: egen ever_treated2 = max(cum_concussions > 1 & cum_concussions <= 10)


* ---- Drop Problematic Observations ----
/* Students whose treatment timing (g - sy) falls outside a plausible window are
   likely the result of P-20 incorrectly merging students with the same name
   across different enrollment periods. */

gen t = g - sy
drop if t < -9 & g > 0
drop if t > 6


* ---- Create Lagged Concussion Variable ----
xtset research_id sy

gen sy_conc_lag = L1.sy_concussions

* ---- Baseline ELL / SPED status (CS DiD controls) ----
* Value in the student's FIRST observed school year in the panel, held fixed
* for all of that student's years.
bysort research_id (sy): gen byte ELLStatus_bl  = ELLStatus[1]
bysort research_id (sy): gen byte SPEDStatus_bl = SPEDStatus[1]
label var ELLStatus_bl  "English language learner, first year observed"
label var SPEDStatus_bl "Special education, first year observed"

* ---- Grade-level indicators (CS DiD controls) ----
* Year-varying. csdid holds covariates at their base-year (t-1) value, so in
* the CS DiD these control for the grade the student was in the year before
* the concussion. Built by hand (9th omitted, no 12th) because base-year
* grade is never 12; i.GradeLevel adds an all-zero 12th-grade dummy that
* makes every csdid cell fail.
gen byte gr10 = (GradeLevel == 10) if !missing(GradeLevel)
gen byte gr11 = (GradeLevel == 11) if !missing(GradeLevel)
label var gr10 "10th grade (indicator)"
label var gr11 "11th grade (indicator)"

di _n "=== Diagnostic: treatment cohorts ==="
egen _tag = tag(research_id)
tab g if _tag
tab g2 if _tag
tab GradeLevel if sy == g & g > 0
drop _tag

save "Data/Processed Data/regdata.dta", replace
