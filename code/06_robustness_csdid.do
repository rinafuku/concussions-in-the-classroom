* ==============================================================================
* Concussions in the Classroom
* 06_robustness_csdid.do — Robustness of the CS DiD annual GPA estimates
* ------------------------------------------------------------------------------
* Purpose : (1) Counts how many students contribute to the first- and
*               second-concussion estimates, by treatment cohort.
*           (2) Re-estimates the annual (core) GPA effects under alternative
*               controls, estimators, comparison groups, samples and standard
*               errors, to check that the baseline results are not driven by
*               a particular modelling choice.
* Requires: 01_data_cleaning.do (creates regdata.dta)
* Input   : Data/Processed Data/regdata.dta
*           Data/raw_data/DXP1027_HCAMP_Table0-Matched Participant Data_2010-2024.csv
*             (used to build contact_baseline)
* Output  : tables/robustness_csdid/robustness_gpa.tex, .csv, .dta
*             (Table 6: robustness of the core GPA estimates)
*           tables/robustness_csdid/cohort_counts_g.tex   (Table A2: first concussion)
*           tables/robustness_csdid/cohort_counts_g2.tex  (Table A3: second concussion)
*           tables/robustness_csdid/cohort_counts.csv, .dta  (both, long form)
* ==============================================================================
*
* Baseline (row 1 of the robustness table) is the main annual GPA specification:
*   csdid annual_gpa [baseline controls], method(dripw), long2 (t-1 = 0),
*   standard errors clustered by student.
* The sample is students with 1+ concussions (first-concussion panel) or 2+
* concussions (second-concussion panel), so the comparison group is students
* not yet treated.
*
* Robustness rows (each changes ONE thing relative to the baseline):
*    2  No controls
*    3  Demographics only (male, ethnicity, ELL, SPED, econ. disadvantaged),
*       i.e. drops the grade-level indicators
*    4  Baseline controls + contact_baseline (contact sport at first HCAMP record)
*    5  method(ipw)  (inverse-probability weighting)
*    6  method(reg)  (outcome regression)
*    7  Wild-bootstrap standard errors (999 reps, Mammen weights, seed 1)
*    8  Adds a never-treated group and uses never-treated comparisons only:
*         first-concussion panel : adds never-concussed students
*         second-concussion panel: adds never-concussed students (students with
*                                  exactly one concussion are dropped)
*    9  Drops treatment cohorts with fewer than 30 treated students
*   10  Balanced panel: students enrolled in grades 9, 10, 11 and 12 in four
*       consecutive school years (no attrition). Defined on enrollment, not
*       GPA: annual GPA is missing for 55% of grade-12 records (3-6% in
*       grades 9-11), so a GPA-balanced panel would drop most students for
*       data reasons rather than attrition.
*
* "Post avg" is the average of the t and t+1 estimates in every row. It equals
* csdid's Post_avg in the baseline, where t and t+1 are the only post periods.
* With a never-treated group (row 8), later horizons (t+2, ...) exist but are
* left out so that every row averages the same horizons.
* Stars: * p<0.10, ** p<0.05, *** p<0.01.

clear all
set more off
* Project root: set in 00_master.do (see README). To run this script on its
* own, first run:  global root "/path/to/project"
if `"$root"' == "" {
    display as error "Set the project root first:  global root " `"""' "/path/to/project" `"""'
    exit 198
}
cd "$root"
cap mkdir "tables/robustness_csdid"

* --- Setup 1: contact_baseline (same construction as 02_data_analysis.do) ---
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

use "Data/Processed Data/regdata.dta", clear
merge m:1 research_id using `contact', keep(master match)
replace contact_baseline = 0 if _merge == 1
drop _merge
tempfile analysis
save `analysis'

* --- Setup 2: control sets and helper programs ---
local baseline_spec male i.ethnicity ELLStatus_bl SPEDStatus_bl econ_disadvantaged gr10 gr11
local demo   male i.ethnicity ELLStatus_bl SPEDStatus_bl econ_disadvantaged

tempname pf pc
postfile `pf' str3 treat byte spec str70 label double(b_Tm2 se_Tm2 b_Tp0 se_Tp0 b_Tp1 se_Tp1 b_Post se_Post) long n_students ///
    using "tables/robustness_csdid/robustness_gpa.dta", replace
postfile `pc' str3 treat int cohort long(n_treated n_tm2 n_tm1 n_t0 n_tp1 n_comp_t0) ///
    using "tables/robustness_csdid/cohort_counts.dta", replace
