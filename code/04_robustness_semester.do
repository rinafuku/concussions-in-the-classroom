* ==============================================================================
* Concussions in the Classroom
* 04_robustness_semester.do — Callaway-Sant'Anna estimates by semester of injury
* ------------------------------------------------------------------------------
* Purpose : Supplementary analysis (not reported in the paper). Re-estimates the
*            baseline Callaway-Sant'Anna event study separately for students
*            whose treating concussion occurred in the fall (July-December) or
*            spring (January-June) semester, for the first (g) and second (g2)
*            concussion. Treated and not-yet-treated comparison students are both
*            drawn from the same half-year group. Descriptive only: the two halves
*            differ in sport composition.
*            Specification: baseline controls (no BirthYear), doubly robust
*            estimator, universal base period (long2), as in 02_data_analysis.do.
* Requires: 01_data_cleaning.do
* Input   : Data/raw_data/DXP1027_HCAMP_Table0-Matched Participant Data_2010-2024.csv
*           Data/Processed Data/regdata.dta
* Output  : tables/robustness_semester/csdid_semester_estimates.csv  (all estimates, long form)
*           tables/robustness_semester/csdid_semester_cells.csv      (students per cohort comparison)
*           tables/robustness_semester/csdid_semester_{g,g2}_{fall,spring}.tex
*             (g = first concussion, g2 = second concussion)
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

* --- Helper: fix LaTeX table labels ---
* esttab escapes "_" as "\_" everywhere, including inside \label{} and \ref{}.
* This restores tab:<file name> in both, for any table in `dir' or in tables/, so
* labels and cross-references in the table notes match.
cap program drop fix_tex_labels
program fix_tex_labels
	args dir
	local files : dir "`dir'" files "*.tex"
	local reffiles : dir "tables" files "*.tex"
	local targets : list files | reffiles
	tempfile tmp
	foreach f of local files {
		foreach t of local targets {
			local lbl = subinstr("`t'", ".tex", "", 1)
			if strpos("`lbl'", "_") == 0 continue
			local esc = subinstr("`lbl'", "_", "\BS_", .)
			foreach k in label ref {
				qui filefilter "`dir'/`f'" "`tmp'", from("`k'{tab:`esc'}") to("`k'{tab:`lbl'}") replace
				if r(occurrences) > 0 qui copy "`tmp'" "`dir'/`f'", replace
			}
		}
	}
end
cap mkdir "tables"
cap mkdir "tables/robustness_semester"


* --- 1. HCAMP: contact sport at first record; concussion dates ---
import delimited "Data/raw_data/DXP1027_HCAMP_Table0-Matched Participant Data_2010-2024.csv", clear
destring sy research_id, replace ignore("Skipped") force
drop if research_id == . | sy == .
format research_id %15.0f
gen strL td_clean = strtrim(testdate)
gen byte mm = real(ustrregexs(1)) if ustrregexm(td_clean, "^([0-9]{1,2})/([0-9]{1,2})/([0-9]{2,4})$")
gen byte dd = real(ustrregexs(2)) if ustrregexm(td_clean, "^([0-9]{1,2})/([0-9]{1,2})/([0-9]{2,4})$")
gen int  yy = real(ustrregexs(3)) if ustrregexm(td_clean, "^([0-9]{1,2})/([0-9]{1,2})/([0-9]{2,4})$")
replace yy = yy + 2000 if yy < 60
replace yy = yy + 1900 if inrange(yy, 60, 99)
gen int test_date = mdy(mm, dd, yy)
format %td test_date

