* ==============================================================================
* Concussions in the Classroom
* 07_eventstudy_annual_gpa.do — Event-study figure, annual GPA
* ------------------------------------------------------------------------------
* Purpose : Plots the annual (core) GPA event-study estimates for the first and
*           second concussion side by side on the same y-axis, so the size of
*           the post-treatment effects can be compared directly. Estimates come
*           from the baseline Callaway-Sant'Anna specification (csdid, dripw,
*           not-yet-treated comparisons, long2 so t-1 = 0, standard errors
*           clustered by student). Bars are 95% confidence intervals; t-1 is
*           the reference year (= 0, no CI).
*           Supplementary figure (not reported in the paper).
* Requires: 02_data_analysis.do (writes the event-study estimates)
* Input   : tables/csdid_event_estimates_long.csv
* Output  : figures/fig_eventstudy_annual_gpa.png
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

import delimited "tables/csdid_event_estimates_long.csv", clear
keep if outcome == "annual_gpa" & inlist(coef, "Tm2", "Tp0", "Tp1")
gen byte et = cond(coef == "Tm2", -2, cond(coef == "Tp0", 0, 1))
keep treat et b se n_unique

* Add the reference year t-1 = 0 for each panel
expand 2 if et == 0, gen(_ref)
replace et = -1 if _ref
replace b  = 0  if _ref
replace se = .  if _ref
drop _ref

gen lo = b - 1.96 * se
gen hi = b + 1.96 * se

* Common y-axis: span of all CIs in both panels, rounded out to 0.05
quietly summarize lo
local ymin = floor(r(min) / 0.05) * 0.05
quietly summarize hi
local ymax = ceil(r(max) / 0.05) * 0.05
local ymin = min(`ymin', -0.05)
local ymax = max(`ymax',  0.05)

local navy "31 56 100"
foreach tr in g g2 {
    quietly summarize n_unique if treat == "`tr'"
    local n = string(r(max), "%9.0fc")
    if "`tr'" == "g"  local ttl "A. First concussion"
    if "`tr'" == "g2" local ttl "B. Second concussion"
    twoway ///
        (rcap lo hi et if treat == "`tr'", lcolor("`navy'") lwidth(medthick)) ///
        (line b et if treat == "`tr'", sort(et) lcolor("`navy'") lpattern(solid)) ///
        (scatter b et if treat == "`tr'" & et != -1, msymbol(O) msize(medlarge) ///
            mcolor("`navy'")) ///
        (scatter b et if treat == "`tr'" & et == -1, msymbol(O) msize(medlarge) ///
            mfcolor(white) mlcolor("`navy'")), ///
        yline(0, lcolor(gs8) lpattern(dash)) ///
        xline(-0.5, lcolor(gs11) lpattern(shortdash)) ///
        xlabel(-2 "t−2" -1 "t−1" 0 "t" 1 "t+1", labsize(medium)) ///
        ylabel(`ymin'(0.05)`ymax', format(%4.2f) angle(0) labsize(medium) glcolor(gs15)) ///
        yscale(range(`ymin' `ymax')) xscale(range(-2.4 1.4)) ///
        xtitle("Years relative to concussion", size(medium)) ///
        ytitle("Effect on core GPA (grade points)", size(medium)) ///
        title("`ttl'", size(large) position(11) color(black)) ///
        note("`n' students. t−1 = 0 (reference year). Bars: 95% CI.", size(small)) ///
        legend(off) graphregion(color(white)) plotregion(color(white)) ///
        name(p_`tr', replace)
}

* Both panels already share the same ylabel/yscale range, so ycommon is not
* used (it would pad the axis with empty space).
graph combine p_g p_g2, cols(2) xsize(11) ysize(5) imargin(small) ///
    graphregion(color(white))
graph export "figures/fig_eventstudy_annual_gpa.png", replace width(3000)