global PF `pf'

* post_row: posts the Tm2, Tp0 and Tp1 estimates and their average (Tp0+Tp1)/2
* from the active e(b)/e(V) (csdid estat event or csdid_stats).
capture program drop post_row
program define post_row
    args treat spec label nstud
    matrix _B = e(b)
    matrix _V = e(V)
    local out
    foreach c in Tm2 Tp0 Tp1 {
        local j = colnumb(_B, "`c'")
        if missing(`j') local out `out' (.) (.)
        else            local out `out' (_B[1,`j']) (sqrt(_V[`j',`j']))
    }
    * Post avg = (t + t+1) / 2; its SE comes from the covariance matrix
    local a = colnumb(_B, "Tp0")
    local b = colnumb(_B, "Tp1")
    local out `out' ((_B[1,`a'] + _B[1,`b']) / 2) (sqrt((_V[`a',`a'] + _V[`b',`b'] + 2 * _V[`a',`b']) / 4))
    post $PF ("`treat'") (`spec') ("`label'") `out' (`nstud')
end

* count_students: number of unique students in e(sample), returned in r(n)
capture program drop count_students
program define count_students, rclass
    tempvar tg
    egen `tg' = tag(research_id) if e(sample)
    count if `tg' == 1
    return scalar n = r(N)
end

