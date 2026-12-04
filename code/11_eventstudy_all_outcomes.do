* ==============================================================================
* Concussions in the Classroom
* 11_eventstudy_all_outcomes.do — Figures 5 and 6: event studies for all outcomes
* ------------------------------------------------------------------------------
* Purpose : Plots event-study estimates (t-2, t, t+1; t-1 is the reference year)
*           for six outcomes: core GPA, math GPA, English GPA, science GPA,
*           offenses and days absent. Each figure has six panels; the four GPA
*           panels share one y-axis, while offenses and days absent each have
*           their own. Axis ranges are common across the two figures (they span
*           the CIs of both the first- and second-concussion estimates), so
*           effect sizes can be compared directly between the figures.
* Requires: 02_data_analysis.do (writes the event-study estimates)
* Input   : tables/csdid_event_estimates_long.csv
*           (baseline spec: csdid, dripw, not-yet-treated comparisons, long2 so
*           t-1 = 0, SEs clustered by student)
* Output  : figures/fig_eventstudy_all_first.png   (Figure 5: after a first concussion)
*           figures/fig_eventstudy_all_second.png  (Figure 6: after a second concussion)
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
cap mkdir "figures"

// Plot colour (RGB)
local navy "31 56 100"

* --- Common y-axis ranges for both figures (first and second concussion) ---
* Axis groups: 1 = GPA (shared axis), 2 = offenses, 3 = days absent. Each range
* covers the 95% CIs of both figures and always includes zero.
import delimited "tables/csdid_event_estimates_long.csv", clear
keep if inlist(treat, "g", "g2") & inlist(coef, "Tm2", "Tp0", "Tp1")
gen lo = b - 1.96 * se
gen hi = b + 1.96 * se
gen byte grp = cond(outcome == "offense", 2, cond(outcome == "days_absent", 3, 1))
foreach k in 1 2 3 {
    local st = cond(`k' == 1, 0.2, cond(`k' == 2, 0.05, 1))
    quietly summarize lo if grp == `k'
    local mn`k' = min(floor(r(min) / `st') * `st', 0)
    quietly summarize hi if grp == `k'
    local mx`k' = max(ceil(r(max) / `st') * `st', 0)
    local st`k' `st'
}

* --- One figure per treatment: g = first concussion, g2 = second ---
foreach tr in g g2 {
    import delimited "tables/csdid_event_estimates_long.csv", clear
    keep if treat == "`tr'" & inlist(coef, "Tm2", "Tp0", "Tp1")
    gen byte et = cond(coef == "Tm2", -2, cond(coef == "Tp0", 0, 1))
    keep outcome et b se n_unique

    * Add the reference year t-1 (= 0, no CI) for each outcome
    expand 2 if et == 0, gen(_ref)
    replace et = -1 if _ref
    replace b  = 0  if _ref
    replace se = .  if _ref
    drop _ref

    gen lo = b - 1.96 * se
    gen hi = b + 1.96 * se

    * Six panels, one per outcome
    local lbl = cond("`tr'" == "g", "first", "second")
    local i = 0
    foreach y in annual_gpa math_gpa eng_gpa sci_gpa offense days_absent {
        local ++i
        if "`y'" == "annual_gpa"  local ttl "A. Core GPA"
        if "`y'" == "math_gpa"    local ttl "B. Math GPA"
        if "`y'" == "eng_gpa"     local ttl "C. English GPA"
        if "`y'" == "sci_gpa"     local ttl "D. Science GPA"
        if "`y'" == "offense"     local ttl "E. Offenses"
        if "`y'" == "days_absent" local ttl "F. Days absent"
        local k = cond("`y'" == "offense", 2, cond("`y'" == "days_absent", 3, 1))
        local ytt = cond(`k' == 1, "Effect (grade points)", cond(`k' == 2, "Effect on offenses", "Effect (days)"))
        local fmt = cond(`k' == 3, "%4.1f", "%4.2f")
        quietly summarize n_unique if outcome == "`y'"
        local n = string(r(max), "%9.0fc")
        twoway ///
            (rcap lo hi et if outcome == "`y'", lcolor("`navy'") lwidth(medthick)) ///
            (line b et if outcome == "`y'", sort(et) lcolor("`navy'") lpattern(solid)) ///
            (scatter b et if outcome == "`y'" & et != -1, msymbol(O) msize(medlarge) mcolor("`navy'")) ///
            (scatter b et if outcome == "`y'" & et == -1, msymbol(O) msize(medlarge) ///
                mfcolor(white) mlcolor("`navy'")), ///
            yline(0, lcolor(gs8) lpattern(dash)) ///
            xline(-0.5, lcolor(gs11) lpattern(shortdash)) ///
            xlabel(-2 "t−2" -1 "t−1" 0 "t" 1 "t+1", labsize(medium)) ///
            ylabel(`mn`k''(`st`k'')`mx`k'', format(`fmt') angle(0) labsize(medium) glcolor(gs15)) ///
            yscale(range(`mn`k'' `mx`k'')) xscale(range(-2.4 1.4)) ///
            xtitle("Years relative to `lbl' concussion", size(small)) ///
            ytitle("`ytt'", size(medium) margin(r=3)) ///
            title("`ttl'", size(large) position(11) color(black)) ///
            note("`n' students. Bars: 95% CI.", size(small)) ///
            legend(off) graphregion(color(white)) plotregion(color(white)) ///
            name(p`i', replace)
    }
    * Combine panels and export
    graph combine p1 p2 p3 p4 p5 p6, cols(3) xsize(15) ysize(10) imargin(small) ///
        graphregion(color(white))
    graph export "figures/fig_eventstudy_all_`lbl'.png", replace width(3000)
}
