* ==============================================================================
* Concussions in the Classroom
* 05_attrition.do — Attrition of never-concussed vs. concussed students
* ------------------------------------------------------------------------------
* Purpose : Supplementary analysis (not reported in the paper). Compares how often
*            students leave the P-20 panel, by concussion status: (A) year-to-year
*            attrition by grade and (B) exit status on the last record.
* Requires: 01_data_cleaning.do
* Input   : Data/Processed Data/regdata.dta
* Output  : figures/fig_attrition.png                  (two-panel chart)
*           tables/attrition/attrition_by_grade.csv    (Panel A numbers)
*           tables/attrition/exit_status.csv           (Panel B numbers)
*           tables/attrition/attrition_tests.txt       (difference tests)
* ==============================================================================

* Definitions
*   Attrition (Panel A): the student is in grade 9, 10 or 11 in school year t and
*     has no record in t+1. Only years t <= 2023 are used (2024 is the last year
*     of data, so its "next year" cannot be observed). Grade 12 is excluded
*     because leaving after 12th grade is normal graduation.
*   Groups:
*     Never concussed   : ever_treated == 0
*     Ever concussed    : ever_treated == 1 (one or more concussions at any point)
*     Already concussed : cum_concussions > 0 in year t (concussed in t or earlier).
*                         This is the cleaner comparison: "ever" concussed students
*                         must stay in school long enough to be concussed, which
*                         mechanically lowers their attrition.
*   Exit status (Panel B): GraduationStatus on the student's last record
*     (Graduated / Transfer / Dropout / Other), for students whose last record is
*     before 2024.

clear all
set more off
* Project root: set in 00_master.do (see README). To run this script on its
* own, first run:  global root "/path/to/project"
if `"$root"' == "" {
    display as error "Set the project root first:  global root " `"""' "/path/to/project" `"""'
    exit 198
}
cd "$root"
capture mkdir "tables/attrition"

use "Data/Processed Data/regdata.dta", clear
sort research_id sy

* --- Panel A: year-to-year attrition by grade ---
by research_id: gen byte left = (sy[_n+1] != sy + 1)
keep if sy <= 2023

gen byte already = cum_concussions > 0 & !missing(cum_concussions)

* Difference tests (linear probability models, SEs clustered by student; grade x year FE)
log using "tables/attrition/attrition_tests.txt", text replace
di "Attrition = no record in t+1; grades 9-11; t <= 2023"
di _n "Mean attrition by group"
tabstat left if inrange(GradeLevel, 9, 11), by(ever_treated) stat(mean n)
tabstat left if inrange(GradeLevel, 9, 11), by(already) stat(mean n)
di _n "(1) Ever concussed vs never"
reg left ever_treated i.GradeLevel##i.sy if inrange(GradeLevel, 9, 11), vce(cluster research_id)
di _n "(2) Already concussed by year t vs not (yet)"
reg left already i.GradeLevel##i.sy if inrange(GradeLevel, 9, 11), vce(cluster research_id)
log close

preserve
keep if inrange(GradeLevel, 9, 11)
gen byte grp = .
replace grp = 1 if ever_treated == 0
replace grp = 2 if ever_treated == 1
expand 2 if already == 1, gen(dup)
replace grp = 3 if dup == 1
collapse (mean) rate = left (sd) sd = left (count) n = left, by(grp GradeLevel)
gen se = sqrt(rate * (1 - rate) / n)
gen lo = 100 * (rate - 1.96 * se)
gen hi = 100 * (rate + 1.96 * se)
replace rate = 100 * rate
label define grp 1 "Never concussed" 2 "Ever concussed" 3 "Already concussed by year t"
label values grp grp
export delimited grp GradeLevel rate lo hi n using "tables/attrition/attrition_by_grade.csv", replace

gen x = (GradeLevel - 9) * 4 + grp
twoway (bar rate x if grp == 1, barwidth(0.9) color("68 114 196")) ///
       (bar rate x if grp == 2, barwidth(0.9) color("237 125 49")) ///
       (bar rate x if grp == 3, barwidth(0.9) color("237 125 49%45")) ///
       (rcap lo hi x, lcolor(gs5)), ///
       xlabel(2 "Grade 9" 6 "Grade 10" 10 "Grade 11", noticks labsize(small)) ///
       ylabel(0(2)10, angle(0) labsize(small) grid glcolor(gs14)) ///
       ytitle("% with no record next year", size(small)) xtitle("") ///
       title("A. Annual attrition by grade", size(medsmall) position(11)) ///
       legend(order(1 "Never concussed" 2 "Ever concussed" 3 "Already concussed by year t") ///
              rows(1) size(small) region(lcolor(none)) position(6) colgap(6)) ///
       graphregion(color(white)) plotregion(color(white)) name(pA, replace)
restore

* --- Panel B: exit status on the last record (students who left before 2024) ---
use "Data/Processed Data/regdata.dta", clear
bys research_id (sy): keep if _n == _N
keep if sy <= 2023 & !missing(Graduated)
gen byte status = 4
replace status = 1 if Graduated == 1
replace status = 2 if Transfer == 1
replace status = 3 if Dropout == 1
gen byte s1 = status == 1
gen byte s2 = status == 2
gen byte s3 = status == 3
gen byte s4 = status == 4

log using "tables/attrition/attrition_tests.txt", text append
di _n "Exit status on last record, ever vs never concussed"
tab status ever_treated, col chi2
foreach s in 2 3 {
    reg s`s' ever_treated i.sy, vce(robust)
}
log close

collapse (mean) s1 s2 s3 s4 (count) n = s1, by(ever_treated)
foreach v in s1 s2 s3 s4 {
    replace `v' = 100 * `v'
}
export delimited ever_treated s1 s2 s3 s4 n using "tables/attrition/exit_status.csv", replace

* Plot only the non-graduation exits (graduation is about 92-94% for both groups)
reshape long s, i(ever_treated) j(status)
keep if inlist(status, 2, 3, 4)
gen x = (status - 2) * 3 + ever_treated + 1
gen lab = string(s, "%3.1f")
twoway (bar s x if ever_treated == 0, barwidth(0.9) color("68 114 196")) ///
       (bar s x if ever_treated == 1, barwidth(0.9) color("237 125 49")) ///
       (scatter s x, msymbol(none) mlabel(lab) mlabposition(12) mlabsize(small) mlabcolor(gs3)), ///
       xlabel(1.5 "Transferred" 4.5 "Dropped out" 7.5 "Other/continuing", noticks labsize(small)) ///
       ylabel(0(1)6, angle(0) labsize(small) grid glcolor(gs14)) ///
       ytitle("% of students who left before 2024", size(small)) xtitle("") ///
       title("B. Non-graduation exits (status on last record)", size(medsmall) position(11)) ///
       legend(order(1 "Never concussed" 2 "Ever concussed") rows(1) size(small) ///
              region(lcolor(none)) position(6) colgap(6)) ///
       graphregion(color(white)) plotregion(color(white)) name(pB, replace)

graph combine pA pB, cols(1) xsize(8) ysize(9) graphregion(color(white))
graph export "figures/fig_attrition.png", replace width(2400)