* ==============================================================================
* Main loop: g = first-concussion panel, g2 = second-concussion panel
* ==============================================================================
* Results are posted to two datasets: robustness_gpa.dta (one row per
* specification) and cohort_counts.dta (one row per treatment cohort).
foreach tr in g g2 {
    local samp  = cond("`tr'" == "g", "ever_treated", "ever_treated2")
    * Sample for row 8: adds a never-treated group
    local wide  = cond("`tr'" == "g", "1", "ever_treated2 == 1 | ever_treated == 0")

    * --- Row 1: baseline (and cohort counts from e(gtt)) ---
    use `analysis', clear
    keep if `samp' == 1
    csdid annual_gpa `baseline_spec', ivar(research_id) time(sy) gvar(`tr') method(dripw) vce(cluster research_id) long2
    count_students
    local n = r(n)
    matrix G = e(gtt)
    estat event, estore(base)
    est restore base
    post_row `tr' 1 "Baseline (Tables 4--5)" `n'

    * Cohort counts: treated students observed at each event time (GPA non-missing)
    use `analysis', clear
    keep if `samp' == 1 & !missing(annual_gpa)
    gen int rel = sy - `tr'
    levelsof `tr', local(cohorts)
    foreach c of local cohorts {
        quietly {
            egen _t = tag(research_id) if `tr' == `c'
            count if _t == 1
            local ntr = r(N)
            drop _t
            foreach k in -2 -1 0 1 {
                count if `tr' == `c' & rel == `k'
                local nm = cond(`k' < 0, "m" + string(abs(`k')), "p" + string(`k'))
                local n_`nm' = r(N)
            }
            * Comparison students in the group-time cell that estimates t (base period c-1, period c)
            local ncomp = .
            forvalues r = 1/`=rowsof(G)' {
                if G[`r',1] == `c' & G[`r',2] == `c' - 1 & G[`r',3] == `c' local ncomp = G[`r',6] / 2
            }
        }
        post `pc' ("`tr'") (`c') (`ntr') (`n_m2') (`n_m1') (`n_p0') (`n_p1') (`ncomp')
    }

    * --- Rows 2-6: other controls / estimators ---
    local s = 1
    foreach v in "none" "demo" "contact" "ipw" "reg" {
        local ++s
        if "`v'" == "none"   local ctrl
        if "`v'" == "demo"   local ctrl `demo'
        if "`v'" == "contact" local ctrl `baseline_spec' contact_baseline
        if inlist("`v'", "ipw", "reg") local ctrl `baseline_spec'
        local meth = cond(inlist("`v'", "ipw", "reg"), "`v'", "dripw")
        if "`v'" == "none"   local lab "No controls"
        if "`v'" == "demo"   local lab "Demographic controls only"
        if "`v'" == "contact" local lab "Adds contact sport at baseline"
        if "`v'" == "ipw"    local lab "Inverse-probability weighting"
        if "`v'" == "reg"    local lab "Outcome regression"

        use `analysis', clear
        keep if `samp' == 1
        cap noi csdid annual_gpa `ctrl', ivar(research_id) time(sy) gvar(`tr') method(`meth') vce(cluster research_id) long2
        if _rc {
            post $PF ("`tr'") (`s') ("`lab' (failed)") (.) (.) (.) (.) (.) (.) (.) (.) (.)
            continue
        }
        count_students
        local n = r(n)
        estat event, estore(e`s')
        est restore e`s'
        post_row `tr' `s' "`lab'" `n'
    }

    * --- Row 7: wild-bootstrap standard errors ---
    use `analysis', clear
    keep if `samp' == 1
    csdid annual_gpa `baseline_spec', ivar(research_id) time(sy) gvar(`tr') method(dripw) long2 saverif(rif_tmp_`tr') replace
    count_students
    local n = r(n)
    preserve
    use rif_tmp_`tr', clear
    csdid_stats event, wboot rseed(1) estore(wb)
    est restore wb
    post_row `tr' 7 "Wild-bootstrap standard errors" `n'
    restore
    erase rif_tmp_`tr'.dta

    * --- Row 8: add a never-treated group, never-treated comparisons only ---
    use `analysis', clear
    keep if `wide'
    local lab "Never-treated comparisons"
    cap noi csdid annual_gpa `baseline_spec', ivar(research_id) time(sy) gvar(`tr') method(dripw) vce(cluster research_id) long2
    if _rc {
        post $PF ("`tr'") (8) ("`lab' (failed)") (.) (.) (.) (.) (.) (.) (.) (.) (.)
    }
    else {
        count_students
        local n = r(n)
        estat event, estore(e8)
        est restore e8
        post_row `tr' 8 "`lab'" `n'
    }

    * --- Row 9: drop cohorts with fewer than 30 treated students ---
    use `analysis', clear
    keep if `samp' == 1
    egen _t = tag(research_id)
    bys `tr': egen _ncoh = total(_t)
    drop if `tr' > 0 & _ncoh < 30
    csdid annual_gpa `baseline_spec', ivar(research_id) time(sy) gvar(`tr') method(dripw) vce(cluster research_id) long2
    count_students
    local n = r(n)
    estat event, estore(e11)
    est restore e11
    post_row `tr' 9 "Drops cohorts with fewer than 30 treated students" `n'

    * --- Row 10: balanced panel (enrolled in grades 9-12, 4 consecutive years) ---
    use `analysis', clear
    keep if `samp' == 1
    bys research_id (sy): gen byte _nyr = _N
    bys research_id (sy): gen byte _span = sy[_N] - sy[1] + 1
    bys research_id: egen byte _g9 = max(GradeLevel == 9)
    bys research_id: egen byte _g12 = max(GradeLevel == 12)
    keep if _nyr == 4 & _span == 4 & _g9 & _g12
    csdid annual_gpa `baseline_spec', ivar(research_id) time(sy) gvar(`tr') method(dripw) vce(cluster research_id) long2
    count_students
    local n = r(n)
    estat event, estore(e12)
    est restore e12
    post_row `tr' 10 "Balanced panel (enrolled grades 9--12)" `n'

}
postclose `pf'
postclose `pc'

* ==============================================================================
* Output 1: cohort count tables (Tables A2 and A3)
* ==============================================================================
use "tables/robustness_csdid/cohort_counts.dta", clear
drop if cohort == 0
export delimited using "tables/robustness_csdid/cohort_counts.csv", replace
foreach tr in g g2 {
    local ttl = cond("`tr'" == "g", "first", "second")
    preserve
    keep if treat == "`tr'"
    sort cohort
    file open fh using "tables/robustness_csdid/cohort_counts_`tr'.tex", write replace
    file write fh "\begin{table}[htbp]\centering" _n
    file write fh "\caption{Students contributing to the `ttl'-concussion estimates, by treatment cohort}" _n
    file write fh "\label{tab:cohort_counts_`tr'}" _n
    file write fh "\begin{tabular}{lcccccc}" _n "\toprule" _n
    file write fh " & & \multicolumn{4}{c}{Treated students observed at} & Comparison \\" _n
    file write fh "\cmidrule(lr){3-6}" _n
    file write fh "Cohort (school year) & Treated & t$-$2 & t$-$1 & t & t+1 & students at t \\" _n "\midrule" _n
    forvalues i = 1/`=_N' {
        local cy = cohort[`i']
        local lab = string(`cy' - 1) + "--" + substr(string(`cy'), 3, 2)
        local nc = cond(missing(n_comp_t0[`i']), "--", string(n_comp_t0[`i'], "%9.0fc"))
        file write fh "`lab' & " %9.0fc (n_treated[`i']) " & " %9.0fc (n_tm2[`i']) " & " %9.0fc (n_tm1[`i']) ///
            " & " %9.0fc (n_t0[`i']) " & " %9.0fc (n_tp1[`i']) " & `nc' \\" _n
    }
    collapse (sum) n_treated n_tm2 n_tm1 n_t0 n_tp1
    file write fh "\midrule" _n "Total & " %9.0fc (n_treated[1]) " & " %9.0fc (n_tm2[1]) " & " %9.0fc (n_tm1[1]) ///
        " & " %9.0fc (n_t0[1]) " & " %9.0fc (n_tp1[1]) " & \\" _n
    file write fh "\bottomrule" _n
    file write fh "\multicolumn{7}{p{0.9\textwidth}}{\footnotesize Cohort = school year of the `ttl' concussion. " ///
        "Treated students observed = students in the cohort with a non-missing core GPA in that event year. " ///
        "Comparison students at t = students not yet treated who are used to estimate the cohort's year-t effect " ///
        "(core GPA, baseline specification). Cells with fewer students carry less weight in the aggregated estimates.}\\" _n
    file write fh "\end{tabular}" _n "\end{table}" _n
    file close fh
    restore
}

* ==============================================================================
* Output 2: robustness table (Table 6)
* ==============================================================================

* cell: formats an estimate with significance stars and its standard error
use "tables/robustness_csdid/robustness_gpa.dta", clear
export delimited using "tables/robustness_csdid/robustness_gpa.csv", replace

capture program drop cell
program define cell, rclass
    args b se
    if missing(`b') {
        return local s "--"
        return local e ""
        exit
    }
    local p = 2 * normal(-abs(`b' / `se'))
    local st = cond(`p' < 0.01, "\sym{***}", cond(`p' < 0.05, "\sym{**}", cond(`p' < 0.10, "\sym{*}", "")))
    return local s = string(`b', "%9.3f") + "`st'"
    return local e = "(" + string(`se', "%9.3f") + ")"
end

file open fh using "tables/robustness_csdid/robustness_gpa.tex", write replace
file write fh "\begin{table}[htbp]\centering" _n
file write fh "\def\sym#1{\ifmmode^{#1}\else\(^{#1}\)\fi}" _n
file write fh "\caption{Robustness of the core GPA estimates (t$-$1 = 0)}" _n
file write fh "\label{tab:robustness_gpa}" _n
file write fh "\begin{tabular}{lccccc}" _n "\toprule" _n
file write fh "Specification & t$-$2 & t & t+1 & Post avg. & Students \\" _n "\midrule" _n
foreach tr in g g2 {
    local ttl = cond("`tr'" == "g", "A. First concussion (Table 4)", "B. Second concussion (Table 5)")
    file write fh "\multicolumn{6}{l}{\textit{`ttl'}} \\" _n
    forvalues i = 1/`=_N' {
        if treat[`i'] != "`tr'" continue
        local row = "(" + string(spec[`i']) + ") " + label[`i']
        local l1 "`row'"
        local l2 ""
        foreach c in Tm2 Tp0 Tp1 Post {
            cell `=b_`c'[`i']' `=se_`c'[`i']'
            local l1 "`l1' & `r(s)'"
            local l2 "`l2' & `r(e)'"
        }
        file write fh "`l1' & " %9.0fc (n_students[`i']) " \\" _n
        file write fh "`l2' & \\" _n
    }
    if "`tr'" == "g" file write fh "\midrule" _n
}
file write fh "\bottomrule" _n
file write fh "\multicolumn{6}{p{0.95\textwidth}}{\footnotesize Each row changes one feature of the baseline: " ///
    "Callaway--Sant'Anna, doubly robust, not-yet-treated comparisons, universal base period (t$-$1 = 0), baseline spec controls, " ///
    "SEs clustered by student. " ///
    "Post avg. = average of t and t+1. Standard errors in parentheses. \sym{*} p$<$0.10, \sym{**} p$<$0.05, \sym{***} p$<$0.01.}\\" _n
file write fh "\end{tabular}" _n "\end{table}" _n
file close fh
