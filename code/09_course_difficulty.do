* ==============================================================================
* Concussions in the Classroom
* 09_course_difficulty.do — Course-difficulty index and CS DiD on course difficulty
* ------------------------------------------------------------------------------
* Purpose : Builds a course-difficulty index and tests whether students move to
*           less demanding courses after a concussion. A course's difficulty is
*           how many grade points lower never-concussed students earn in it than
*           in their other English/math/science courses in the same year, so
*           strong students selecting into AP courses does not make those
*           courses look easy. The index is attached to every student-year and
*           used as the outcome in Callaway-Sant'Anna DiD (dripw, not-yet-treated
*           comparisons, long2 so t-1 = 0, SEs clustered by student).
* Requires: 01_data_cleaning.do (writes regdata.dta, incl. treatment variables)
* Input   : Data/raw_data/DXP1027_HCAMP_Table2a/2b/2c-...xlsx  (course records)
*           Data/Processed Data/regdata.dta
*           Data/raw_data/DXP1027_HCAMP_Table0-...csv  (contact_baseline)
* Output  : tables/course_difficulty_index.csv  (one row per course)
*           tables/course_difficulty_csdid.csv/.dta/.tex
*           (estimates feed Table 7, assembled in 10_course_taking_table.do)
* ==============================================================================

clear all
set more off

* Project root: set in 00_master.do (see README). To run this script on its
* own, first run:  global root "/path/to/project"
if `"$root"' == "" {
    display as error "Set the project root first:  global root " `"""' "/path/to/project" `"""'
    exit 198
}
cd "$root"
cap mkdir "tables"