preserve
    bysort research_id (test_date): keep if _n == 1
    gen str40 first_sport = strtrim(usercurrentsport)
    local hc_list `""Wrestling", "Martial Arts", "Soccer", "Basketball", "Cheerleading", "Water Polo", "Rugby", "Boxing""'
    gen byte contact_baseline = inlist(first_sport, `hc_list') | strpos(first_sport, "Football") == 1
    keep research_id contact_baseline
    tempfile contact
    save `contact'
restore

* One test per student per day; each Post-Injury 1 test is one concussion
bysort research_id test_date: keep if _n == 1
keep if testtype == "Post-Injury 1"
* School year aligned to P-20 (spring year), as in 01_data_cleaning.do
replace sy = cond(inrange(mm, 7, 12), yy + 1, yy) if !missing(mm, yy)
keep research_id sy test_date mm
bysort research_id sy (test_date): gen conc_k = _n      // k-th concussion within the school year
tempfile conc
save `conc'


* --- 2. Semester of the treating concussion ---
use "Data/Processed Data/regdata.dta", clear
merge m:1 research_id using `contact', keep(master match)
replace contact_baseline = 0 if _merge == 1
drop _merge
gen cum_prev = cum_concussions - sy_concussions        // concussions before this school year

foreach tr in g g2 {
    local need = cond("`tr'" == "g", 1, 2)
    preserve
        keep if sy == `tr' & `tr' > 0
        gen conc_k = `need' - cum_prev                 // which concussion within that school year
        keep research_id sy conc_k
        merge 1:1 research_id sy conc_k using `conc', keep(master match)
        di _n "=== `tr': treating concussion matched to an HCAMP test date ==="
        tab _merge
        gen byte sem_`tr' = .
        replace sem_`tr' = 1 if inrange(mm, 7, 12)     // Fall
        replace sem_`tr' = 2 if inrange(mm, 1, 6)      // Spring
        keep research_id sem_`tr'
        tempfile sem_`tr'
        save `sem_`tr''
    restore
    merge m:1 research_id using `sem_`tr'', keep(master match) nogen
}
label define sem 1 "Fall" 2 "Spring"
label values sem_g sem_g2 sem

egen tag = tag(research_id)
di _n "=== Students by semester of treating concussion ==="
tab sem_g if tag & ever_treated == 1, missing
tab sem_g2 if tag & ever_treated2 == 1, missing
di _n "=== Contact sport at baseline by semester (first concussion) ==="
tab sem_g contact_baseline if tag & ever_treated == 1, row
drop tag

tempfile analysis
save `analysis'


* --- 3. Callaway-Sant'Anna estimates by semester ---
local controls male i.ethnicity ELLStatus_bl SPEDStatus_bl econ_disadvantaged ///
    gr10 gr11
local outcomes annual_gpa math_gpa eng_gpa sci_gpa offense days_absent

tempname pf pc
postfile `pf' str3 treat str6 sem str12 outcome str10 coef double(b se) long(N N_unique) ///
    using "tables/robustness_semester/csdid_semester_estimates.dta", replace
postfile `pc' str3 treat str6 sem str12 outcome int(cohort t0 t1 rc) long(n_treated n_control) ///
    using "tables/robustness_semester/csdid_semester_cells.dta", replace

