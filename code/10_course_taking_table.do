* ==============================================================================
* Concussions in the Classroom
* 10_course_taking_table.do — Table 7: number and difficulty of courses taken
* ------------------------------------------------------------------------------
* Purpose : Combines the CS DiD estimates for the number of math and science
*           courses (08_course_counts.do) with those for math and science course
*           difficulty (09_course_difficulty.do) into one LaTeX table. Panel A
*           is the first concussion, Panel B the second. Columns: number of math
*           courses, number of science courses, math difficulty, science
*           difficulty. All estimates use the baseline specification (as in
*           Tables 4-5).
* Requires: 08_course_counts.do and 09_course_difficulty.do
* Input   : tables/course_counts_csdid.dta      (from 08_course_counts.do)
*           tables/course_difficulty_csdid.dta  (from 09_course_difficulty.do, spec 1)
* Output  : tables/course_taking_csdid.tex
*           (Table 7: Effects of Concussions on the Number and Difficulty of
*           Courses Taken)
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

* --- Combine estimates: math/science difficulty (09) and course counts (08) ---
use "tables/course_difficulty_csdid.dta", clear
keep if spec == 1 & inlist(outcome, "diff_math", "diff_sci")
drop spec ymean
tempfile d
save `d'
use "tables/course_counts_csdid.dta", clear
keep treat outcome coef b se N N_unique
append using `d'

* Column index: 1-2 = number of math/science courses, 3-4 = math/science difficulty
gen byte col = 1*(outcome == "n_math_courses") + 2*(outcome == "n_sci_courses") ///
             + 3*(outcome == "diff_math")      + 4*(outcome == "diff_sci")
gen double z = abs(b / se)
gen str3 stars = cond(z >= 2.576, "***", cond(z >= 1.96, "**", cond(z >= 1.645, "*", "")))
gen str20 bs = string(b, "%9.3f") + cond(stars != "", "\sym{" + stars + "}", "")
gen str20 ss = "(" + string(se, "%9.3f") + ")"

* --- Write the LaTeX table ---
file open fh using "tables/course_taking_csdid.tex", write replace
file write fh "\begin{table}[htbp]\centering" _n
file write fh "\def\sym#1{\ifmmode^{#1}\else\(^{#1}\)\fi}" _n
file write fh "\caption{Effects of Concussions on the Number and Difficulty of Courses Taken\label{tab:course_taking_csdid}}" _n
file write fh "\begin{tabular}{l*{4}{c}}" _n "\toprule" _n
file write fh " & \multicolumn{2}{c}{Number of Courses} & \multicolumn{2}{c}{Course Difficulty} \\" _n
file write fh "\cmidrule(lr){2-3}\cmidrule(lr){4-5}" _n
file write fh " & (1) & (2) & (3) & (4) \\" _n
file write fh " & Math & Science & Math & Science \\" _n
foreach tr in g g2 {
    if "`tr'" == "g"  local plab "Panel A: First Concussion"
    if "`tr'" == "g2" local plab "Panel B: Second Concussion"
    file write fh "\midrule" _n "\multicolumn{5}{l}{\textit{`plab'}} \\" _n "\addlinespace" _n
    foreach c in Tm2 Tm1 Tp0 Tp1 Post_avg {
        if "`c'" == "Tm2"      local rlab "t-2"
        if "`c'" == "Tm1"      local rlab "t-1 (reference)"
        if "`c'" == "Tp0"      local rlab "t"
        if "`c'" == "Tp1"      local rlab "t+1"
        if "`c'" == "Post_avg" local rlab "Post-Treatment Avg"
        local bline "`rlab'"
        local sline ""
        forvalues k = 1/4 {
            if "`c'" == "Tm1" local bline "`bline' & 0"
            else {
                quietly levelsof bs if treat == "`tr'" & col == `k' & coef == "`c'", local(v) clean
                quietly levelsof ss if treat == "`tr'" & col == `k' & coef == "`c'", local(w) clean
                local bline "`bline' & `v'"
                local sline "`sline' & `w'"
            }
        }
        file write fh "`bline' \\" _n
        if "`c'" != "Tm1" file write fh "`sline' \\" _n
        file write fh "\addlinespace" _n
    }
    local nline "Unique Students"
    forvalues k = 1/4 {
        quietly summarize N_unique if treat == "`tr'" & col == `k'
        local nline "`nline' & `: display %9.0fc r(max)'"
    }
    file write fh "`nline' \\" _n
}
file write fh "\bottomrule" _n "\end{tabular}" _n
file write fh "\begin{minipage}{0.95\textwidth}\footnotesize" _n
file write fh "Notes: Callaway--Sant'Anna estimates (doubly robust, not-yet-treated comparison students, universal base period \$t-1\$), with the baseline controls used in Tables 4 and 5. Standard errors clustered by student in parentheses. \sym{*} \$p<0.10\$, \sym{**} \$p<0.05\$, \sym{***} \$p<0.01\$." _n
file write fh "\end{minipage}" _n "\end{table}" _n
file close fh