* --- 1. Stack course records from the three subject files ---
* Course = statewide standardized course code (ACCNStnd); where it is blank, the
* standardized title is used. Letter grades are converted to grade points
* (A=4 ... F=0); other grade types are left missing.
tempfile courses
local first 1
foreach s in eng math sci {
    if "`s'" == "eng"  local fname "2a-Academics (English Courses)"
    if "`s'" == "eng"  local sheet "Table2a_English_Courses"
    if "`s'" == "math" local fname "2b-Academics (Math Courses)"
    if "`s'" == "math" local sheet "Table2b_Math_Courses"
    if "`s'" == "sci"  local fname "2c-Academics (Science Courses)"
    if "`s'" == "sci"  local sheet "Table2c_Science_Courses"
    import excel "Data/raw_data/DXP1027_HCAMP_Table`fname'.xlsx", sheet("`sheet'") firstrow clear
    format RESEARCH_ID %15.0f
    replace ACCNStnd = strtrim(ACCNStnd)
    replace ACCNStnd = upper(strtrim(TitleStnd)) if ACCNStnd == ""
    gen str4 subject = "`s'"
    gen byte gp = .
    replace gp = 4 if Grade == "A"
    replace gp = 3 if Grade == "B"
    replace gp = 2 if Grade == "C"
    replace gp = 1 if Grade == "D"
    replace gp = 0 if Grade == "F"
    keep RESEARCH_ID SY ACCNStnd TitleStnd subject gp
    rename (RESEARCH_ID SY) (research_id sy)
    if !`first' append using `courses'
    save `courses', replace
    local first 0
}

* --- 2. Keep never-concussed students' letter-graded records ---
* Only never-concussed students (g == 0) enter the index, so concussed
* students' own grades never affect a course's measured difficulty.
use "Data/Processed Data/regdata.dta", clear
bysort research_id: keep if _n == 1
keep research_id g
tempfile status
save `status'

use `courses', clear
merge m:1 research_id using `status', keep(match) nogen
keep if g == 0 & !missing(gp)

* --- 3. Grade gap vs. the student's other courses; course means; ranking ---
* For each letter-graded record of student i in year t:
*   gap = grade points in the course
*         - mean grade points in i's OTHER English/math/science courses in t
* Records with no other graded core course that year are dropped. A course's
* mean gap is the average across records; more negative = students earn lower
* grades there than in their other courses = harder. Only courses with at least
* 30 never-concussed records with a gap are ranked. rank_overall pools all
* subjects (1 = hardest); rank_subject ranks within subject. The raw mean grade
* is kept for reference.
bysort research_id sy: egen double sum_gp = total(gp)
bysort research_id sy: gen int n_gp = _N
gen double gap = gp - (sum_gp - gp) / (n_gp - 1) if n_gp >= 2
collapse (first) subject TitleStnd (mean) mean_gap = gap mean_gp = gp ///
    (count) n_records = gap, by(ACCNStnd)
keep if n_records >= 30
egen rank_overall = rank(mean_gap), track
bysort subject: egen rank_subject = rank(mean_gap), track
label var mean_gap     "Mean grade gap vs. student's other core courses, never-concussed"
label var mean_gp      "Mean grade points, never-concussed students"
label var n_records    "Never-concussed records with a gap"
label var rank_overall "Difficulty rank, all courses (1 = hardest)"
label var rank_subject "Difficulty rank within subject (1 = hardest)"
sort rank_overall
order rank_overall rank_subject subject ACCNStnd TitleStnd mean_gap mean_gp n_records
export delimited using "tables/course_difficulty_index.csv", replace
tempfile index
save `index'

count
di _n "Five hardest courses"
list rank_overall subject TitleStnd mean_gap mean_gp n_records in 1/5, noobs clean
gsort -rank_overall
di _n "Five easiest courses"
list rank_overall subject TitleStnd mean_gap mean_gp n_records in 1/5, noobs clean

* --- 4. Student-year outcomes (all students, all records of ranked courses) ---
* difficulty = -mean_gap (grade points; higher = harder). The student-year
* outcome is the mean difficulty of the ranked courses taken that year (any
* grade type), for all core courses and for math, science and English separately.
use `index', clear
gen double difficulty = -mean_gap
keep ACCNStnd difficulty
tempfile idx
save `idx'
use `courses', clear
merge m:1 ACCNStnd using `idx', keep(match) nogen
foreach s in eng math sci {
    gen double d_`s' = difficulty if subject == "`s'"
}
collapse (mean) diff_core = difficulty diff_eng = d_eng diff_math = d_math diff_sci = d_sci, by(research_id sy)
tempfile diff
save `diff'

* --- 5. Baseline contact-sport indicator ---
* Same construction as in 02_data_analysis.do and 08_course_counts.do: the sport
* reported at the student's first HCAMP test, flagged as contact or not.
import delimited "Data/raw_data/DXP1027_HCAMP_Table0-Matched Participant Data_2010-2024.csv", clear
destring sy research_id, replace ignore("Skipped") force
drop if research_id == . | sy == .
format research_id %15.0f
gen strL tdc = strtrim(testdate)
gen int yy = real(ustrregexs(3)) if ustrregexm(tdc, "^([0-9]{1,2})/([0-9]{1,2})/([0-9]{2,4})$")
gen byte mm = real(ustrregexs(1)) if ustrregexm(tdc, "^([0-9]{1,2})/([0-9]{1,2})/([0-9]{2,4})$")
gen byte dd = real(ustrregexs(2)) if ustrregexm(tdc, "^([0-9]{1,2})/([0-9]{1,2})/([0-9]{2,4})$")
replace yy = yy + 2000 if yy < 60
gen int tdate = mdy(mm, dd, yy)
bysort research_id (tdate): keep if _n == 1
gen str40 first_sport = strtrim(usercurrentsport)
local hc_list `""Wrestling", "Martial Arts", "Soccer", "Basketball", "Cheerleading", "Water Polo", "Rugby", "Boxing""'
gen byte contact_baseline = inlist(first_sport, `hc_list') | strpos(first_sport, "Football") == 1
keep research_id contact_baseline
tempfile contact
save `contact'

* --- 6. Analysis panel ---
* Difficulty is expressed relative to the mean among never-concussed students in
* the same grade x school year, because course difficulty rises with grade.
use "Data/Processed Data/regdata.dta", clear
merge m:1 research_id using `contact', keep(master match)
replace contact_baseline = 0 if _merge == 1
drop _merge
merge 1:1 research_id sy using `diff', keep(master match) nogen
di _n "Raw difficulty by grade, never-concussed students"
tabstat diff_core diff_math diff_sci diff_eng if g == 0, by(GradeLevel) stat(mean)
foreach v in diff_core diff_math diff_sci diff_eng {
    rename `v' `v'_raw
    bysort GradeLevel sy: egen double _m = mean(cond(g == 0, `v'_raw, .))
    gen double `v' = `v'_raw - _m
    drop _m
}
label var diff_core "Course difficulty: core courses (rel. to grade x year)"
label var diff_math "Course difficulty: math"
label var diff_sci  "Course difficulty: science"
label var diff_eng  "Course difficulty: English"
tempfile analysis
save `analysis'

* --- 7. Callaway-Sant'Anna DiD ---
* Same estimator as Tables 4-5. Spec 1 = baseline controls (demographics plus
* grade-10 and grade-11 indicators; used in the .tex table). Spec 2 adds
* contact_baseline (reported in the csv only). Results are posted to a dataset,
* one row per spec x treatment x outcome x event-time coefficient.
local spec1 male i.ethnicity ELLStatus_bl SPEDStatus_bl econ_disadvantaged gr10 gr11
local spec2 `spec1' contact_baseline
local outcomes diff_core diff_math diff_sci diff_eng

tempname pf
postfile `pf' byte spec str3 treat str16 outcome str10 coef double(b se) long(N N_unique) double(ymean) ///
    using "tables/course_difficulty_csdid.dta", replace
foreach sp in 1 2 {
foreach tr in g g2 {
    if "`tr'" == "g"  local ev ever_treated
    if "`tr'" == "g2" local ev ever_treated2
    use `analysis', clear
    keep if `ev' == 1
    foreach y of local outcomes {
        csdid `y' `spec`sp'' if `ev'==1, ivar(research_id) time(sy) gvar(`tr') method(dripw) vce(cluster research_id) long2
        scalar N1 = e(N)
        quietly summarize `y' if e(sample) & sy == `tr' - 1
        scalar ym = r(mean)
        estat event
        matrix B = r(b)
        matrix V = r(V)
        egen tag_id = tag(research_id) if e(sample)
        quietly count if tag_id
        scalar Nu = r(N)
        drop tag_id
        local names : colnames B
        local k = 0
        foreach c of local names {
            local ++k
            post `pf' (`sp') ("`tr'") ("`y'") ("`c'") (B[1,`k']) (sqrt(V[`k',`k'])) (N1) (Nu) (ym)
        }
    }
}
}
postclose `pf'

* --- 8. Table: columns = treatment x outcome, rows = event time (spec 1) ---
* Stars: * p<0.10, ** p<0.05, *** p<0.01 (normal critical values).
use "tables/course_difficulty_csdid.dta", clear
export delimited using "tables/course_difficulty_csdid.csv", replace
keep if spec == 1
gen double z = abs(b / se)
gen str3 stars = cond(z >= 2.576, "***", cond(z >= 1.96, "**", cond(z >= 1.645, "*", "")))
gen str20 bs = string(b, "%9.3f") + cond(stars != "", "\sym{" + stars + "}", "")
gen str20 ss = "(" + string(se, "%9.3f") + ")"

file open fh using "tables/course_difficulty_csdid.tex", write replace
file write fh "\begin{table}[htbp]\centering" _n
file write fh "\def\sym#1{\ifmmode^{#1}\else\(^{#1}\)\fi}" _n
file write fh "\caption{Effects of Concussions on the Difficulty of Courses Taken\label{tab:course_difficulty_csdid}}" _n
file write fh "\resizebox{\textwidth}{!}{%" _n
file write fh "\begin{tabular}{l*{8}{c}}" _n "\toprule" _n
file write fh " & \multicolumn{4}{c}{First Concussion} & \multicolumn{4}{c}{Second Concussion} \\" _n
file write fh "\cmidrule(lr){2-5}\cmidrule(lr){6-9}" _n
file write fh " & (1) & (2) & (3) & (4) & (5) & (6) & (7) & (8) \\" _n
file write fh " & Core & Math & Science & English & Core & Math & Science & English \\" _n "\midrule" _n
foreach c in Tm2 Tm1 Tp0 Tp1 Post_avg {
    if "`c'" == "Tm2"      local rlab "t-2"
    if "`c'" == "Tm1"      local rlab "t-1 (reference)"
    if "`c'" == "Tp0"      local rlab "t"
    if "`c'" == "Tp1"      local rlab "t+1"
    if "`c'" == "Post_avg" local rlab "Post-Treatment Avg"
    local bline "`rlab'"
    local sline ""
    foreach tr in g g2 {
        foreach y of local outcomes {
            if "`c'" == "Tm1" {
                local bline "`bline' & 0"
            }
            else {
                quietly levelsof bs if treat == "`tr'" & outcome == "`y'" & coef == "`c'", local(v) clean
                quietly levelsof ss if treat == "`tr'" & outcome == "`y'" & coef == "`c'", local(w) clean
                local bline "`bline' & `v'"
                local sline "`sline' & `w'"
            }
        }
    }
    file write fh "`bline' \\" _n
    if "`c'" != "Tm1" file write fh "`sline' \\" _n
    if "`c'" != "Post_avg" file write fh "\addlinespace" _n
}
file write fh "\midrule" _n
foreach n in ymean N N_unique {
    if "`n'" == "ymean"    local nline "Mean at \$t-1\$ (treated)"
    if "`n'" == "N"        local nline "Student-Years"
    if "`n'" == "N_unique" local nline "Unique Students"
    foreach tr in g g2 {
        foreach y of local outcomes {
            quietly summarize `n' if treat == "`tr'" & outcome == "`y'"
            if "`n'" == "ymean" local nline "`nline' & `: display %9.3f r(max)'"
            else                local nline "`nline' & `: display %9.0fc r(max)'"
        }
    }
    file write fh "`nline' \\" _n
}
file write fh "\bottomrule" _n "\end{tabular}}" _n
file write fh "\begin{minipage}{0.95\textwidth}\footnotesize" _n
file write fh "Notes: Callaway--Sant'Anna estimates (doubly robust, not-yet-treated comparison students, universal base period \$t-1\$). Standard errors clustered by student in parentheses. The outcome is the mean difficulty of the English, math, and science courses a student takes in the school year, measured relative to the mean among never-concussed students in the same grade and school year. A course's difficulty is how many grade points lower never-concussed students earn in it than in their other English, math, and science courses that year, averaged across students. Higher values indicate more difficult courses. \sym{*} \$p<0.10\$, \sym{**} \$p<0.05\$, \sym{***} \$p<0.01\$." _n
file write fh "\end{minipage}" _n "\end{table}" _n
file close fh