eststo clear
foreach tr in g g2 {
    local samp = cond("`tr'" == "g", "ever_treated", "ever_treated2")

    foreach s in 1 2 {
        local sname = cond(`s' == 1, "fall", "spring")
        use `analysis', clear
        keep if `samp' == 1 & sem_`tr' == `s'

        foreach y of local outcomes {
            di _n "##### treat=`tr'  semester=`sname'  outcome=`y' #####"
            cap noi csdid `y' `controls' if `samp' == 1, ivar(research_id) time(sy) ///
                gvar(`tr') method(dripw) vce(cluster research_id) long2
            if _rc {
                di as error "csdid failed: treat=`tr' semester=`sname' outcome=`y'"
                continue
            }
            scalar N1 = e(N)
            egen tag_id = tag(research_id) if e(sample)
            count if tag_id
            scalar Nu = r(N)
            drop tag_id
            matrix G = e(gtt)
            forvalues r = 1/`=rowsof(G)' {
                post `pc' ("`tr'") ("`sname'") ("`y'") (G[`r',1]) (G[`r',2]) (G[`r',3]) (G[`r',4]) ///
                    (G[`r',7] / 2) (G[`r',6] / 2)
            }

            cap noi estat event, estore(`tr'_`sname'_`y')
            if _rc continue
            estadd scalar N = N1 : `tr'_`sname'_`y'
            estadd scalar N_unique = Nu : `tr'_`sname'_`y'

            est restore `tr'_`sname'_`y'
            matrix B = e(b)
            matrix V = e(V)
            local names : colnames B
            local k = 0
            foreach c of local names {
                local ++k
                post `pf' ("`tr'") ("`sname'") ("`y'") ("`c'") (B[1,`k']) (sqrt(V[`k',`k'])) (N1) (Nu)
            }
        }

        local ttl = cond("`tr'"=="g", "First", "Second")
        local ord = cond("`tr'"=="g", "first", "second")
        local tref = cond("`tr'"=="g", "tab:csdid_eventstudy", "tab:csdid_eventstudy2")
        cap noi esttab `tr'_`sname'_annual_gpa `tr'_`sname'_math_gpa `tr'_`sname'_eng_gpa ///
               `tr'_`sname'_sci_gpa `tr'_`sname'_offense `tr'_`sname'_days_absent ///
            using "tables/robustness_semester/csdid_semester_`tr'_`sname'.tex", replace ///
            nonotes postfoot("\bottomrule" "\end{tabular}" ///
            "\begin{minipage}{0.95\textwidth}\footnotesize" ///
            "Notes: Callaway--Sant'Anna event-study estimates with the baseline specification of Table~\ref{`tref'} (doubly robust, not-yet-treated comparison students, universal base period \$t-1\$), estimated only on students whose `ord' concussion occurred in the `sname' semester (fall: July--December; spring: January--June), dated by its HCAMP Post-Injury 1 test. Treated and comparison students are both drawn from this group. Controls: male, race/ethnicity indicators, English language learner and special education status in the student's first observed school year, economic disadvantage, and grade-level indicators (10th and 11th grade; 9th grade omitted), with time-varying controls measured in the base year \$t-1\$. Post-Treatment Avg is the average of the \$t\$ and \$t+1\$ estimates. Standard errors clustered by student in parentheses. \sym{*} \$p<0.10\$, \sym{**} \$p<0.05\$, \sym{***} \$p<0.01\$." ///
            "\end{minipage}" "\end{table}") ///
            booktabs se label b(%9.3f) se(%9.3f) ///
            mtitles("GPA" "Math GPA" "Eng GPA" "Sci GPA" "Behavior Offense" "Days Absent") ///
            title("`ttl' Concussion in the `sname' semester (t-1 = 0)\label{tab:csdid_semester_`tr'_`sname'}") ///
            coeflabel(Pre_avg "Pre-Treatment Avg" Post_avg "Post-Treatment Avg" ///
                      Tm3 "t-3" Tm2 "t-2" Tm1 "t–1" Tp0 "t" Tp1 "t+1" Tp2 "t+2") ///
            drop(Pre_avg) order(Tm2 Tp0 Tp1 Post_avg) ///
            refcat(Tp0 "t-1 (reference)", label("0")) ///
            stats(N N_unique, labels("Student-Years" "Unique Students") fmt(%9.0f)) ///
            star(* 0.10 ** 0.05 *** 0.01)
    }
}
postclose `pf'
postclose `pc'

use "tables/robustness_semester/csdid_semester_estimates.dta", clear
export delimited using "tables/robustness_semester/csdid_semester_estimates.csv", replace
use "tables/robustness_semester/csdid_semester_cells.dta", clear
export delimited using "tables/robustness_semester/csdid_semester_cells.csv", replace

* Restore \label{tab:...} underscores in every table written above
fix_tex_labels "tables/robustness_semester"
