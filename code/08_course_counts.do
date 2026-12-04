* ==============================================================================
* Concussions in the Classroom
* 08_course_counts.do — Course-taking outcomes (math and science courses)
* ------------------------------------------------------------------------------
* Purpose : Builds two student-year outcomes from the raw P-20 course files and
*           estimates the baseline Callaway-Sant'Anna DiD for the first and
*           second concussion:
*             n_math_courses  number of math courses taken in the school year
*             n_sci_courses   number of science courses taken in the school year
*           A course is a distinct course code (ACCNStnd) within the
*           student-year, so a year-long course recorded as two half-credit
*           semester rows counts once. Student-years in regdata.dta with no
*           rows in a course file count as 0.
*           Specification as in the main annual GPA tables (02_data_analysis.do):
*           csdid, dripw, not-yet-treated comparisons, long2 (t-1 = 0), standard
*           errors clustered by student, baseline controls.
* Requires: 01_data_cleaning.do (creates regdata.dta)
* Input   : Data/raw_data/DXP1027_HCAMP_Table2b-Academics (Math Courses).xlsx
*           Data/raw_data/DXP1027_HCAMP_Table2c-Academics (Science Courses).xlsx
*           Data/raw_data/DXP1027_HCAMP_Table0-Matched Participant Data_2010-2024.csv
*             (used to build contact_baseline)
*           Data/Processed Data/regdata.dta
* Output  : tables/course_counts_csdid.dta, .csv (all event-time estimates)
*           tables/course_counts_csdid.tex
*           (these estimates feed Table 7 via 10_course_taking_table.do)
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

* --- 1. Course counts per student-year, by subject file ---
foreach s in math sci {
    if "`s'" == "math" local fname "2b-Academics (Math Courses)"
    if "`s'" == "math" local sheet "Table2b_Math_Courses"
    if "`s'" == "sci"  local fname "2c-Academics (Science Courses)"
    if "`s'" == "sci"  local sheet "Table2c_Science_Courses"
    import excel "Data/raw_data/DXP1027_HCAMP_Table`fname'.xlsx", sheet("`sheet'") firstrow clear
    format RESEARCH_ID %15.0f
    replace ACCNStnd = strtrim(ACCNStnd)
    replace ACCNStnd = upper(strtrim(TitleStnd)) if ACCNStnd == ""
    * Keep one row per distinct course in the student-year
    contract RESEARCH_ID SY ACCNStnd
    gen byte one = 1
    collapse (sum) n_`s'_courses = one, by(RESEARCH_ID SY)
    rename (RESEARCH_ID SY) (research_id sy)
    tempfile c_`s'
    save `c_`s''
}

* --- 2. contact_baseline (same construction as 02_data_analysis.do) ---
* Indicator for a contact sport at the student's first HCAMP record.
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

* --- 3. Analysis panel with the course-count outcomes ---
use "Data/Processed Data/regdata.dta", clear
merge m:1 research_id using `contact', keep(master match)
replace contact_baseline = 0 if _merge == 1
drop _merge
foreach s in math sci {
    merge 1:1 research_id sy using `c_`s'', keep(master match) nogen
}
foreach v in n_math_courses n_sci_courses {
    replace `v' = 0 if missing(`v')
}
label var n_math_courses "Number of math courses"
label var n_sci_courses  "Number of science courses"
tempfile analysis
save `analysis'

* --- 4. Callaway-Sant'Anna DiD for each outcome and treatment ---
* Every event-time coefficient is posted to course_counts_csdid.dta.
local baseline_spec male i.ethnicity ELLStatus_bl SPEDStatus_bl econ_disadvantaged gr10 gr11
local outcomes n_math_courses n_sci_courses

tempname pf
postfile `pf' str3 treat str16 outcome str10 coef double(b se) long(N N_unique) ///
    using "tables/course_counts_csdid.dta", replace

foreach tr in g g2 {
    if "`tr'" == "g"  local ev ever_treated
    if "`tr'" == "g2" local ev ever_treated2
    use `analysis', clear
    keep if `ev' == 1
    foreach y of local outcomes {
        csdid `y' `baseline_spec' if `ev'==1, ivar(research_id) time(sy) gvar(`tr') method(dripw) vce(cluster research_id) long2
        scalar N1 = e(N)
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
            post `pf' ("`tr'") ("`y'") ("`c'") (B[1,`k']) (sqrt(V[`k',`k'])) (N1) (Nu)
        }
    }
}
postclose `pf'

* --- 5. Event-study table ---
* Columns = treatment x subject, rows = event time:
*   (1) first concussion, math    (2) first concussion, science
*   (3) second concussion, math   (4) second concussion, science
use "tables/course_counts_csdid.dta", clear
export delimited using "tables/course_counts_csdid.csv", replace

gen double z = abs(b / se)
gen str3 stars = cond(z >= 2.576, "***", cond(z >= 1.96, "**", cond(z >= 1.645, "*", "")))
gen str20 bs = string(b, "%9.3f") + cond(stars != "", "\sym{" + stars + "}", "")
gen str20 ss = "(" + string(se, "%9.3f") + ")"

file open fh using "tables/course_counts_csdid.tex", write replace
file write fh "\begin{table}[htbp]\centering" _n
file write fh "\def\sym#1{\ifmmode^{#1}\else\(^{#1}\)\fi}" _n
file write fh "\caption{Effects of Concussions on Course-Taking\label{tab:course_counts_csdid}}" _n
file write fh "\begin{tabular}{l*{4}{c}}" _n "\toprule" _n
file write fh " & \multicolumn{2}{c}{First Concussion} & \multicolumn{2}{c}{Second Concussion} \\" _n
file write fh "\cmidrule(lr){2-3}\cmidrule(lr){4-5}" _n
file write fh " & (1) & (2) & (3) & (4) \\" _n
file write fh " & Math Courses & Science Courses & Math Courses & Science Courses \\" _n "\midrule" _n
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
foreach n in N N_unique {
    if "`n'" == "N"        local nline "Student-Years"
    if "`n'" == "N_unique" local nline "Unique Students"
    foreach tr in g g2 {
        foreach y of local outcomes {
            quietly summarize `n' if treat == "`tr'" & outcome == "`y'"
            local nline "`nline' & `: display %9.0fc r(max)'"
        }
    }
    file write fh "`nline' \\" _n
}
file write fh "\bottomrule" _n "\end{tabular}" _n
file write fh "\begin{minipage}{0.95\textwidth}\footnotesize" _n
file write fh "Notes: Callaway--Sant'Anna estimates (doubly robust, not-yet-treated comparison students, universal base period \$t-1\$). Standard errors clustered by student in parentheses. Outcomes are the number of distinct math or science courses taken in the school year. \sym{*} \$p<0.10\$, \sym{**} \$p<0.05\$, \sym{***} \$p<0.01\$." _n
file write fh "\end{minipage}" _n "\end{table}" _n
file close fh
